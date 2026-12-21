# frozen_string_literal: true

require 'legion/extensions/agentic/self/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module Helpers
          # Validate the supplied measurements and limits before changing state.
          # No defaults are merged here and the supplied values remain untouched.
          module Validation
            class << self
              def initiative!(values:, **)
                raise ArgumentError, 'agentic.self.initiative must be a hash' unless values.is_a?(Hash)

                bounds = Legion::Extensions::Agentic::Self::INITIATIVE_BOUNDS
                bounded!(values, bounds, :max_needs, :max_history, :max_options, :max_support)
                %i[min_explicit_support min_inferred_support].each do |key|
                  integer!(values, key, bounds[key]..values[:max_support])
                end
                fractions!(values, :clarification_weight)
                nil
              end

              def competence!(values:, **)
                raise ArgumentError, 'agentic.self.competence must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_history, 1..Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::MAX_HISTORY)
                integer!(values, :max_methods, 1..Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::MAX_CAPABILITIES)
                fractions!(values, :floor, :initial, :ceiling, :calibration_alpha, :calibration_tolerance, :overconfidence,
                           :developing_at, :competent_at, :expert_at)
                numeric!(values, :underconfidence, -1.0..0.0)
                ordered!(values, :floor, :initial, :ceiling)
                ordered!(values, :developing_at, :competent_at, :expert_at)
                raise ArgumentError, 'calibration_alpha must be positive' unless values[:calibration_alpha].positive?

                nil
              end

              def identity!(values:, **)
                raise ArgumentError, 'agentic.self.identity must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_history, 1..Legion::Extensions::Agentic::Self::IDENTITY_HISTORY_LIMIT)
                integer!(values, :trend_window, 2..Legion::Extensions::Agentic::Self::IDENTITY_HISTORY_LIMIT)
                fractions!(values, :observation_alpha, :minimum_sigma, :low_entropy, :high_entropy, :trend_delta)
                numeric!(values, :deviation_scale, 0.0..)
                %i[observation_alpha minimum_sigma deviation_scale].each do |key|
                  raise ArgumentError, "#{key} must be positive" unless values[key].positive?
                end
                ordered!(values, :low_entropy, :high_entropy)
                milestones!(values, :developing_at, :established_at, :mature_at)
                nil
              end

              def tick_metrics!(values:, **)
                raise ArgumentError, 'agentic.self.tick_metrics must be a hash' unless values.is_a?(Hash)

                %i[novelty_scale mesh_scale empathy_scale conflict_scale partner_message_minimum].each { |key| integer!(values, key, 1..) }
                nil
              end

              def personality!(values:, **)
                raise ArgumentError, 'agentic.self.personality must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_history, 1..Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::MAX_HISTORY)
                integer!(values, :formation_threshold, 1..)
                integer!(values, :trend_window, 2..Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::MAX_HISTORY)
                integer!(values, :min_samples, 2..values[:trend_window])
                fractions!(values, :trait_alpha, :partner_signal_threshold, :low_threshold, :high_threshold, :trend_delta)
                ordered!(values, :low_threshold, :high_threshold)
                numeric!(values, :stability_scale, 0.0..)
                weights!(values, :signal_weights, Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::SIGNAL_MAP.keys)
                weights!(values, :partner_weights, Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::PARTNER_SIGNAL_MAP.keys)
                nil
              end

              def reflection!(values:, **)
                raise ArgumentError, 'agentic.self.reflection must be a hash' unless values.is_a?(Hash)

                bounded!(values, Legion::Extensions::Agentic::Self::DREAM_BOUNDS, :dream_item_limit, :dream_item_bytes)
                window_limit = Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::METRIC_WINDOW_SIZE
                integer!(values, :max_reflections, 1..Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::MAX_REFLECTIONS)
                integer!(values, :metric_window_size, 1..window_limit)
                integer!(values, :mode_oscillation, 1..)
                integer!(values, :trend_samples, 1..window_limit)
                integer!(values, :min_trust_samples, 2..window_limit)
                fractions!(values, :prediction_confidence_low, :prediction_drop, :curiosity_resolution_low, :curiosity_resolution_high,
                           :emotion_instability, :emotion_flatness, :trust_drop, :memory_decay_high, :budget_utilization, :curiosity_penalty)
                ordered!(values, :curiosity_resolution_low, :curiosity_resolution_high)
                raise ArgumentError, 'emotion thresholds overlap' unless values[:emotion_instability] < 1.0 - values[:emotion_flatness]

                weights!(values, :health_weights, Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::CATEGORIES - [:mode_patterns])
                nil
              end

              def relationship_arc!(values:, **)
                raise ArgumentError, 'agentic.self.relationship_arc must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_milestones, 1..Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::MAX_MILESTONES)
                milestones!(values, :developing_at, :established_at, :deepening_at)
                weights!(values, :health_weights, %i[attachment_strength reciprocity_balance communication_consistency])
                nil
              end

              private

              def bounded!(values, bounds, *keys)
                keys.each { |key| integer!(values, key, 1..bounds[key]) }
              end

              def milestones!(values, *keys)
                keys.each { |key| integer!(values, key, 1..) }
                ordered!(values, *keys)
              end

              def integer!(values, key, range)
                value = values[key]
                return if value.is_a?(Integer) && value.to_f.finite? && range.cover?(value)

                raise ArgumentError, "#{key} must be an integer in #{range}"
              end

              def numeric!(values, key, range)
                value = values[key]
                return if (value.is_a?(Float) || value.is_a?(Integer)) && value.to_f.finite? && range.cover?(value)

                raise ArgumentError, "#{key} must be a finite number in #{range}"
              end

              def fractions!(values, *keys)
                keys.each { |key| numeric!(values, key, 0.0..1.0) }
              end

              def ordered!(values, *keys)
                return if values.values_at(*keys).each_cons(2).all? { |left, right| left < right }

                raise ArgumentError, "#{keys.join(', ')} must be strictly increasing"
              end

              def weights!(values, key, expected)
                weights = values[key]
                raise ArgumentError, "invalid #{key}" unless weights.is_a?(Hash) && (weights.keys - expected).empty?

                fractions!(weights, *expected)
                raise ArgumentError, "#{key} requires a positive weight" unless weights.values.any?(&:positive?)
              end
            end
          end
        end
      end
    end
  end
end
