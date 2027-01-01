# frozen_string_literal: true

require 'legion/logging'

require 'legion/extensions/agentic/self/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module Metacognition
          module Helpers
            module RegistryEntries
              include Legion::Logging::Helper

              def build_entry(name:, module_name:, category:, **opts)
                limits = Legion::Extensions::Agentic::Self.settings[:metacognition]
                Legion::Extensions::Agentic::Self::Helpers::Validation.metacognition!(values: limits)
                {
                  name:                 name,
                  module_name:          module_name,
                  category:             category.to_s,
                  description:          opts[:description],
                  cognitive_concept:    opts[:cognitive_concept],
                  metaphor_description: opts[:metaphor_description],
                  build_batch:          opts[:build_batch],
                  build_date:           Time.now.utc,
                  status:               'active',
                  health_score:         limits[:initial_health_score],
                  spec_count:           opts.fetch(:spec_count, 0),
                  spec_pass_count:      opts.fetch(:spec_pass_count, 0)
                }
              end

              def store
                @store ||= Legion::Extensions::Agentic::Self::Metacognition::Helpers::RegistryStore.new
              end
            end

            class RegistryStore
              include Legion::Logging::Helper

              def initialize
                @extensions = {}
                @mutex = Mutex.new
              end

              def register(entry)
                log.debug { 'action=register_extension_state' }
                @mutex.synchronize do
                  now = Time.now.utc
                  defaults = { invocation_count: 0, health_score: Legion::Extensions::Agentic::Self.settings[:metacognition][:initial_health_score] }
                  @extensions[entry[:name]] = defaults.merge(entry).merge(created_at: now, updated_at: now)
                end
              end

              def deregister(name)
                log.debug { 'action=deregister_extension_state' }
                @mutex.synchronize { @extensions.delete(name) }
              end

              def get(name)
                @mutex.synchronize { @extensions[name]&.dup }
              end

              def list(status: nil, category: nil, **)
                @mutex.synchronize do
                  result = @extensions.values
                  result = result.select { |e| e[:status] == status.to_s } if status
                  result = result.select { |e| e[:category] == category.to_s } if category
                  result.map(&:dup)
                end
              end

              def update(name, attrs)
                @mutex.synchronize do
                  return nil unless @extensions[name]

                  @extensions[name] = @extensions[name].merge(attrs).merge(updated_at: Time.now.utc)
                  @extensions[name].dup
                end
              end

              def category_distribution
                @mutex.synchronize do
                  @extensions.values.group_by { |e| e[:category] }.transform_values(&:count)
                end
              end

              def count
                @mutex.synchronize { @extensions.size }
              end

              def by_health(threshold: Legion::Extensions::Agentic::Self.settings[:metacognition][:health_thresholds][:fair], **)
                @mutex.synchronize do
                  @extensions.values.select { |e| e[:health_score] && e[:health_score] < threshold }.map(&:dup)
                end
              end
            end
          end
        end
      end
    end
  end
end
