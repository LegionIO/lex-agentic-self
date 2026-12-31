# frozen_string_literal: true

require 'timeout'

require 'legion/extensions/agentic/self/relationship_arc/helpers/arc_engine'

require 'legion/logging'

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
                unless Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::MILESTONE_TYPES.include?(type.to_sym)
                  return { success: false,
                           error:   "unknown type: #{type}" }
                end

                engine = arc_engine_for(agent_id)
                ms = engine.add_milestone(type: type, description: description, significance: significance)

                stamp_narrative_episode(ms)

                log.debug { "action=record_milestone status=recorded type=#{ms.type}" }
                { success: true, milestone: ms.to_h }
              rescue IOError, SystemCallError, Timeout::Error => e
                handle_exception(e, level: :warn, operation: :record_milestone)
                { success: false, error: e.message }
              end

              def update_arc(agent_id:, attachment_state: {}, **)
                engine = arc_engine_for(agent_id)
                engine.update_chapter!(bond_stage: attachment_state[:bond_stage] || :initial)

                log.debug { "action=update_arc milestones=#{engine.milestones.size}" }
                { success: true, current_chapter: engine.current_chapter,
                  milestone_count: engine.milestones.size }
              rescue IOError, SystemCallError, Timeout::Error => e
                handle_exception(e, level: :warn, operation: :update_arc)
                { success: false, error: e.message }
              end

              def arc_stats(agent_id:, **)
                engine = arc_engine_for(agent_id)
                log.debug { "action=arc_stats milestones=#{engine.milestones.size}" }
                engine.to_h
              end

              include Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::RelationshipState
            end
          end
        end
      end
    end
  end
end
