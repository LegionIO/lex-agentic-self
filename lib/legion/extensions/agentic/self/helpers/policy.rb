# frozen_string_literal: true

require 'legion/settings'
require 'legion/settings/helper'
require 'legion/settings/deep_merge'
require 'legion/extensions/agentic/self/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module Helpers
          # Standalone sessions can run before the host merges extension defaults.
          # Validate an independent copy so a bad overlay never alters live state.
          module Policy
            extend Legion::Settings::Helper

            class << self
              def initiative(**)
                section(:initiative) do |values, defaults|
                  bounded!(values, defaults, :max_needs, :max_history, :max_options, :max_support)
                  %i[min_explicit_support min_inferred_support].each do |key|
                    integer!(values, key, defaults[key]..values[:max_support])
                  end
                  fractions!(values, :clarification_weight)
                end
              end

              def competence(**)
                section(:competence) do |values, defaults|
                  bounded!(values, defaults, :max_history, :max_methods)
                  fractions!(values, :floor, :initial, :ceiling, :calibration_alpha, :calibration_tolerance, :overconfidence,
                             :developing_at, :competent_at, :expert_at)
                  numeric!(values, :underconfidence, -1.0..0.0)
                  ordered!(values, :floor, :initial, :ceiling)
                  ordered!(values, :developing_at, :competent_at, :expert_at)
                  raise ArgumentError, 'calibration_alpha must be positive' unless values[:calibration_alpha].positive?
                end
              end

              def identity(**)
                section(:identity) do |values, defaults|
                  bounded!(values, defaults, :max_history)
                  integer!(values, :trend_window, 2..defaults[:max_history])
                  fractions!(values, :observation_alpha, :minimum_sigma, :low_entropy, :high_entropy, :trend_delta)
                  numeric!(values, :deviation_scale, 0.0..)
                  %i[observation_alpha minimum_sigma deviation_scale].each do |key|
                    raise ArgumentError, "#{key} must be positive" unless values[key].positive?
                  end
                  ordered!(values, :low_entropy, :high_entropy)
                  milestones!(values, :developing_at, :established_at, :mature_at)
                end
              end

              def tick_metrics(**)
                section(:tick_metrics) do |values, defaults|
                  defaults.each_key { |key| integer!(values, key, 1..) }
                end
              end

              def personality(**)
                section(:personality) do |values, defaults|
                  bounded!(values, defaults, :max_history)
                  integer!(values, :formation_threshold, 1..)
                  integer!(values, :trend_window, 2..defaults[:max_history])
                  integer!(values, :min_samples, 2..values[:trend_window])
                  fractions!(values, :trait_alpha, :partner_signal_threshold, :low_threshold, :high_threshold, :trend_delta)
                  ordered!(values, :low_threshold, :high_threshold)
                  numeric!(values, :stability_scale, 0.0..)
                  weights!(values, defaults, :signal_weights)
                  weights!(values, defaults, :partner_weights)
                end
              end

              def reflection(**)
                section(:reflection) do |values, defaults|
                  bounded!(values, defaults, :max_reflections, :metric_window_size, :dream_item_limit, :dream_item_bytes)
                  integer!(values, :mode_oscillation, 1..)
                  integer!(values, :trend_samples, 1..defaults[:metric_window_size])
                  integer!(values, :min_trust_samples, 2..defaults[:metric_window_size])
                  fractions!(values, :prediction_confidence_low, :prediction_drop, :curiosity_resolution_low, :curiosity_resolution_high,
                             :emotion_instability, :emotion_flatness, :trust_drop, :memory_decay_high, :budget_utilization, :curiosity_penalty)
                  ordered!(values, :curiosity_resolution_low, :curiosity_resolution_high)
                  raise ArgumentError, 'emotion thresholds overlap' unless values[:emotion_instability] < 1.0 - values[:emotion_flatness]

                  weights!(values, defaults, :health_weights)
                end
              end

              def relationship_arc(**)
                section(:relationship_arc) do |values, defaults|
                  bounded!(values, defaults, :max_milestones)
                  milestones!(values, :developing_at, :established_at, :deepening_at)
                  weights!(values, defaults, :health_weights)
                end
              end

              private

              def section(name)
                defaults = Legion::Extensions::Agentic::Self.default_settings.fetch(name)
                configured = settings
                raise ArgumentError, 'agentic.self must be a hash' unless configured.is_a?(Hash)

                overrides = configured.fetch(name, {})
                raise ArgumentError, "agentic.self.#{name} must be a hash" unless overrides.is_a?(Hash)

                values = Legion::Settings::DeepMerge.merge_defaults(defaults: defaults, settings: overrides)
                yield values, defaults
                values.freeze
              end

              def bounded!(values, defaults, *keys)
                keys.each { |key| integer!(values, key, 1..defaults.fetch(key)) }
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

              def weights!(values, defaults, key)
                weights = values[key]
                expected = defaults.fetch(key).keys
                raise ArgumentError, "invalid #{key}" unless weights.is_a?(Hash) && (weights.keys - expected).empty?

                fractions!(weights, *expected)
                raise ArgumentError, "#{key} requires a positive weight" unless weights.values.any?(&:positive?)

                weights.freeze
              end
            end
          end
        end
      end
    end
  end
end
