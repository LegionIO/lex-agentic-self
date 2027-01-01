# frozen_string_literal: true

require 'legion/extensions/agentic/self/narrative_self/helpers/constants'
require 'legion/extensions/agentic/self/narrative_self/helpers/episode'
require 'legion/extensions/agentic/self/narrative_self/helpers/narrative_thread'
require 'legion/extensions/agentic/self/narrative_self/helpers/autobiography'
require 'legion/extensions/agentic/self/narrative_self/runners/narrative_self'

module Legion
  module Extensions
    module Agentic
      module Self
        module NarrativeSelf
          class Client
            include Legion::Extensions::Agentic::Self::NarrativeSelf::Runners::NarrativeSelf

            attr_reader :autobiography

            def initialize(autobiography: nil, **)
              @autobiography = autobiography || Legion::Extensions::Agentic::Self::NarrativeSelf::Helpers::Autobiography.new
            end
          end
        end
      end
    end
  end
end
