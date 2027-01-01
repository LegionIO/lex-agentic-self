# frozen_string_literal: true

require 'legion/logging'

require 'legion/extensions/agentic/self/snapshot_fields'

module Legion
  module Extensions
    module Agentic
      module Self
        # Keep only measured, successful phase data. In particular, a model's
        # stated confidence may prompt reflection, but is never observed accuracy.
        module TickMetrics
          extend Legion::Logging::Helper

          SCORES = {
            working_memory_integration: %i[curiosity_intensity intensity resolution_rate].freeze,
            curiosity: %i[intensity].freeze, prediction_engine: %i[accuracy confidence].freeze, prediction: %i[accuracy].freeze,
            emotional_evaluation: %i[volatility stability].freeze, emotion: %i[volatility].freeze,
            empathy: %i[cooperation_ratio].freeze, mood: %i[stability].freeze, action_selection: %i[trust_score].freeze
          }.freeze
          COUNTS = {
            working_memory_integration: %i[active_count wonder_count].freeze, curiosity: %i[wonder_count].freeze,
            mesh_interface: %i[message_count].freeze, mesh: %i[message_count].freeze, empathy: %i[model_count].freeze,
            conflict: %i[active_count].freeze, memory_consolidation: %i[pruned total].freeze, tick_state: %i[mode_transitions].freeze
          }.freeze

          extend self

          def extract(tick_results:, **)
            return {} unless tick_results.is_a?(Hash)

            result = {}
            Legion::Extensions::Agentic::Self::TickMetrics::SCORES.each do |phase, keys|
              collect(result: result, data: tick_results, phase: phase, keys: keys) do |value|
                Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: value)
              end
            end
            Legion::Extensions::Agentic::Self::TickMetrics::COUNTS.each do |phase, keys|
              collect(result: result, data: tick_results, phase: phase, keys: keys) { |value| value.is_a?(Integer) && value >= 0 }
            end
            collect(result: result, data: tick_results, phase: :social_cognition, keys: [:trust_drift]) do |value|
              number?(number: value) && value.between?(-1, 1)
            end
            collect_stability(result: result, data: tick_results)
            %i[elapsed budget].each do |key|
              value = tick_results[key]
              result[key] = value if number?(number: value) && value >= 0
            end
            log.debug { "action=extract_metrics fields=#{tick_results.size} admitted=#{result.size} categories=#{result.keys.join(',')}" }
            result
          end

          def usable?(phase:, **)
            phase.is_a?(Hash) && [nil, :completed, 'completed'].include?(phase[:status]) &&
              phase[:meaningful] != false && phase[:success] != false && !phase[:error] && !phase[:skip] && !phase[:skipped]
          end

          def number?(number:, **)
            number.is_a?(Integer) || (number.is_a?(Float) && number.finite?)
          end

          def collect(result:, data:, phase:, keys:, **)
            source = data[phase]
            return unless usable?(phase: source)

            keys.each do |key|
              value = source[key]
              (result[phase] ||= {})[key] = value if yield(value)
            end
          end

          def collect_stability(result:, data:, **)
            emotion = data[:emotional_evaluation]
            return unless usable?(phase: emotion) && emotion[:momentum].is_a?(Hash)

            stability = emotion[:momentum][:stability]
            return unless Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: stability)

            (result[:emotional_evaluation] ||= {})[:stability] ||= stability
          end
        end
      end
    end
  end
end
