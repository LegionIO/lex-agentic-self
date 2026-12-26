# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/self/helpers/validation'

module Legion
  module Extensions
    module Agentic
      module Self
        module Reflection
          module Helpers
            module Monitors
              extend Legion::Logging::Helper

              module_function

              def run_all(tick_results:, metric_history:, **)
                reflections = []
                reflections.concat(monitor_predictions(tick_results, metric_history))
                reflections.concat(monitor_curiosity(tick_results))
                reflections.concat(monitor_emotions(tick_results))
                reflections.concat(monitor_trust(tick_results, metric_history))
                reflections.concat(monitor_memory(tick_results))
                reflections.concat(monitor_cognitive_load(tick_results))
                log.debug { "action=run_monitors reflections=#{reflections.size} categories=#{reflections.map { |row| row[:category] }.tally}" }
                reflections
              end

              def monitor_predictions(tick_results, history)
                prediction = tick_results[:prediction_engine]
                return [] unless prediction.is_a?(Hash)

                reflections = []
                confidence = prediction[:confidence]

                if confidence.is_a?(Numeric) && confidence < Legion::Extensions::Agentic::Self.settings[:reflection][:prediction_confidence_low]
                  reflections << Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                    category:       :prediction_calibration,
                    observation:    "Prediction confidence is low at #{(confidence * 100).round}%",
                    severity:       Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.severity_for_drop(1.0 - confidence),
                    metrics:        { confidence: confidence },
                    recommendation: :increase_curiosity
                  )
                end

                reflections.concat(detect_accuracy_trend(history))
                reflections
              end

              def monitor_curiosity(tick_results)
                curiosity = tick_results[:working_memory_integration]
                return [] unless curiosity.is_a?(Hash)

                reflections = []

                resolution_rate = curiosity[:resolution_rate] if curiosity.key?(:resolution_rate)
                if resolution_rate.is_a?(Numeric)
                  limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                  Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                  if resolution_rate < limits[:curiosity_resolution_low]
                    reflections << Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                      category:       :curiosity_effectiveness,
                      observation:    "Curiosity resolution rate is low at #{(resolution_rate * 100).round}%",
                      severity:       :notable,
                      metrics:        { resolution_rate: resolution_rate },
                      recommendation: :decrease_curiosity
                    )
                  elsif resolution_rate > limits[:curiosity_resolution_high]
                    reflections << Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                      category:       :curiosity_effectiveness,
                      observation:    "Curiosity resolution rate is excellent at #{(resolution_rate * 100).round}%",
                      severity:       :trivial,
                      metrics:        { resolution_rate: resolution_rate },
                      recommendation: :celebrate_success
                    )
                  end
                end

                reflections
              end

              def monitor_emotions(tick_results)
                emotion = tick_results[:emotional_evaluation]
                return [] unless emotion.is_a?(Hash)

                reflections = []
                stability = emotion[:stability] || emotion.dig(:momentum, :stability)

                if stability.is_a?(Numeric)
                  limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                  Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                  if stability < limits[:emotion_instability]
                    reflections << Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                      category:       :emotional_stability,
                      observation:    "Emotional state is unstable (stability: #{stability.round(2)})",
                      severity:       :significant,
                      metrics:        { stability: stability },
                      recommendation: :stabilize_emotion
                    )
                  elsif stability > (1.0 - limits[:emotion_flatness])
                    reflections << Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                      category:       :emotional_stability,
                      observation:    'Emotional state is unusually flat — possible disengagement',
                      severity:       :notable,
                      metrics:        { stability: stability },
                      recommendation: :investigate
                    )
                  end
                end

                reflections
              end

              def monitor_trust(tick_results, history)
                trust = tick_results[:action_selection]
                return [] unless trust.is_a?(Hash) && trust[:trust_score].is_a?(Numeric)

                trust_scores = history.filter_map { |h| h.dig(:action_selection, :trust_score) }
                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                return [] if trust_scores.size < limits[:min_trust_samples]

                window = [limits[:trend_samples], trust_scores.size].min
                recent_avg = trust_scores.last(window).sum.fdiv(window)
                older_avg = trust_scores.first(window).sum.fdiv(window)
                drop = older_avg - recent_avg

                return [] unless drop > limits[:trust_drop]

                [Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                  category:       :trust_drift,
                  observation:    "Trust scores have dropped by #{(drop * 100).round}% recently",
                  severity:       Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.severity_for_drop(drop),
                  metrics:        { drop: drop, recent_avg: recent_avg, older_avg: older_avg },
                  recommendation: :rebuild_trust
                )]
              end

              def monitor_memory(tick_results)
                memory = tick_results[:memory_consolidation]
                return [] unless memory.is_a?(Hash)

                pruned = memory[:pruned] || 0
                total = memory[:total] || 1
                ratio = pruned.to_f / [total, 1].max

                return [] unless ratio > Legion::Extensions::Agentic::Self.settings[:reflection][:memory_decay_high]

                [Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                  category:       :memory_health,
                  observation:    "High memory decay ratio: #{(ratio * 100).round}% of traces pruned",
                  severity:       :significant,
                  metrics:        { pruned: pruned, total: total, ratio: ratio },
                  recommendation: :consolidate_memory
                )]
              end

              def monitor_cognitive_load(tick_results)
                elapsed = tick_results[:elapsed]
                budget = tick_results[:budget]
                return [] unless elapsed.is_a?(Numeric) && budget.is_a?(Numeric) && budget.positive?

                utilization = elapsed.fdiv(budget)
                return [] unless utilization > Legion::Extensions::Agentic::Self.settings[:reflection][:budget_utilization]

                [Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                  category:       :cognitive_load,
                  observation:    "Tick budget utilization at #{(utilization * 100).round}%",
                  severity:       utilization > 1.0 ? :significant : :notable,
                  metrics:        { utilization: utilization, elapsed: elapsed, budget: budget },
                  recommendation: :reduce_load
                )]
              end

              def detect_accuracy_trend(history)
                accuracies = history.filter_map { |h| h.dig(:prediction_engine, :confidence) }
                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                window = limits[:trend_samples]
                return [] if accuracies.size < window

                recent = accuracies.last(window).sum.fdiv(window)
                older = accuracies.first(window).sum.fdiv(window)
                drop = older - recent

                return [] unless drop > limits[:prediction_drop]

                [Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.new_reflection(
                  category:       :prediction_calibration,
                  observation:    "Prediction confidence trending down: #{(older * 100).round}% -> #{(recent * 100).round}%",
                  severity:       Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.severity_for_drop(drop),
                  metrics:        { trend_drop: drop, recent_avg: recent, older_avg: older },
                  recommendation: :increase_curiosity
                )]
              end
            end
          end
        end
      end
    end
  end
end
