# frozen_string_literal: true

require 'time'

module Legion
  module Extensions
    module Agentic
      module Self
        class InvalidSnapshot < ArgumentError; end

        module SnapshotFields
          module_function

          def object(value:, **)
            raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid self snapshot object' unless value.is_a?(Hash)

            value
          end

          def list(value:, limit:, **)
            raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid self snapshot list' unless value.is_a?(Array) && value.size <= limit

            value
          end

          def count(value:, **)
            raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid self snapshot count' unless value.is_a?(Integer) && value >= 0

            value
          end

          def unit?(value:, **)
            (value.is_a?(Integer) || (value.is_a?(Float) && value.finite?)) && value.between?(0, 1)
          end

          def unit(value:, **)
            raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid self snapshot score' unless unit?(value: value)

            value
          end

          def timestamp(value:, **)
            return value.getutc if value.is_a?(Time)
            unless value.is_a?(String) && value.ascii_only? && value.bytesize <= 64
              raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid self snapshot timestamp'
            end

            begin
              Time.iso8601(value).utc
            rescue ArgumentError => e
              raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid self snapshot timestamp', e.backtrace, cause: nil
            end
          end

          def member(value:, choices:, **)
            choices.find do |item|
              item == value || item.to_s == value
            end || raise(Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid self snapshot label')
          end
        end
      end
    end
  end
end
