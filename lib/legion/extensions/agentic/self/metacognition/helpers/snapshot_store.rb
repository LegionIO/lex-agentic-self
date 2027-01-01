# frozen_string_literal: true

require 'legion/logging'

require 'legion/extensions/agentic/self/helpers/validation'

module Legion
  module Extensions
    module Agentic
      module Self
        module Metacognition
          module Helpers
            module IntrospectionState
              include Legion::Logging::Helper

              def snapshot_store
                @snapshot_store ||= Legion::Extensions::Agentic::Self::Metacognition::Helpers::SnapshotStore.new
              end

              def capability_summary
                latest = snapshot_store.latest
                return {} unless latest&.dig(:capabilities)

                latest[:capabilities].transform_values { |v| v[:active] }
              end
            end

            class SnapshotStore
              include Legion::Logging::Helper

              attr_reader :snapshots

              def initialize(**)
                @snapshots = []
              end

              def store(model)
                limits = Legion::Extensions::Agentic::Self.settings[:metacognition]
                Legion::Extensions::Agentic::Self::Helpers::Validation.metacognition!(values: limits)
                log.debug { "action=store_snapshot retained=#{@snapshots.size}" }
                @snapshots << model
                excess = @snapshots.size - limits[:max_snapshots]
                @snapshots.shift(excess) if excess.positive?
                model
              end

              def latest
                @snapshots.last
              end

              def stale?
                return true if @snapshots.empty?

                limits = Legion::Extensions::Agentic::Self.settings[:metacognition]
                Legion::Extensions::Agentic::Self::Helpers::Validation.metacognition!(values: limits)
                return true if limits[:snapshot_ttl].zero? || limits[:max_snapshots].zero?

                age = Time.now.utc - (latest[:assembled_at] || Time.at(0))
                age > limits[:snapshot_ttl]
              end

              def history(limit: Legion::Extensions::Agentic::Self.settings[:metacognition][:history_limit], **)
                @snapshots.last(limit)
              end

              def architecture_changes
                return [] if @snapshots.size < 2

                changes = []
                @snapshots.each_cons(2) do |prev, curr|
                  prev_loaded = prev.dig(:architecture, :loaded) || []
                  curr_loaded = curr.dig(:architecture, :loaded) || []

                  added = curr_loaded - prev_loaded
                  removed = prev_loaded - curr_loaded

                  next if added.empty? && removed.empty?

                  changes << {
                    at:      curr[:assembled_at],
                    added:   added,
                    removed: removed
                  }
                end
                changes
              end

              def health_trend(limit: Legion::Extensions::Agentic::Self.settings[:metacognition][:health_trend_limit], **)
                recent = @snapshots.last(limit)
                recent.filter_map do |s|
                  health = s.dig(:cognitive, :health)
                  next unless health

                  { at: s[:assembled_at], health: health }
                end
              end

              def size
                @snapshots.size
              end

              def clear
                log.debug { "action=clear_snapshots count=#{@snapshots.size}" }
                @snapshots.clear
              end
            end
          end
        end
      end
    end
  end
end
