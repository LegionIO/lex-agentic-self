# frozen_string_literal: true

require 'legion/extensions/agentic/self/helpers/validation'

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

              extend self

              def new_identity_model(**)
                limits = Legion::Extensions::Agentic::Self.settings[:identity]
                Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: limits)
                Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS.to_h do |dim|
                  [dim, { mean: limits[:initial_mean], variance: limits[:initial_variance], observations: 0, last_observed: nil }]
                end
              end

              def compute_entropy(observations:, model:, **)
                limits = Legion::Extensions::Agentic::Self.settings[:identity]
                Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: limits)
                return limits[:empty_entropy] if observations.empty?

                divergences = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS.filter_map do |dim|
                  obs = observations[dim]
                  next unless obs

                  baseline = model[dim]
                  next 0.0 unless baseline && baseline[:observations].positive?

                  # Standardize against the measured spread with a floor for constant samples.
                  sigma = [Math.sqrt(baseline[:variance].to_f), limits[:minimum_sigma]].max
                  (obs - baseline[:mean]).abs / sigma
                end

                return limits[:empty_entropy] if divergences.empty?

                raw = divergences.sum / divergences.size
                clamp(raw / limits[:deviation_scale])
              end

              def classify_entropy(entropy:, **)
                limits = Legion::Extensions::Agentic::Self.settings[:identity]
                Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: limits)
                if entropy > limits[:high_entropy]
                  :high_entropy
                elsif entropy < limits[:low_entropy]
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
