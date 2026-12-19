# frozen_string_literal: true

require 'legion/extensions/agentic/self/helpers/policy'
require 'digest/sha2'
require 'time'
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
            class ArcEngine
              include Legion::Logging::Helper

              attr_reader :agent_id, :current_chapter, :milestones

              BOND_STAGE_ORDER = %i[initial forming established deep].freeze
              private_constant :BOND_STAGE_ORDER

              def initialize(agent_id:)
                @agent_id        = agent_id
                @current_chapter = :formative
                @milestones      = []
                @dirty           = false
              end

              def add_milestone(type:, description:, significance:, **)
                limit = Legion::Extensions::Agentic::Self::Helpers::Policy.relationship_arc[:max_milestones]
                ms = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Milestone.new(type: type, description: description,
                                                                                                significance: significance)
                @milestones << ms
                @milestones.shift(@milestones.size - limit) if @milestones.size > limit
                @dirty = true
                ms
              end

              def update_chapter!(bond_stage: :initial, **)
                new_chapter = derive_chapter(bond_stage)
                return if Constants::CHAPTERS.index(new_chapter) <= Constants::CHAPTERS.index(@current_chapter)

                @current_chapter = new_chapter
                @dirty = true
              end

              def relationship_health(attachment_strength: 0.0, reciprocity_balance: 0.5,
                                      communication_consistency: 0.5, **)
                w = Legion::Extensions::Agentic::Self::Helpers::Policy.relationship_arc[:health_weights]
                score = (attachment_strength.to_f * w[:attachment_strength]) +
                        (reciprocity_balance.to_f * w[:reciprocity_balance]) +
                        (communication_consistency.to_f * w[:communication_consistency])
                @last_health = score.fdiv(w.values.sum).clamp(0.0, 1.0)
              end

              def dirty?
                @dirty
              end

              def mark_clean!
                @dirty = false
                self
              end

              def to_apollo_entries(**)
                tags = snapshot_tags
                return [] unless tags

                [{ content: Legion::JSON.dump(arc_state_hash), tags: tags, source_channel: 'gaia',
                   access_scope: 'private', identity_principal_id: nil }]
              end

              def from_apollo(store:, **)
                tags = snapshot_tags
                return false unless tags

                result = store.query(text: 'relationship_arc', tags: tags)
                return false unless result[:success] && result[:results]&.any?

                parsed = Legion::JSON.load(result[:results].first[:content])
                return false unless parsed.is_a?(Hash) && parsed[:agent_id].to_s == @agent_id.to_s

                rows = parsed.fetch(:milestones, [])
                return false unless rows.is_a?(Array) && rows.size <= Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::MAX_MILESTONES

                milestones = rows.map { |row| Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Milestone.from_h(hash: row) }
                @current_chapter = parsed[:current_chapter]&.to_sym || :formative
                @milestones = milestones
                true
              rescue Legion::JSON::ParseError, IOError, SystemCallError => e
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

              private

              def arc_state_hash
                { agent_id: @agent_id, current_chapter: @current_chapter,
                  milestones: @milestones.map(&:to_h),
                  milestones_today: @milestones.select { |m| milestone_today?(m) }.map(&:to_h) }
              end

              def milestone_today?(milestone)
                ts = milestone.respond_to?(:created_at) ? milestone.created_at : milestone[:created_at]
                return false unless ts

                today = ::Time.now
                t = ts.is_a?(::Time) ? ts.localtime : ::Time.parse(ts.to_s)
                t.year == today.year && t.mon == today.mon && t.mday == today.mday
              rescue StandardError => e
                warn "[arc_engine] milestone_today? error: #{e.message}"
                false
              end

              def derive_chapter(bond_stage)
                policy = Legion::Extensions::Agentic::Self::Helpers::Policy.relationship_arc
                thresholds = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::CHAPTER_THRESHOLDS
                thresholds.each_key.reverse_each do |chapter|
                  threshold = thresholds[chapter]
                  stage_idx = BOND_STAGE_ORDER.index(threshold[:stage]) || 0
                  current_stage_idx = BOND_STAGE_ORDER.index(bond_stage) || 0

                  return chapter if @milestones.size >= policy.fetch(:"#{chapter}_at") &&
                                    current_stage_idx >= stage_idx
                end
                :formative
              end

              def snapshot_tags
                prefix = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::TAG_PREFIX
                identity = @agent_id.to_s
                return prefix + [identity] unless defined?(Legion::Gaia)

                # GAIA is optional. Remove the capability gate once the minimum
                # supported host is 0.12.0. Earlier lookups accept a positional
                # identity and silently misread a keyword as a Hash.
                return unless defined?(Legion::Gaia::BondRegistry.partner?)
                return unless Legion::Gaia::BondRegistry.method(:partner?).parameters.include?(%i[keyreq identity])
                return if defined?(Legion::Gaia::BondRegistry.blocked?) && Legion::Gaia::BondRegistry.blocked?(identity: identity)

                case Legion::Gaia::BondRegistry.partner?(identity: identity)
                when true then prefix + ["subject:#{Digest::SHA256.hexdigest(identity)[0, 56]}", 'partner']
                when false then prefix + [identity]
                end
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
