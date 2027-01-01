# frozen_string_literal: true

require 'legion/extensions/agentic/self/architecture/helpers/errors'

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Architecture
          module Helpers
            module SubsystemState
              include Legion::Logging::Helper

              def engine
                @engine ||= Legion::Extensions::Agentic::Self::Architecture::Helpers::ArchitectureEngine.new
              end

              def label_for_health(health)
                Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::HEALTH_LABELS.each do |range, label|
                  return label if range.cover?(health)
                end
                :critical
              end
            end

            class ArchitectureEngine
              include Legion::Logging::Helper

              include Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants

              def initialize
                @subsystems  = {}
                @connections = {}
              end

              def register_subsystem(name:, subsystem_type:, health: Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::DEFAULT_HEALTH, **)
                log.debug { "action=register_subsystem existing=#{@subsystems.size}" }
                unless Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::SUBSYSTEM_TYPES.include?(subsystem_type.to_sym)
                  raise Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError,
                        "invalid subsystem_type: #{subsystem_type.inspect}, must be one of #{Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::SUBSYSTEM_TYPES}"
                end
                if @subsystems.key?(name.to_sym)
                  raise Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError,
                        "subsystem '#{name}' already registered"
                end
                if @subsystems.size >= Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::MAX_SUBSYSTEMS
                  raise Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError,
                        "max subsystems (#{Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::MAX_SUBSYSTEMS}) reached"
                end

                subsystem = Legion::Extensions::Agentic::Self::Architecture::Helpers::Subsystem.new(name: name, subsystem_type: subsystem_type, health: health)
                @subsystems[subsystem.name] = subsystem
                subsystem
              end

              def create_connection(source_name:, target_name:, connection_type: :informational, weight: 0.5, **)
                log.debug { "action=create_connection existing=#{@connections.size}" }
                unless Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::CONNECTION_TYPES.include?(connection_type.to_sym)
                  raise Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError,
                        "invalid connection_type: #{connection_type.inspect}, must be one of #{Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::CONNECTION_TYPES}"
                end
                if @connections.size >= Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::MAX_CONNECTIONS
                  raise Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError,
                        "max connections (#{Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::MAX_CONNECTIONS}) reached"
                end

                source = find_subsystem!(source_name)
                target = find_subsystem!(target_name)

                conn = Legion::Extensions::Agentic::Self::Architecture::Helpers::Connection.new(
                  source_id:       source.id,
                  target_id:       target.id,
                  connection_type: connection_type,
                  weight:          weight
                )
                @connections[conn.id] = conn
                conn
              end

              def activate_subsystem(name:, **)
                subsystem = find_subsystem!(name)
                subsystem.activate!

                excitatory_connections_from(subsystem.id).each do |conn|
                  target = subsystem_by_id(conn.target_id)
                  target&.activate!
                end

                { name: subsystem.name, status: subsystem.status, health: subsystem.health }
              end

              def degrade_subsystem(name:, **)
                subsystem = find_subsystem!(name)
                subsystem.degrade!
                { name: subsystem.name, status: subsystem.status, health: subsystem.health }
              end

              def recover_subsystem(name:, **)
                subsystem = find_subsystem!(name)
                subsystem.recover!
                { name: subsystem.name, status: subsystem.status, health: subsystem.health }
              end

              def subsystem_status(name:, **)
                find_subsystem!(name).to_h
              end

              def active_subsystems
                @subsystems.values.select { |s| s.status == :active }
              end

              def bottlenecked_subsystems
                @subsystems.values.select(&:bottlenecked?)
              end

              def connections_for(name:, **)
                subsystem = find_subsystem!(name)
                @connections.values.select do |c|
                  c.source_id == subsystem.id || c.target_id == subsystem.id
                end
              end

              def downstream(name:, max_depth: 5, **)
                start   = find_subsystem!(name)
                visited = bfs_visited(start.id, max_depth)
                visited.keys.filter_map { |sid| subsystem_by_id(sid) }.reject { |s| s.id == start.id }
              end

              def architecture_health
                return 0.0 if @subsystems.empty?

                total = @subsystems.values.sum(&:health)
                total / @subsystems.size
              end

              def architecture_graph
                {
                  nodes: @subsystems.values.map(&:to_h),
                  edges: @connections.values.map(&:to_h)
                }
              end

              def decay_all
                log.debug { "action=decay_subsystems count=#{@subsystems.size}" }
                @subsystems.each_value { |s| s.degrade!(Legion::Extensions::Agentic::Self::Architecture::Helpers::Constants::HEALTH_DECAY) }
                { decayed: @subsystems.size }
              end

              def to_h
                {
                  subsystem_count:     @subsystems.size,
                  connection_count:    @connections.size,
                  active_count:        active_subsystems.size,
                  bottlenecked_count:  bottlenecked_subsystems.size,
                  architecture_health: architecture_health
                }
              end

              def find_subsystem!(name)
                @subsystems.fetch(name.to_sym) do
                  raise Legion::Extensions::Agentic::Self::Architecture::Helpers::ValidationError, "subsystem '#{name}' not found"
                end
              end

              def subsystem_by_id(id)
                @subsystems.values.find { |s| s.id == id }
              end

              def excitatory_connections_from(source_id)
                @connections.values.select do |c|
                  c.source_id == source_id && c.connection_type == :excitatory && c.active
                end
              end

              def bfs_visited(start_id, max_depth)
                visited = {}
                queue   = [[start_id, 0]]

                until queue.empty?
                  current_id, depth = queue.shift
                  next if visited.key?(current_id)

                  visited[current_id] = depth
                  enqueue_neighbors(current_id, depth, visited, queue) if depth < max_depth
                end

                visited
              end

              def enqueue_neighbors(current_id, depth, visited, queue)
                @connections.each_value do |conn|
                  next unless conn.source_id == current_id && conn.active
                  next if visited.key?(conn.target_id)

                  queue << [conn.target_id, depth + 1]
                end
              end
            end
          end
        end
      end
    end
  end
end
