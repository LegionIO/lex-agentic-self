# frozen_string_literal: true

require 'legion/extensions/agentic/self/helpers/policy'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            module Dimensions
              # The 6 behavioral dimensions that constitute identity
              IDENTITY_DIMENSIONS = %i[
                communication_cadence
                vocabulary_patterns
                emotional_response
                decision_patterns
                contextual_consistency
                temporal_patterns
              ].freeze

              module_function

              def new_identity_model(**)
                IDENTITY_DIMENSIONS.to_h do |dim|
                  [dim, { mean: 0.5, variance: 0.1, observations: 0, last_observed: nil }]
                end
              end

              def compute_entropy(observations:, model:, **)
                return 0.5 if observations.empty?

                policy = Legion::Extensions::Agentic::Self::Helpers::Policy.identity
                divergences = IDENTITY_DIMENSIONS.filter_map do |dim|
                  obs = observations[dim]
                  next unless obs

                  baseline = model[dim]
                  next 0.0 unless baseline && baseline[:observations].positive?

                  # Standardize by sigma, retaining a minimum scale for constant baselines.
                  sigma = [Math.sqrt(baseline[:variance].to_f), policy[:minimum_sigma]].max
                  (obs - baseline[:mean]).abs / sigma
                end

                return 0.5 if divergences.empty?

                raw = divergences.sum / divergences.size
                clamp(raw / policy[:deviation_scale])
              end

              def classify_entropy(entropy:, **)
                policy = Legion::Extensions::Agentic::Self::Helpers::Policy.identity
                if entropy > policy[:high_entropy]
                  :high_entropy
                elsif entropy < policy[:low_entropy]
                  :low_entropy
                else
                  :normal
                end
              end

              def clamp(value, min = 0.0, max = 1.0)
                value.clamp(min, max)
              end
            end
          end
        end
      end
    end
  end
end
