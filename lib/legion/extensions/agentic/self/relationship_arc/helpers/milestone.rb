# frozen_string_literal: true

require 'securerandom'
require 'legion/extensions/agentic/self/snapshot_fields'
require 'legion/extensions/agentic/self/relationship_arc/helpers/constants'

module Legion
  module Extensions
    module Agentic
      module Self
        module RelationshipArc
          module Helpers
            class Milestone
              attr_reader :id, :type, :description, :significance, :created_at

              def initialize(type:, description:, significance:, id: nil, created_at: nil, **)
                @id           = id || SecureRandom.uuid
                @type         = type.to_sym
                @description  = description
                @significance = significance.to_f.clamp(0.0, 1.0)
                @created_at   = created_at || Time.now.utc
              end

              def to_h
                { id: @id, type: @type, description: @description,
                  significance: @significance, created_at: @created_at.iso8601 }
              end

              def self.from_h(hash:, **)
                Legion::Extensions::Agentic::Self::SnapshotFields.object(value: hash)
                unless hash[:id].is_a?(String) && !hash[:id].empty? && hash[:description].is_a?(String)
                  raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'invalid relationship milestone'
                end

                type = Legion::Extensions::Agentic::Self::SnapshotFields.member(
                  value: hash[:type], choices: Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::MILESTONE_TYPES
                )
                new(
                  id:           hash[:id],
                  type:         type,
                  description:  hash[:description],
                  significance: Legion::Extensions::Agentic::Self::SnapshotFields.unit(value: hash[:significance]),
                  created_at:   Legion::Extensions::Agentic::Self::SnapshotFields.timestamp(value: hash[:created_at])
                )
              end
            end
          end
        end
      end
    end
  end
end
