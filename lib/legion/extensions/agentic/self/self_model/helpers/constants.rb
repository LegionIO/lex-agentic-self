# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfModel
          module Helpers
            module Constants
              MAX_CAPABILITIES      = 100
              MAX_HISTORY           = 200

              CAPABILITY_STATES = %i[unknown developing competent expert].freeze
              KNOWLEDGE_STATES  = %i[ignorant aware familiar expert].freeze

              CONFIDENCE_LABELS = %i[very_low low moderate high very_high].freeze
              CALIBRATION_LABELS = %i[excellent good fair poor uncalibrated].freeze
            end
          end
        end
      end
    end
  end
end
