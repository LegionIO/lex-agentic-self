# frozen_string_literal: true

require 'legion/extensions/agentic/self/reflection/helpers/reflection_store'

require 'legion/logging'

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

              def reflect(tick_results: {}, enhance: Legion::Extensions::Agentic::Self.settings[:reflection][:enhance], **)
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

              def reflect_on_dream(dream_results: {}, enhance: Legion::Extensions::Agentic::Self.settings[:reflection][:enhance], **)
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
                  return { success: false, error: :not_found }
                end
                if reflection[:acted_on]
                  log.debug { 'action=adapt status=skipped reason=already_acted' }
                  return { success: false, error: :already_acted }
                end

                reflection_store.mark_acted_on(reflection_id)
                log.info { "action=adapt_reflection id=#{reflection_id} recommendation=#{reflection[:recommendation]}" }
                { success: true, adapted: true, reflection_id: reflection_id, recommendation: reflection[:recommendation] }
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

              include Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionAnalysis
            end
          end
        end
      end
    end
  end
end
