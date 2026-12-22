# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/self/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module Metacognition
          module Runners
            module Metacognition
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def introspect(tick_results: {}, subsystem_states: {}, **)
                observed = (tick_results.is_a?(Hash) && !tick_results.empty?) ||
                           (subsystem_states.is_a?(Hash) && !subsystem_states.empty?)
                model = if snapshot_store.stale? || observed
                          fresh = Legion::Extensions::Agentic::Self::Metacognition::Helpers::SelfModel.build(
                            subsystem_states: subsystem_states,
                            tick_results:     tick_results
                          )
                          snapshot_store.store(fresh)
                          fresh
                        else
                          snapshot_store.latest
                        end

                log.debug { "[metacognition] introspect: #{model.dig(:architecture, :loaded_count)} extensions loaded" }
                model
              end

              def self_narrative(tick_results: {}, subsystem_states: {}, **)
                model = introspect(tick_results: tick_results, subsystem_states: subsystem_states)
                prose = Legion::Extensions::Agentic::Self::Metacognition::Helpers::NarratorBridge.narrate_self_model(model)

                log.debug { "action=self_narrative generated=#{!prose.nil?}" }
                {
                  prose:     prose,
                  health:    model.dig(:cognitive, :health),
                  mode:      model.dig(:cognitive, :mode),
                  model:     model,
                  timestamp: Time.now.utc
                }
              end

              def explain_subsystem(subsystem:, **)
                sym = subsystem.to_sym
                ext_sym = sym.to_s.split('_').map(&:capitalize).join.to_sym

                loaded = Legion::Extensions::Agentic::Self::Metacognition::Helpers::SelfModel.extension_loaded?(ext_sym)
                category = Legion::Extensions::Agentic::Self::Metacognition::Helpers::Constants::EXTENSION_CAPABILITIES[ext_sym] || :unknown

                latest = snapshot_store.latest
                state = latest&.dig(:subsystems, sym)

                log.debug { "action=explain_subsystem loaded=#{loaded} category=#{category} observed=#{!state.nil?}" }
                {
                  subsystem: sym,
                  extension: ext_sym,
                  loaded:    loaded,
                  category:  category,
                  state:     state || { status: :no_data }
                }
              end

              def architecture_overview(**)
                model = introspect

                log.debug { "action=architecture_overview loaded=#{model.dig(:architecture, :loaded_count)}" }
                {
                  identity:     model[:identity],
                  architecture: model[:architecture],
                  capabilities: model[:capabilities],
                  assembled_at: model[:assembled_at]
                }
              end

              def health_trend(limit: Legion::Extensions::Agentic::Self.settings[:metacognition][:health_trend_limit], **)
                log.debug { "action=health_trend snapshots=#{snapshot_store.size} limit=#{limit}" }
                {
                  trend:     snapshot_store.health_trend(limit: limit),
                  snapshots: snapshot_store.size,
                  current:   snapshot_store.latest&.dig(:cognitive, :health)
                }
              end

              def architecture_changes(**)
                log.debug { "action=architecture_changes snapshots=#{snapshot_store.size}" }
                {
                  changes:   snapshot_store.architecture_changes,
                  snapshots: snapshot_store.size
                }
              end

              def metacognition_stats(**)
                log.debug { "action=metacognition_stats snapshots=#{snapshot_store.size}" }
                {
                  snapshots_stored:   snapshot_store.size,
                  latest_stale:       snapshot_store.stale?,
                  loaded_extensions:  snapshot_store.latest&.dig(:architecture, :loaded_count) || 0,
                  cognitive_health:   snapshot_store.latest&.dig(:cognitive, :health),
                  capability_summary: capability_summary
                }
              end

              private

              def snapshot_store
                @snapshot_store ||= Legion::Extensions::Agentic::Self::Metacognition::Helpers::SnapshotStore.new
              end

              def capability_summary
                latest = snapshot_store.latest
                return {} unless latest&.dig(:capabilities)

                latest[:capabilities].transform_values { |v| v[:active] }
              end
            end
          end
        end
      end
    end
  end
end
