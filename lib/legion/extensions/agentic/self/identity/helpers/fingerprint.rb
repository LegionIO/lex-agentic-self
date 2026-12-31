# frozen_string_literal: true

require 'legion/json/helper'

require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/logging'
require 'legion/data/helper'
require 'legion/data/local'
require 'legion/extensions/agentic/self/identity/helpers/dimensions'
require 'legion/json'
require 'legion/extensions/agentic/self/snapshot_fields'
require 'sequel'
require 'time'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            module BehavioralState
              include Legion::Logging::Helper

              def identity_fingerprint
                @identity_fingerprint ||= Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint.new
              end
            end

            class Fingerprint
              include Legion::JSON::Helper
              include Legion::Logging::Helper
              include Legion::Data::Helper

              PERSISTENCE_FORMAT = 2

              attr_reader :model, :observation_count, :entropy_history

              def initialize(local_persistence: true, seed_from_observation: false, **)
                @model = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions.new_identity_model
                @observation_count = 0
                @entropy_history = []
                @local_persistence = local_persistence
                @seed_from_observation = seed_from_observation
                @local_previously_available = false
                load_from_local if @local_persistence
              end

              def observe(dimension:, value:, **)
                return unless Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS.include?(dimension)

                limits = Legion::Extensions::Agentic::Self.settings[:identity]
                Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: limits)
                alpha = limits[:observation_alpha]
                dim = @model[dimension]
                dim[:observations] += 1
                @observation_count += 1

                # A scoped profile starts with measured behavior. Standalone
                # fingerprints retain their historical neutral prior.
                old_mean = @seed_from_observation && dim[:observations] == 1 ? value : dim[:mean]
                dim[:mean] = (alpha * value) + ((1.0 - alpha) * old_mean)
                dim[:variance] = ((1.0 - alpha) * dim[:variance]) +
                                 (alpha * (value - old_mean) * (value - dim[:mean]))
                dim[:last_observed] = Time.now.utc
              end

              def observe_all(observations:, **)
                observations.each { |dim, value| observe(dimension: dim, value: value) }
              end

              def current_entropy(observations: {}, **)
                entropy = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions.compute_entropy(observations: observations, model: @model)
                limits = Legion::Extensions::Agentic::Self.settings[:identity]
                Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: limits)
                limit = limits[:max_history]
                @entropy_history << { entropy: entropy, at: Time.now.utc }
                @entropy_history.shift(@entropy_history.size - limit) if @entropy_history.size > limit
                log.debug { "action=current_entropy dimensions=#{observations.size} history=#{@entropy_history.size}" }
                entropy
              end

              def entropy_trend(window: Legion::Extensions::Agentic::Self.settings[:identity][:trend_window], **)
                recent = @entropy_history.last(window)
                return :stable if recent.size < 2

                values = recent.map { |e| e[:entropy] }
                first_half = values[0...(values.size / 2)]
                second_half = values[(values.size / 2)..]

                diff = (second_half.sum / second_half.size) - (first_half.sum / first_half.size)
                limits = Legion::Extensions::Agentic::Self.settings[:identity]
                Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: limits)
                delta = limits[:trend_delta]
                if diff > delta
                  :rising
                elsif diff < -delta
                  :falling
                else
                  :stable
                end
              end

              def maturity(**)
                limits = Legion::Extensions::Agentic::Self.settings[:identity]
                Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: limits)
                if @observation_count < limits[:developing_at]
                  :nascent
                elsif @observation_count < limits[:established_at]
                  :developing
                elsif @observation_count < limits[:mature_at]
                  :established
                else
                  :mature
                end
              end

              def to_h(**)
                {
                  model:                @model.transform_values(&:dup),
                  observation_count:    @observation_count,
                  maturity:             maturity,
                  entropy_history_size: @entropy_history.size
                }
              end

              def snapshot(**)
                model = @model.transform_values do |row|
                  row.merge(last_observed: row[:last_observed]&.iso8601(9))
                end
                { format: Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint::PERSISTENCE_FORMAT, model: model, entropy_history: history_entries }
              end

              def restore(snapshot:, **)
                Legion::Extensions::Agentic::Self::SnapshotFields.object(value: snapshot)
                model = Legion::Extensions::Agentic::Self::SnapshotFields.object(value: snapshot[:model])
                format = snapshot.fetch(:format, 1)
                unless [1, Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint::PERSISTENCE_FORMAT].include?(format)
                  raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'unsupported fingerprint format'
                end

                dimensions = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS.to_h do |name|
                  row = Legion::Extensions::Agentic::Self::SnapshotFields.object(value: model[name])
                  variance = Legion::Extensions::Agentic::Self::SnapshotFields.unit(value: row[:variance])
                  observed = row[:last_observed]
                  [name, { mean:          Legion::Extensions::Agentic::Self::SnapshotFields.unit(value: row[:mean]),
                           variance:      format == 1 ? variance**2 : variance,
                           observations:  Legion::Extensions::Agentic::Self::SnapshotFields.count(value: row[:observations]),
                           last_observed: observed.nil? ? nil : Legion::Extensions::Agentic::Self::SnapshotFields.timestamp(value: observed) }]
                end
                history = Legion::Extensions::Agentic::Self::SnapshotFields.list(value: snapshot[:entropy_history],
                                                                                 limit: Legion::Extensions::Agentic::Self::IDENTITY_HISTORY_LIMIT).map do |row|
                  Legion::Extensions::Agentic::Self::SnapshotFields.object(value: row)
                  { entropy: Legion::Extensions::Agentic::Self::SnapshotFields.unit(value: row[:entropy]),
                    at:      Legion::Extensions::Agentic::Self::SnapshotFields.timestamp(value: row[:at]) }
                end
                @model = dimensions
                @observation_count = dimensions.values.sum { |row| row[:observations] }
                @entropy_history = history
              end

              def save_to_local(**)
                unless local_available?
                  if @local_previously_available
                    log.warn 'lex-identity: local persistence unavailable after being available'
                    return false
                  end

                  return nil
                end

                require 'legion/extensions/agentic/self/identity/local_models'
                names = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS.map(&:to_s)
                stored = Legion::Data::Model::Local::Identity::Fingerprint.read_state(dimensions: names)
                format, history = persistence_representation(meta: stored[:metadata], row_count: stored[:row_count])
                dimensions = @model.map do |dimension, values|
                  variance = format == :legacy ? Math.sqrt(values[:variance]) : values[:variance]
                  values.merge(dimension: dimension.to_s, variance: variance)
                end
                encoded = format == :legacy ? history_entries : history.merge(format: PERSISTENCE_FORMAT, entries: history_entries)
                metadata = { observation_count: @observation_count, entropy_history: json_dump(encoded) }
                saved = Legion::Data::Model::Local::Identity::Fingerprint.save_state(
                  dimensions: dimensions, metadata: metadata, expected_metadata: stored[:metadata]
                )
                unless saved
                  log.warn { 'action=save_identity_state result=not_completed no_rollback=true' }
                  return false
                end
                log.info { "action=save_identity_state dimensions=#{dimensions.size} observations=#{@observation_count} format=#{format}" }
                true
              rescue Sequel::Error, IOError, SystemCallError => e
                error = RuntimeError.new('fingerprint write not completed; partial effects may remain')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :identity_fingerprint_save, source_class: e.class.name)
                false
              rescue Legion::JSON::ParseError, Legion::Extensions::Agentic::Self::InvalidSnapshot => e
                error = RuntimeError.new('Identity storage representation is unconfirmed; no save attempted')
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :warn, operation: :identity_fingerprint_save, source_class: e.class.name)
                false
              end

              def load_from_local(**)
                return unless local_available?

                require 'legion/extensions/agentic/self/identity/local_models'
                names = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS.map(&:to_s)
                stored = Legion::Data::Model::Local::Identity::Fingerprint.read_state(dimensions: names)
                state, count = local_state(meta: stored[:metadata], rows: stored[:dimensions], row_count: stored[:row_count])
                restore(snapshot: state)
                @observation_count = count unless count.nil?
                log.debug { "action=load_identity_state dimensions=#{stored[:dimensions].size} observations=#{@observation_count}" }
                true
              rescue Sequel::Error => e
                error = Sequel::Error.new('fingerprint read failed')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :identity_fingerprint_load, source_class: e.class.name)
                false
              rescue Legion::JSON::ParseError, Legion::Extensions::Agentic::Self::InvalidSnapshot => e
                # Parser exceptions can embed the original private metadata.
                error = e.class.new('Invalid local fingerprint data')
                frames = e.backtrace_locations || caller_locations(0, 8)
                error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
                handle_exception(error, level: :warn, operation: :identity_fingerprint_decode)
                false
              end

              def history_entries
                @entropy_history.map { |row| row.merge(at: row[:at].iso8601(9)) }
              end

              def persistence_representation(meta:, row_count:, **)
                if meta.nil?
                  raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'Unconfirmed identity rows without metadata' unless row_count.zero?

                  return [:format2, { format: PERSISTENCE_FORMAT, entries: [] }]
                end
                raw = meta[:entropy_history]
                raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'Missing identity representation' unless raw.is_a?(String) && !raw.empty?

                history = json_load(raw)
                return [:legacy, history] if history.is_a?(Array)
                return [:format2, history] if history.is_a?(Hash) && history[:format] == PERSISTENCE_FORMAT

                raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'Unsupported identity representation'
              end

              def local_state(meta:, rows:, row_count: rows.size, **)
                count = Legion::Extensions::Agentic::Self::SnapshotFields.count(value: meta[:observation_count]) if meta
                format, history = persistence_representation(meta: meta, row_count: row_count)
                legacy = format == :legacy
                model = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions.new_identity_model
                rows.each do |row|
                  dimension = model.keys.find { |key| key.to_s == row[:dimension] }
                  next unless dimension

                  variance = Legion::Extensions::Agentic::Self::SnapshotFields.unit(value: row[:variance])
                  model[dimension] = row.slice(:mean, :observations, :last_observed)
                                        .merge(variance: legacy ? variance**2 : variance)
                end
                [
                  { format: Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint::PERSISTENCE_FORMAT, model: model,
entropy_history: legacy ? history : history[:entries] }, count
                ]
              end

              def local_available?
                return false unless @local_persistence

                available = local_data_connected?
                @local_previously_available = true if available
                available
              end
            end
          end
        end
      end
    end
  end
end
