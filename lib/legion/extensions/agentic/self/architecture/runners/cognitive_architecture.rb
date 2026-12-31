# frozen_string_literal: true

require 'legion/extensions/agentic/self/architecture/helpers/architecture_engine'

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Architecture
          module Runners
            module CognitiveArchitecture
              include Legion::Logging::Helper

              extend self

              def register_architecture_subsystem(name:, subsystem_type:,
                                                  health: Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::DEFAULT_HEALTH, **)
                log.debug { "[cognitive_architecture] registering subsystem: #{name} (#{subsystem_type})" }
                subsystem = engine.register_subsystem(name: name, subsystem_type: subsystem_type, health: health)
                { success: true, status: :registered, subsystem: subsystem.to_h }
              rescue Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :register_architecture_subsystem)
                { success: false, status: :error, message: e.message }
              end

              def create_architecture_connection(source_name:, target_name:,
                                                 connection_type: :informational, weight: 0.5, **)
                log.debug { "[cognitive_architecture] creating connection: #{source_name} -> #{target_name} (#{connection_type})" }
                conn = engine.create_connection(
                  source_name:     source_name,
                  target_name:     target_name,
                  connection_type: connection_type,
                  weight:          weight
                )
                { success: true, status: :created, connection: conn.to_h }
              rescue Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :create_architecture_connection)
                { success: false, status: :error, message: e.message }
              end

              def activate_architecture_subsystem(name:, **)
                log.debug { "[cognitive_architecture] activating subsystem: #{name}" }
                result = engine.activate_subsystem(name: name)
                { success: true, status: :activated, name: result[:name], health: result[:health], subsystem_status: result[:status] }
              rescue Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :activate_architecture_subsystem)
                { success: false, status: :error, message: e.message }
              end

              def degrade_architecture_subsystem(name:, **)
                log.debug { "[cognitive_architecture] degrading subsystem: #{name}" }
                result = engine.degrade_subsystem(name: name)
                { success: true, status: :degraded, name: result[:name], health: result[:health], subsystem_status: result[:status] }
              rescue Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :degrade_architecture_subsystem)
                { success: false, status: :error, message: e.message }
              end

              def subsystem_status_report(name:, **)
                log.debug { "[cognitive_architecture] status report for: #{name}" }
                engine.subsystem_status(name: name)
              rescue Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :subsystem_status_report)
                { success: false, status: :error, message: e.message }
              end

              def bottleneck_report(**)
                bottlenecked = engine.bottlenecked_subsystems
                log.debug { "[cognitive_architecture] bottleneck_report: #{bottlenecked.size} bottlenecked" }
                {
                  bottlenecked_count: bottlenecked.size,
                  subsystems:         bottlenecked.map(&:to_h)
                }
              end

              def architecture_health_report(**)
                health = engine.architecture_health
                log.debug { "[cognitive_architecture] architecture_health: #{health.round(3)}" }
                {
                  health:       health,
                  health_label: label_for_health(health),
                  active_count: engine.active_subsystems.size
                }
              end

              def architecture_graph_report(**)
                log.debug { '[cognitive_architecture] building architecture_graph' }
                engine.architecture_graph
              end

              def downstream_subsystems(name:, max_depth: 5, **)
                log.debug { "[cognitive_architecture] downstream traversal from: #{name} (max_depth=#{max_depth})" }
                reachable = engine.downstream(name: name, max_depth: max_depth)
                {
                  source:    name,
                  reachable: reachable.map(&:to_h),
                  count:     reachable.size
                }
              rescue Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :downstream_subsystems)
                { success: false, status: :error, message: e.message }
              end

              def update_cognitive_architecture(**)
                log.debug { '[cognitive_architecture] running decay cycle' }
                result = engine.decay_all
                { success: true, status: :updated, decayed: result[:decayed] }
              end

              def cognitive_architecture_stats(**)
                log.debug { 'action=cognitive_architecture_stats status=requested' }
                engine.to_h
              end

              include Legion::Extensions::Agentic::Self::Architecture::Helpers::SubsystemState
            end
          end
        end
      end
    end
  end
end
