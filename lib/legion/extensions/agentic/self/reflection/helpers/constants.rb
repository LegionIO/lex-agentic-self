# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Self
        module Reflection
          module Helpers
            module Constants
              CATEGORIES = %i[
                prediction_calibration
                curiosity_effectiveness
                emotional_stability
                trust_drift
                memory_health
                cognitive_load
                mode_patterns
              ].freeze

              SEVERITIES = %i[trivial notable significant critical].freeze

              RECOMMENDATIONS = %i[
                increase_curiosity
                decrease_curiosity
                stabilize_emotion
                rebuild_trust
                consolidate_memory
                reduce_load
                celebrate_success
                investigate
                no_action
              ].freeze

              # Maximum history sizes for the persisted reflection format.
              METRIC_WINDOW_SIZE = 20
              MAX_REFLECTIONS = 100
            end
          end
        end
      end
    end
  end
end
