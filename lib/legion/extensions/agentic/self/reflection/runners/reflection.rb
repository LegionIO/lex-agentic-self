# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/extensions/agentic/self/tick_metrics'

module Legion
  module Extensions
    module Agentic
      module Self
        module Reflection
          module Runners
            module Reflection
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def reflect(tick_results: {}, enhance: true, **)
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond)
                reflection_store.record_metrics(tick_results: tick_results)

                new_reflections = Legion::Extensions::Agentic::Self::Reflection::Helpers::Monitors.run_all(
                  tick_results: tick_results, metric_history: reflection_store.metric_history
                )
                new_reflections.each { |r| reflection_store.store(r) }

                update_category_scores(tick_results)

                if enhance && Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer.available? && new_reflections.any?
                  categories = Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::CATEGORIES
                  health_scores = categories.to_h { |c| [c, reflection_store.category_score(category: c)] }
                  llm_result = Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer.enhance_reflection(
                    monitors_data: new_reflections,
                    health_scores: health_scores
                  )
                  if llm_result
                    new_reflections.each do |entry|
                      enhanced = llm_result[:observations][entry[:category]]
                      next unless enhanced

                      entry[:observation] = enhanced
                      entry[:source]      = :llm
                    end
                  end
                end

                log.debug do
                  "action=reflect generated=#{new_reflections.size} enhanced=#{new_reflections.count { |entry| entry[:source] == :llm }} " \
                    "health=#{reflection_store.cognitive_health} elapsed_ms=#{::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond) - started}"
                end

                {
                  reflections_generated: new_reflections.size,
                  cognitive_health:      reflection_store.cognitive_health,
                  new_reflections:       new_reflections.map { |r| format_reflection(r) },
                  total_reflections:     reflection_store.count
                }
              end

              def reflect_on_dream(dream_results: {}, enhance: true, **)
                source     = :mechanical
                reflection = nil

                if enhance && Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer.available?
                  llm_result = Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer.reflect_on_dream(dream_results: dream_results)
                  if llm_result&.fetch(:reflection, nil)
                    reflection = llm_result[:reflection]
                    source     = :llm
                  end
                end

                unless reflection
                  evidence = Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer.dream_evidence(dream_results: dream_results)
                  reflection = build_mechanical_dream_reflection(dream_results, evidence)
                  proposal = dream_proposal(dream_results, evidence) if enhance == false
                end

                log.info do
                  "action=reflect_on_dream source=#{source} response_bytes=#{reflection.bytesize} " \
                    "proposal=#{proposal&.fetch(:field) || :none} index=#{proposal&.fetch(:index)}"
                end
                { reflection: reflection, source: source, proposal: proposal }.compact
              end

              def cognitive_health(**)
                health = reflection_store.cognitive_health
                log.debug { "[reflection] cognitive health: #{health}" }
                {
                  health:            health,
                  category_scores:   Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::CATEGORIES.to_h do |category|
                    [category, reflection_store.category_score(category: category)]
                  end,
                  unacted_count:     reflection_store.unacted.size,
                  critical_count:    reflection_store.by_severity(:critical).size,
                  significant_count: reflection_store.by_severity(:significant).size
                }
              end

              def recent_reflections(limit: Legion::Extensions::Agentic::Self.settings[:reflection][:recent_limit], **)
                reflections = reflection_store.recent(limit: limit)
                log.debug { "action=recent_reflections count=#{reflections.size} limit=#{limit}" }
                { reflections: reflections.map { |r| format_reflection(r) } }
              end

              def reflections_by_category(category:, **)
                cat = category.to_sym
                reflections = reflection_store.by_category(cat)
                log.debug { "action=reflections_by_category category=#{cat} count=#{reflections.size}" }
                { category: cat, reflections: reflections.map { |r| format_reflection(r) } }
              end

              def adapt(reflection_id:, **)
                reflection = reflection_store.get(reflection_id)
                unless reflection
                  log.debug { 'action=adapt status=skipped reason=not_found' }
                  return { error: :not_found }
                end
                if reflection[:acted_on]
                  log.debug { 'action=adapt status=skipped reason=already_acted' }
                  return { error: :already_acted }
                end

                reflection_store.mark_acted_on(reflection_id)
                log.info "[reflection] adapted: #{reflection[:observation]}"
                { adapted: true, reflection_id: reflection_id, recommendation: reflection[:recommendation] }
              end

              def reflection_stats(**)
                log.debug { "action=reflection_stats current=#{reflection_store.count} total=#{reflection_store.total_generated}" }
                {
                  total_generated:  reflection_store.total_generated,
                  current_count:    reflection_store.count,
                  cognitive_health: reflection_store.cognitive_health,
                  severity_counts:  reflection_store.severity_counts,
                  category_counts:  reflection_store.category_counts,
                  unacted:          reflection_store.unacted.size
                }
              end

              private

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
          end
        end
      end
    end
  end
end
