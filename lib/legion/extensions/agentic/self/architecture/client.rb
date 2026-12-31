# frozen_string_literal: true

require 'legion/extensions/agentic/self/architecture/version'
require 'legion/extensions/agentic/self/architecture/helpers/constants'
require 'legion/extensions/agentic/self/architecture/helpers/subsystem'
require 'legion/extensions/agentic/self/architecture/helpers/connection'
require 'legion/extensions/agentic/self/architecture/helpers/architecture_engine'
require 'legion/extensions/agentic/self/architecture/runners/cognitive_architecture'

module Legion
  module Extensions
    module Agentic
      module Self
        module Architecture
          class Client
            include Legion::Extensions::Agentic::Self::Architecture::Runners::CognitiveArchitecture

            def initialize(**)
              @engine = Legion::Extensions::Agentic::Self::Architecture::Helpers::ArchitectureEngine.new
            end
          end
        end
      end
    end
  end
end
