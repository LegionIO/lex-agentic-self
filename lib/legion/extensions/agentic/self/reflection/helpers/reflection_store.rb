# frozen_string_literal: true

require 'legion/logging'

require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/extensions/agentic/self/snapshot_fields'

module Legion
  module Extensions
    module Agentic
      module Self
        module Reflection
          module Helpers
            module ReflectionAnalysis
              include Legion::Logging::Helper

              # Return the original position, even if an earlier item
              # exceeded the reflection limit. The host retains the evidence.
              def dream_proposal(dream_results, evidence)
                return unless Legion::Extensions::Agentic::Self::TickMetrics.usable?(phase: dream_results)
                return if dream_results.values_at(:revoked, :stale, :withdrawn, :invalidated).any?

                %i[next_checks questions].each do |field|
                  selected = evidence[field]&.first
                  next unless selected

                  original = dream_results[:evidence][field]
                  next unless original.is_a?(Array)

                  index = original.index(selected)
                  return { field: field, index: index } if index
                end
                nil
              end

              def build_mechanical_dream_reflection(dream_results, evidence)
                return 'Dream cycle completed.' unless dream_results.is_a?(Hash) && dream_results.any?

                if evidence.any?
                  topic = evidence.values.first.first
                  check = evidence[:next_checks]&.first
                  return [topic, check].compact.uniq.join(' ')
                end

                parts = []
                if (audit = dream_results[:memory_audit]).is_a?(Hash)
                  parts << "Memory audit: #{audit[:decayed] || 0} traces decayed, #{audit[:unresolved_count] || 0} unresolved."
                end
                if (contra = dream_results[:contradiction_resolution]).is_a?(Hash)
                  parts << "Contradictions: #{contra[:detected] || 0} detected, #{contra[:resolved] || 0} resolved."
                end
                if (agenda = dream_results[:agenda_formation]).is_a?(Hash)
                  parts << "Agenda formed with #{agenda[:agenda_items] || 0} items."
                end
                parts.empty? ? 'Dream cycle completed.' : parts.join(' ')
              end

              def reflection_store
                @reflection_store ||= Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionStore.new
              end

              def format_reflection(reflection)
                {
                  reflection_id:  reflection[:reflection_id].dup,
                  category:       reflection[:category],
                  observation:    reflection[:observation].dup,
                  severity:       reflection[:severity],
                  recommendation: reflection[:recommendation],
                  acted_on:       reflection[:acted_on],
                  created_at:     reflection[:created_at].dup
                }
              end

              def update_category_scores(tick_results)
                update_prediction_score(tick_results)
                update_curiosity_score(tick_results)
                update_emotion_score(tick_results)
                update_memory_score(tick_results)
                update_load_score(tick_results)
                update_trust_score(tick_results)
                update_mode_score(tick_results)
              end

              def update_prediction_score(tick_results)
                prediction = tick_results[:prediction_engine]
                return unless prediction.is_a?(Hash) && prediction[:confidence].is_a?(Numeric)

                reflection_store.update_category_score(:prediction_calibration, prediction[:confidence])
              end

              def update_curiosity_score(tick_results)
                curiosity = tick_results[:working_memory_integration]
                return unless curiosity.is_a?(Hash) && curiosity[:curiosity_intensity].is_a?(Numeric)

                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                penalty = limits[:curiosity_penalty]
                score = 1.0 - ([curiosity[:curiosity_intensity], 1.0].min * penalty)
                reflection_store.update_category_score(:curiosity_effectiveness, score)
              end

              def update_emotion_score(tick_results)
                emotion = tick_results[:emotional_evaluation]
                stability = emotion.is_a?(Hash) ? (emotion[:stability] || emotion.dig(:momentum, :stability)) : nil
                return unless stability.is_a?(Numeric)

                reflection_store.update_category_score(:emotional_stability, stability)
              end

              def update_memory_score(tick_results)
                memory = tick_results[:memory_consolidation]
                return unless memory.is_a?(Hash) && memory[:total].is_a?(Numeric) && memory[:total].positive?

                ratio = (memory[:pruned] || 0).to_f / memory[:total]
                reflection_store.update_category_score(:memory_health, 1.0 - ratio)
              end

              def update_load_score(tick_results)
                elapsed = tick_results[:elapsed]
                budget = tick_results[:budget]
                return unless elapsed.is_a?(Numeric) && budget.is_a?(Numeric) && budget.positive?

                utilization = elapsed.fdiv(budget)
                reflection_store.update_category_score(:cognitive_load, [1.0 - utilization, 0.0].max)
              end

              def update_trust_score(tick_results)
                social = tick_results[:social_cognition]
                return unless social.is_a?(Hash) && social[:trust_drift].is_a?(Numeric)

                reflection_store.update_category_score(:trust_drift, 1.0 - social[:trust_drift].abs)
              end

              def update_mode_score(tick_results)
                state = tick_results[:tick_state]
                return unless state.is_a?(Hash) && state[:mode_transitions].is_a?(Numeric)

                transitions = state[:mode_transitions].to_f
                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                threshold = limits[:mode_oscillation]
                reflection_store.update_category_score(:mode_patterns, [1.0 - (transitions / threshold), 0.0].max)
              end
            end

            class ReflectionStore
              include Legion::Logging::Helper

              attr_reader :total_generated, :metric_history

              def initialize
                @reflections = {}
                @total_generated = 0
                @category_scores = {}
                @metric_history = []
              end

              # Only these two measurements are consumed by the trend monitors.
              def record_metrics(tick_results:, **)
                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                limit = limits[:metric_window_size]
                @metric_history << trend_metrics(tick_results)
                @metric_history.shift(@metric_history.size - limit) if @metric_history.size > limit
              end

              def snapshot(**)
                entries = @reflections.values.map do |row|
                  row.slice(:category, :severity, :recommendation, :acted_on)
                     .merge(reflection_id: row[:reflection_id].dup, observation: row[:observation].dup,
                            created_at: row[:created_at].iso8601(9))
                end
                { entries: entries, total_generated: @total_generated, category_scores: @category_scores.dup,
                  metric_history: @metric_history.map { |row| row.transform_values(&:dup) } }
              end

              def restore(snapshot:, **)
                Legion::Extensions::Agentic::Self::SnapshotFields.object(value: snapshot)
                entries = Legion::Extensions::Agentic::Self::SnapshotFields.list(
                  value: snapshot[:entries], limit: Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::MAX_REFLECTIONS
                )
                rows = entries.map { |entry| restore_entry(entry) }.to_h { |entry| [entry[:reflection_id], entry] }
                total = Legion::Extensions::Agentic::Self::SnapshotFields.count(value: snapshot[:total_generated])
                unless rows.size == entries.size && total >= rows.size
                  raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'inconsistent reflection history'
                end

                categories = Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::CATEGORIES
                scores = {}
                Legion::Extensions::Agentic::Self::SnapshotFields.object(value: snapshot[:category_scores]).each do |key, score|
                  category = Legion::Extensions::Agentic::Self::SnapshotFields.member(value: key, choices: categories)
                  scores[category] = Legion::Extensions::Agentic::Self::SnapshotFields.unit(value: score)
                end
                history = Legion::Extensions::Agentic::Self::SnapshotFields.list(
                  value: snapshot[:metric_history], limit: Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::METRIC_WINDOW_SIZE
                )
                @metric_history = history.map { |row| trend_metrics(Legion::Extensions::Agentic::Self::SnapshotFields.object(value: row)) }
                @category_scores = scores
                @total_generated = total
                @reflections = rows
              end

              def store(reflection)
                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                limit = limits[:max_reflections]
                (@reflections.size + 1 - limit).times { prune_oldest }
                @reflections[reflection[:reflection_id]] = reflection
                @total_generated += 1
                log.debug { "action=store_reflection category=#{reflection[:category]} severity=#{reflection[:severity]} retained=#{@reflections.size}" }
                reflection
              end

              def get(reflection_id)
                @reflections[reflection_id]
              end

              def recent(limit: Legion::Extensions::Agentic::Self.settings[:reflection][:recent_limit], **)
                @reflections.values
                            .sort_by { |r| r[:created_at] }
                            .last(limit)
                            .reverse
              end

              def by_category(category)
                @reflections.values.select { |r| r[:category] == category }
              end

              def by_severity(severity)
                @reflections.values.select { |r| r[:severity] == severity }
              end

              def mark_acted_on(reflection_id)
                reflection = @reflections[reflection_id]
                return nil unless reflection

                @reflections[reflection_id] = reflection.merge(acted_on: true)
              end

              def unacted
                @reflections.values.reject { |r| r[:acted_on] }
              end

              def count
                @reflections.size
              end

              def severity_counts
                counts = Hash.new(0)
                @reflections.each_value { |r| counts[r[:severity]] += 1 }
                counts
              end

              def category_counts
                counts = Hash.new(0)
                @reflections.each_value { |r| counts[r[:category]] += 1 }
                counts
              end

              def update_category_score(category, score)
                @category_scores[category] = score.clamp(0.0, 1.0)
              end

              def cognitive_health
                limits = Legion::Extensions::Agentic::Self.settings[:reflection]
                Legion::Extensions::Agentic::Self::Helpers::Validation.reflection!(values: limits)
                weights = limits[:health_weights]
                total_weight = weights.values.sum
                weighted_sum = weights.sum do |cat, weight|
                  @category_scores.fetch(cat, limits[:initial_category_score]) * weight
                end
                weighted_sum.fdiv(total_weight).round(3)
              end

              def category_score(category:, **)
                @category_scores.fetch(category) { Legion::Extensions::Agentic::Self.settings[:reflection][:initial_category_score] }
              end

              def trend_metrics(data)
                history = {}
                confidence = data[:prediction_engine][:confidence] if data[:prediction_engine].is_a?(Hash)
                trust = data[:action_selection][:trust_score] if data[:action_selection].is_a?(Hash)
                history[:prediction_engine] = { confidence: confidence } if Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: confidence)
                history[:action_selection] = { trust_score: trust } if Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: trust)
                history
              end

              def restore_entry(row)
                Legion::Extensions::Agentic::Self::SnapshotFields.object(value: row)
                id = row[:reflection_id]
                text = row[:observation]
                raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid reflection ID' unless id.is_a?(String) && id.bytesize.between?(1, 128)
                raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid reflection text' unless text.is_a?(String) && text.bytesize <= 4096
                raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid reflection state' unless [true, false].include?(row[:acted_on])

                category = Legion::Extensions::Agentic::Self::SnapshotFields.member(
                  value: row[:category], choices: Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::CATEGORIES
                )
                severity = Legion::Extensions::Agentic::Self::SnapshotFields.member(
                  value: row[:severity], choices: Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::SEVERITIES
                )
                recommendation = Legion::Extensions::Agentic::Self::SnapshotFields.member(
                  value: row[:recommendation], choices: Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::RECOMMENDATIONS
                )
                { reflection_id: id.dup, observation: text.dup, acted_on: row[:acted_on],
                  category: category, severity: severity, recommendation: recommendation,
                  created_at: Legion::Extensions::Agentic::Self::SnapshotFields.timestamp(value: row[:created_at]), metrics: {} }
              end

              def prune_oldest
                oldest = @reflections.values.min_by { |r| r[:created_at] }
                @reflections.delete(oldest[:reflection_id]) if oldest
              end
            end
          end
        end
      end
    end
  end
end
