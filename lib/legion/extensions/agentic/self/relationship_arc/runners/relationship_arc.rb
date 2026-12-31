# frozen_string_literal: true

require 'legion/logging/helper'

module Legion
  module Extensions
    module Agentic
      module Self
        module RelationshipArc
          module Runners
            module RelationshipArc
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if defined?(Legion::Extensions::Helpers) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def record_milestone(agent_id:, type:, description:, significance:, **)
                unless Helpers::Constants::MILESTONE_TYPES.include?(type.to_sym)
                  return { success: false,
                           error:   "unknown type: #{type}" }
                end

                engine = arc_engine_for(agent_id)
                ms = engine.add_milestone(type: type, description: description, significance: significance)

                stamp_narrative_episode(ms)

                log.debug { "action=record_milestone status=recorded type=#{ms.type}" }
                { success: true, milestone: ms.to_h }
              rescue StandardError => e
                raise if e.is_a?(NameError) || e.is_a?(TypeError)

                handle_exception(e, level: :warn, operation: :record_milestone)
                { success: false, error: e.message }
              end

              def update_arc(agent_id:, attachment_state: {}, **)
                engine = arc_engine_for(agent_id)
                engine.update_chapter!(bond_stage: attachment_state[:bond_stage] || :initial)

                log.debug { "action=update_arc milestones=#{engine.milestones.size}" }
                { success: true, current_chapter: engine.current_chapter,
                  milestone_count: engine.milestones.size }
              rescue StandardError => e
                raise if e.is_a?(NameError) || e.is_a?(TypeError)

                handle_exception(e, level: :warn, operation: :update_arc)
                { success: false, error: e.message }
              end

              def arc_stats(agent_id:, **)
                engine = arc_engine_for(agent_id)
                log.debug { "action=arc_stats milestones=#{engine.milestones.size}" }
                engine.to_h
              end

              private

              def arc_engine_for(agent_id)
                @arc_engines ||= {}
                @arc_engines[agent_id.to_s] ||= Helpers::ArcEngine.new(agent_id: agent_id.to_s)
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
              rescue StandardError => e
                raise if e.is_a?(NameError) || e.is_a?(TypeError)

                error = RuntimeError.new("Narrative episode recording failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :stamp_narrative_episode, source_class: e.class.name)
              end

              def resolve_narrative_identity
                return nil unless defined?(Legion::Extensions::Agentic::Self::NarrativeIdentity::Client)

                @narrative_client ||= Legion::Extensions::Agentic::Self::NarrativeIdentity::Client.new
              rescue StandardError => e
                raise if e.is_a?(NameError) || e.is_a?(TypeError)

                error = RuntimeError.new("Narrative client initialization failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :resolve_narrative_identity, source_class: e.class.name)
                nil
              end
            end
          end
        end
      end
    end
  end
end
