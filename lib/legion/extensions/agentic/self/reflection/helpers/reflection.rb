# frozen_string_literal: true

require 'securerandom'
require 'legion/extensions/agentic/self/helpers/validation'

module Legion
  module Extensions
    module Agentic
      module Self
        module Reflection
          module Helpers
            module ReflectionFactory
              module_function

              def new_reflection(category:, observation:, severity: :notable,
                                 metrics: {}, recommendation: :no_action, **)
                unless Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::CATEGORIES.include?(category)
                  raise ArgumentError, "invalid category: #{category}"
                end
                unless Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::SEVERITIES.include?(severity)
                  raise ArgumentError, "invalid severity: #{severity}"
                end

                {
                  reflection_id:  SecureRandom.uuid,
                  category:       category,
                  observation:    observation,
                  severity:       severity,
                  metrics:        metrics,
                  recommendation: recommendation,
                  created_at:     Time.now.utc,
                  acted_on:       false
                }
              end

              def severity_weight(severity)
                return 0.0 unless Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::SEVERITIES.include?(severity)

                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                limits[:severity_weights][severity]
              end

              def severity_for_drop(drop)
                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                levels = Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::SEVERITIES
                levels.reverse_each.find { |level| level == :trivial || drop >= limits[:drop_thresholds][level] }
              end
            end
          end
        end
      end
    end
  end
end
