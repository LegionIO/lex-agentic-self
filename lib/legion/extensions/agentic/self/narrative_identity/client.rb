# frozen_string_literal: true

require 'legion/extensions/agentic/self/narrative_identity/version'
require 'legion/extensions/agentic/self/narrative_identity/helpers/constants'
require 'legion/extensions/agentic/self/narrative_identity/helpers/episode'
require 'legion/extensions/agentic/self/narrative_identity/helpers/theme'
require 'legion/extensions/agentic/self/narrative_identity/helpers/chapter'
require 'legion/extensions/agentic/self/narrative_identity/helpers/narrative_engine'
require 'legion/extensions/agentic/self/narrative_identity/runners/narrative_identity'

module Legion
  module Extensions
    module Agentic
      module Self
        module NarrativeIdentity
          class Client
            include Legion::Extensions::Agentic::Self::NarrativeIdentity::Runners::NarrativeIdentity

            attr_reader :engine

            def initialize(engine: nil, **)
              @engine          = engine || Legion::Extensions::Agentic::Self::NarrativeIdentity::Helpers::NarrativeEngine.new
              @default_engine  = @engine
            end
          end
        end
      end
    end
  end
end
