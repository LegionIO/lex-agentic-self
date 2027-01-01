# frozen_string_literal: true

require 'legion/extensions/agentic/self/narrative_identity'

require 'legion/json/helper'

require 'legion/extensions/agentic/self/helpers/validation'
require 'time'
require 'timeout'
require 'legion/extensions/agentic/self/snapshot_fields'
require 'legion/json'
require 'legion/logging'
require 'legion/extensions/agentic/self/relationship_arc/helpers/constants'
require 'legion/extensions/agentic/self/relationship_arc/helpers/milestone'

module Legion
  module Extensions
    module Agentic
      module Self
        module RelationshipArc
          module Helpers
            module RelationshipState
              include Legion::Logging::Helper

              def arc_engine_for(agent_id)
                @arc_engines ||= {}
                @arc_engines[agent_id.to_s] ||= Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::ArcEngine.new(agent_id: agent_id.to_s)
              end

              def stamp_narrative_episode(milestone)
                narrator = resolve_narrative_identity
                return unless narrator

                narrator.record_episode(
                  content:           milestone.description,
                  episode_type:      :relationship,
                  emotional_valence: 0.3,
                  significance:      milestone.significance,
                  domain:            :relationship,
                  tags:              ['partner', 'milestone', milestone.type.to_s]
                )
              rescue IOError, SystemCallError, Timeout::Error => e
                error = RuntimeError.new("Narrative episode recording failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :stamp_narrative_episode, source_class: e.class.name)
              end

              def resolve_narrative_identity
                @narrative_client ||= Legion::Extensions::Agentic::Self::NarrativeIdentity::Client.new
              rescue IOError, SystemCallError, Timeout::Error => e
                error = RuntimeError.new("Narrative client initialization failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :resolve_narrative_identity, source_class: e.class.name)
                nil
              end
            end

            class ArcEngine
              include Legion::JSON::Helper
              include Legion::Logging::Helper

              attr_reader :agent_id, :current_chapter, :milestones

              def initialize(agent_id:, **)
                @agent_id        = agent_id.to_s.dup.freeze
                @hosted          = Legion.const_defined?(:Gaia, false)
                # GAIA is optional. Hosts predating the scoped tracker API or
                # still starting cannot establish ownership of these records.
                @agent_tag = Legion::Gaia::TrackerPersistence.agent_tag if defined?(Legion::Gaia::TrackerPersistence.agent_tag)
                @current_chapter = :formative
                @milestones      = []
                @revision = @saved_revision = 0
              end

              def add_milestone(type:, description:, significance:, **)
                limits = Legion::Extensions::Agentic::Self.settings[:relationship_arc]
                Legion::Extensions::Agentic::Self::Helpers::Validation.relationship_arc!(values: limits)
                limit = limits[:max_milestones]
                ms = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Milestone.new(type: type, description: description,
                                                                                                significance: significance)
                log.debug { "action=add_relationship_milestone existing=#{@milestones.size} type=#{ms.type}" }
                @milestones << ms
                @milestones.shift(@milestones.size - limit) if @milestones.size > limit
                @revision += 1
                ms
              end

              def update_chapter!(bond_stage: :initial, **)
                new_chapter = derive_chapter(bond_stage)
                chapters = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::CHAPTERS
                return if chapters.index(new_chapter) <= chapters.index(@current_chapter)

                log.info { "action=advance_relationship_chapter from=#{@current_chapter} to=#{new_chapter}" }
                @current_chapter = new_chapter
                @revision += 1
              end

              def relationship_health(
                attachment_strength: Legion::Extensions::Agentic::Self.settings[:relationship_arc][:health_baselines][:attachment_strength],
                reciprocity_balance: Legion::Extensions::Agentic::Self.settings[:relationship_arc][:health_baselines][:reciprocity_balance],
                communication_consistency: Legion::Extensions::Agentic::Self.settings[:relationship_arc][:health_baselines][:communication_consistency], **
              )
                limits = Legion::Extensions::Agentic::Self.settings[:relationship_arc]
                Legion::Extensions::Agentic::Self::Helpers::Validation.relationship_arc!(values: limits)
                w = limits[:health_weights]
                score = (attachment_strength.to_f * w[:attachment_strength]) +
                        (reciprocity_balance.to_f * w[:reciprocity_balance]) +
                        (communication_consistency.to_f * w[:communication_consistency])
                @last_health = score.fdiv(w.values.sum).clamp(0.0, 1.0)
              end

              def dirty?(**)
                @revision != @saved_revision
              end

              def dirty_revision(**)
                @revision
              end

              def mark_clean!(revision: @revision, **)
                return false unless revision == @revision

                @saved_revision = revision
                self
              end

              def to_apollo_entries(**)
                return [] unless snapshot_allowed?

                tags = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::TAG_PREFIX
                return [Legion::Gaia::TrackerPersistence.snapshot_entry(identity: @agent_id, payload: arc_state_hash, tags: tags)] if @hosted

                [{ content: json_dump(arc_state_hash), tags: tags + [@agent_id], source_channel: 'gaia',
                   access_scope: 'private', identity_principal_id: nil }]
              end

              def from_apollo(store:, **)
                return false unless store && snapshot_allowed?

                entry = latest_snapshot(store: store)
                return false unless entry && entry[:content].is_a?(String)

                parsed = json_load(entry[:content])
                return false unless parsed.is_a?(Hash) && parsed[:agent_id] == @agent_id
                return false if @hosted && parsed[:identity] != @agent_id

                rows = Legion::Extensions::Agentic::Self::SnapshotFields.list(
                  value: parsed[:milestones], limit: Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::MAX_MILESTONES
                )
                chapter = Legion::Extensions::Agentic::Self::SnapshotFields.member(
                  value: parsed[:current_chapter], choices: Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::CHAPTERS
                )
                milestones = rows.map { |row| Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Milestone.from_h(hash: row) }
                return false unless snapshot_allowed?

                @current_chapter = chapter
                @milestones = milestones
                true
              rescue Legion::JSON::ParseError, Legion::Extensions::Agentic::Self::InvalidSnapshot, IOError, SystemCallError, Timeout::Error => e
                error = IOError.new('Unable to restore relationship state')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :restore_relationship_arc, source_class: e.class.name)
                false
              end

              def to_h
                { agent_id: @agent_id, current_chapter: @current_chapter,
                  milestones: @milestones.map(&:to_h),
                  relationship_health: @last_health, milestone_count: @milestones.size }
              end

              def latest_snapshot(store:, **)
                tags = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::TAG_PREFIX
                unless @hosted
                  result = store.query(text: 'relationship_arc', tags: tags + [@agent_id])
                  return result[:results]&.first if result[:success]

                  return
                end

                owner = Legion::Gaia::TrackerPersistence.identity_tag(identity: @agent_id)
                records = Legion::Gaia::TrackerPersistence.entries_for(store: store, tags: tags + [owner])
                records.max_by { |row| Legion::Gaia::TrackerPersistence.record_order(entry: row) }
              end

              def arc_state_hash
                { agent_id: @agent_id, current_chapter: @current_chapter,
                  milestones: @milestones.map(&:to_h),
                  milestones_today: @milestones.select { |m| milestone_today?(m) }.map(&:to_h) }
              end

              def milestone_today?(milestone)
                milestone.created_at.getlocal.to_date == Time.now.to_date
              end

              def derive_chapter(bond_stage)
                limits = Legion::Extensions::Agentic::Self.settings[:relationship_arc]
                Legion::Extensions::Agentic::Self::Helpers::Validation.relationship_arc!(values: limits)
                order = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::BOND_STAGE_ORDER
                current = order.index { |stage| stage.to_s == bond_stage.to_s }
                return :formative unless current

                chapters = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::CHAPTERS
                chapters.drop(1).reverse_each do |chapter|
                  required = order.index { |stage| stage.to_s == limits[:chapter_stages][chapter].to_s }
                  return chapter if @milestones.size >= limits[:"#{chapter}_at"] && current >= required
                end
                :formative
              end

              def snapshot_allowed?
                return false if @agent_id.strip.empty? || @hosted != Legion.const_defined?(:Gaia, false)
                return true unless @hosted
                return false unless @agent_tag && defined?(Legion::Gaia::BondRegistry.blocked?)

                @agent_tag == Legion::Gaia::TrackerPersistence.agent_tag && !Legion::Gaia::BondRegistry.blocked?(identity: @agent_id)
              rescue IOError, SystemCallError => e
                error = IOError.new('Partner lookup failed')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :relationship_arc_partner, source_class: e.class.name)
                nil
              end
            end
          end
        end
      end
    end
  end
end
