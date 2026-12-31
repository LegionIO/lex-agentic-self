# frozen_string_literal: true

require 'legion/logging'

require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/extensions/agentic/self/snapshot_fields'

module Legion
  module Extensions
    module Agentic
      module Self
        module Personality
          module Helpers
            class TraitModel
              extend Legion::Logging::Helper
              include Legion::Logging::Helper

              attr_reader :traits, :observation_count, :history

              # Compare successive judgments about one method. The caller
              # supplies only verified, attributed outcomes in chronological
              # order. No default trait or general contact fills a missing vote.
              def self.benefit_pattern(outcomes:, **)
                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                window = limits[:trend_window]
                sample = outcomes.is_a?(Array) ? outcomes.last(window) : []
                count = sample.size
                result = { window: window, observations: count, comparisons: [count - 1, 0].max }
                if count < limits[:min_samples] || !sample.all? { |value| [true, false].include?(value) }
                  log.debug { "action=benefit_pattern status=unavailable observations=#{count} minimum=#{limits[:min_samples]}" }
                  return result.merge(status: :unavailable)
                end

                agreements = sample.each_cons(2).count { |left, right| left == right }
                log.debug { "action=benefit_pattern status=measured observations=#{count} agreements=#{agreements} comparisons=#{result[:comparisons]}" }
                result.merge(status: :measured, agreements: agreements, consistency: agreements.fdiv(result[:comparisons]),
                             helpful: sample.count(true), latest_helpful: sample.last)
              end

              def initialize(**)
                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                @traits = Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::TRAITS.to_h do |trait|
                  [trait, limits[:default_trait_value]]
                end
                @observation_count = 0
                @history = []
              end

              def update(**signals)
                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                observations = extract_observations(
                  signals, mapping: Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::SIGNAL_MAP,
                  weights: limits[:signal_weights], defaults: Legion::Extensions::Agentic::Self::SIGNAL_BASELINE
                )
                return if observations.empty?

                apply_observations(observations, limits[:trait_alpha])
                @observation_count += 1
                log.info { "action=personality_formed observations=#{@observation_count}" } if @observation_count == limits[:formation_threshold]
                log.debug { "action=update_traits observed=#{observations.size} total=#{@observation_count}" }
                record_snapshot(limits[:max_history])
                true
              end

              def trait(name)
                @traits[name.to_sym]
              end

              def apply_partner_signals(**signals)
                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                observations = extract_observations(
                  signals, mapping: Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::PARTNER_SIGNAL_MAP,
                  weights: limits[:partner_weights], defaults: Legion::Extensions::Agentic::Self::PARTNER_BASELINE,
                  threshold: limits[:partner_signal_threshold]
                )
                return if observations.empty?

                apply_observations(observations, limits[:trait_alpha])
                record_snapshot(limits[:max_history])
                true
              end

              def formed?
                @observation_count >= Legion::Extensions::Agentic::Self.settings[:personality][:formation_threshold]
              end

              def dominant_trait(**)
                return if @observation_count.zero? && @history.empty? && @traits.values.uniq.one?

                baseline = Legion::Extensions::Agentic::Self.settings[:personality][:default_trait_value]
                return if @traits.values.all?(baseline)

                @traits.max_by { |_k, v| (v - baseline).abs }&.first
              end

              def trait_level(name)
                value = @traits[name.to_sym]
                return nil unless value

                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                if value >= limits[:high_threshold]
                  :high
                elsif value <= limits[:low_threshold]
                  :low
                else
                  :mid
                end
              end

              def describe(name)
                level = trait_level(name)
                return nil unless level

                Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::TRAIT_DESCRIPTORS.dig(name.to_sym, level)
              end

              def profile
                @traits.transform_values { |v| v.round(3) }
              end

              def stability
                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                return 0.0 if @history.size < limits[:min_samples]

                recent = @history.last(limits[:trend_window])
                variances = Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::TRAITS.map do |t|
                  values = recent.map { |h| h[:traits][t] }
                  mean = values.sum / values.size.to_f
                  values.sum { |v| (v - mean)**2 } / values.size.to_f
                end
                avg_variance = variances.sum / variances.size.to_f
                (1.0 - (avg_variance * limits[:stability_scale])).clamp(0.0, 1.0)
              end

              def trend(name)
                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                return :insufficient_data if @history.size < limits[:min_samples]

                values = @history.last(limits[:trend_window]).map { |h| h[:traits][name.to_sym] }
                first_half = values[0...(values.size / 2)]
                second_half = values[(values.size / 2)..]
                diff = (second_half.sum / second_half.size.to_f) - (first_half.sum / first_half.size.to_f)

                if diff > limits[:trend_delta]
                  :increasing
                elsif diff < -limits[:trend_delta]
                  :decreasing
                else
                  :stable
                end
              end

              def to_h
                {
                  traits:            profile,
                  observation_count: @observation_count,
                  formed:            formed?,
                  stability:         stability,
                  dominant_trait:    dominant_trait,
                  history_size:      @history.size
                }
              end

              # Keep full precision for the next update. The public profile is rounded for display.
              def snapshot(**)
                history = @history.map { |row| { traits: row[:traits].dup, at: row[:at].iso8601(9) } }
                { traits: @traits.dup, observations: @observation_count, history: history }
              end

              def restore(snapshot:, **)
                Legion::Extensions::Agentic::Self::SnapshotFields.object(value: snapshot)
                traits = checked_traits(snapshot[:traits])
                count = Legion::Extensions::Agentic::Self::SnapshotFields.count(value: snapshot.fetch(:observations) { snapshot[:observation_count] })
                entries = Legion::Extensions::Agentic::Self::SnapshotFields.list(
                  value: snapshot.fetch(:history, []), limit: Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::MAX_HISTORY
                )
                history = entries.map do |row|
                  Legion::Extensions::Agentic::Self::SnapshotFields.object(value: row)
                  { traits: checked_traits(row[:traits]), at: Legion::Extensions::Agentic::Self::SnapshotFields.timestamp(value: row[:at]) }
                end
                @traits = traits
                @observation_count = count
                @history = history
              end

              def checked_traits(values)
                Legion::Extensions::Agentic::Self::SnapshotFields.object(value: values)
                Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::TRAITS.to_h do |trait|
                  [trait, Legion::Extensions::Agentic::Self::SnapshotFields.unit(value: values[trait])]
                end
              end

              def extract_observations(signals, mapping:, weights:, defaults:, threshold: nil, **)
                observations = Hash.new { |h, k| h[k] = [] }

                mapping.each do |signal_key, (trait, direction)|
                  weight = weights.fetch(signal_key)
                  next if weight.zero?

                  value = signals[signal_key]
                  next unless value.is_a?(Numeric)
                  next if threshold && value <= threshold

                  effective = direction == :positive ? value : 1.0 - value
                  observations[trait] << { value: effective, weight: weight, baseline: defaults.fetch(signal_key) }
                end

                observations
              end

              def apply_observations(observations, alpha)
                observations.each do |trait, obs_list|
                  weighted_sum = obs_list.sum { |o| o[:value] * o[:weight] }
                  total_weight = obs_list.sum { |o| o[:weight] }
                  next if total_weight.zero?

                  # A weighted mean alone cancels a lone signal's weight.
                  # Scale the step relative to these same signals at their
                  # default weights and never move beyond the observed target.
                  baseline = obs_list.sum { |observation| observation[:baseline] }
                  step = [alpha * total_weight.fdiv(baseline), 1.0].min
                  target = weighted_sum.fdiv(total_weight).clamp(0.0, 1.0)
                  @traits[trait] = ema(@traits[trait], target, step)
                end
              end

              def ema(current, observed, alpha)
                (current * (1.0 - alpha)) + (observed * alpha)
              end

              def record_snapshot(limit)
                @history << { traits: @traits.dup, at: Time.now.utc }
                @history.shift(@history.size - limit) if @history.size > limit
              end
            end
          end
        end
      end
    end
  end
end
