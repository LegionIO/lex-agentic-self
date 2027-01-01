# frozen_string_literal: true

require 'legion/extensions/agentic/self/default_mode_network/helpers/constants'
require 'legion/extensions/agentic/self/default_mode_network/helpers/wandering_thought'
require 'legion/extensions/agentic/self/default_mode_network/helpers/dmn_engine'
require 'legion/extensions/agentic/self/default_mode_network/runners/default_mode_network'

module Legion
  module Extensions
    module Agentic
      module Self
        module DefaultModeNetwork
          class Client
            include Legion::Extensions::Agentic::Self::DefaultModeNetwork::Runners::DefaultModeNetwork

            def initialize(dmn_engine: nil, **)
              @dmn_engine = dmn_engine || Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::DmnEngine.new
            end

            attr_reader :dmn_engine
          end
        end
      end
    end
  end
end
