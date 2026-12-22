# frozen_string_literal: true

require 'legion/logging/helper'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Runners
            module Identity
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def observe_behavior(dimension:, value:, **)
                fingerprint = identity_fingerprint
                fingerprint.observe(dimension: dimension, value: value)

                log.debug do
                  "[identity] observe: dim=#{dimension} val=#{value.round(2)} " \
                    "obs=#{fingerprint.observation_count} maturity=#{fingerprint.maturity}"
                end
                {
                  dimension:         dimension,
                  recorded:          true,
                  observation_count: fingerprint.observation_count,
                  maturity:          fingerprint.maturity
                }
              end

              def observe_all(observations:, **)
                fingerprint = identity_fingerprint
                fingerprint.observe_all(observations: observations)

                log.debug do
                  "[identity] observe_all: dims=#{observations.keys.join(',')} " \
                    "obs=#{fingerprint.observation_count} maturity=#{fingerprint.maturity}"
                end
                {
                  dimensions_observed: observations.keys,
                  observation_count:   fingerprint.observation_count,
                  maturity:            fingerprint.maturity
                }
              end

              def check_entropy(observations: {}, **)
                fingerprint = identity_fingerprint
                entropy = fingerprint.current_entropy(observations: observations)
                classification = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions.classify_entropy(entropy: entropy)
                trend = fingerprint.entropy_trend

                result = {
                  entropy:        entropy,
                  classification: classification,
                  trend:          trend,
                  in_range:       entropy.finite? && classification == :normal
                }

                case classification
                when :high_entropy
                  result[:warning] = :possible_impersonation_or_drift
                  result[:action] = :enter_caution_mode
                  log.warn "[identity] high entropy detected: #{entropy.round(3)} trend=#{trend} - possible impersonation"
                when :low_entropy
                  result[:warning] = :possible_automation
                  result[:action] = :trigger_verification
                  log.warn "[identity] low entropy detected: #{entropy.round(3)} trend=#{trend} - possible automation"
                else
                  log.debug { "[identity] entropy check: #{entropy.round(3)} classification=#{classification} trend=#{trend}" }
                end

                result
              end

              def identity_status(**)
                fingerprint = identity_fingerprint
                log.debug { "[identity] status: maturity=#{fingerprint.maturity} observations=#{fingerprint.observation_count}" }
                fingerprint.to_h
              end

              def identity_maturity(**)
                log.debug { "action=identity_maturity maturity=#{identity_fingerprint.maturity}" }
                { maturity: identity_fingerprint.maturity }
              end

              private

              def identity_fingerprint
                @identity_fingerprint ||= Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint.new
              end
            end
          end
        end
      end
    end
  end
end
