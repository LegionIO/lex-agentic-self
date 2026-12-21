# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Self
        module RelationshipArc
          module Helpers
            module Constants
              CHAPTERS = %i[formative developing established deepening].freeze

              MILESTONE_TYPES = %i[
                first_interaction first_direct_address stage_transition
                prediction_accuracy communication_shift absence_return
              ].freeze

              MAX_MILESTONES = 200

              BOND_STAGE_ORDER = %i[initial forming established deep].freeze

              TAG_PREFIX = %w[bond relationship_arc].freeze
              MILESTONE_TAG_PREFIX = %w[bond milestone].freeze
            end
          end
        end
      end
    end
  end
end
