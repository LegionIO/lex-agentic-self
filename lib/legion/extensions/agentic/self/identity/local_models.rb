# frozen_string_literal: true

require 'legion/data/local'
require 'legion/data/helper'
require 'legion/data/models/local'
require 'legion/logging'

# The existing migration owns these tables. Load the genuine named models only
# after native Local setup/migration; on binds each operation without a DB handle.
module Legion
  module Data
    module Model
      module Local
        module Identity
          extend Legion::Data::Helper

          class Meta < local_data_model(:identity_meta)
            extend Legion::Data::Model::Local
          end

          class Fingerprint < local_data_model(:identity_fingerprint)
            extend Legion::Data::Model::Local

            def self.read_state(dimensions:, **)
              before = Legion::Data::Model::Local::Identity::Meta.on.order(:id).first
              rows = on.where(dimension: dimensions).order(:id).all
              after = Legion::Data::Model::Local::Identity::Meta.on.order(:id).first
              raise Sequel::Error, 'Identity metadata changed during read' unless before == after

              { metadata: before, dimensions: rows, row_count: on.count }
            end

            def self.save_state(dimensions:, metadata:, expected_metadata:, **)
              # Each write is independently checked. There is no transaction,
              # rollback, lock or coherent-multirow-snapshot promise.
              relation = Legion::Data::Model::Local::Identity::Meta.on
              existing = relation.order(:id).first
              unless existing && metadata.all? { |key, value| existing[key] == value }
                return false unless existing == expected_metadata

                if existing
                  return false unless relation.where(existing).update(metadata) == 1
                else
                  relation.insert_conflict(target: :id).insert(metadata.merge(id: 1))
                end
              end
              stored = relation.order(:id).first
              return false unless stored && metadata.all? { |key, value| stored[key] == value }

              dimensions.each do |values|
                return false unless write_dimension(values: values, metadata: stored)
              end
              relation.where(stored).count == 1
            end

            def self.write_dimension(values:, metadata:, **)
              relation = on.where(dimension: values.fetch(:dimension))
              guard = Legion::Data::Model::Local::Identity::Meta.on.where(metadata).select(:id).exists
              return true if relation.where(guard).where(values).first

              existing = relation.first
              if existing
                return false unless relation.where(existing).where(guard).update(values) == 1
              else
                return false unless Legion::Data::Model::Local::Identity::Meta.on.where(metadata).count == 1

                on.insert_conflict(target: :dimension).insert(values)
              end
              !!relation.where(guard).where(values).first
            end
          end
        end
      end
    end
  end
end
