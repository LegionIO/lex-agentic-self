# frozen_string_literal: true

require 'legion/extensions/agentic/self/personality/runners/personality'

module Legion
  module Extensions
    module Agentic
      module Self
        module Personality
          class Client
            include Legion::Extensions::Agentic::Self::Personality::Runners::Personality

            attr_reader :personality_store

            def initialize(personality_store: nil, **)
              @personality_store = personality_store || Legion::Extensions::Agentic::Self::Personality::Helpers::PersonalityStore.new
            end
          end
        end
      end
    end
  end
end
