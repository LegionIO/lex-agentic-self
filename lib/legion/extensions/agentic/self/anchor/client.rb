# frozen_string_literal: true

require 'securerandom'
require 'legion/extensions/agentic/self/anchor/version'
require 'legion/extensions/agentic/self/anchor/helpers/constants'
require 'legion/extensions/agentic/self/anchor/helpers/anchor'
require 'legion/extensions/agentic/self/anchor/helpers/chain'
require 'legion/extensions/agentic/self/anchor/helpers/anchor_engine'
require 'legion/extensions/agentic/self/anchor/runners/cognitive_anchor'

module Legion
  module Extensions
    module Agentic
      module Self
        module Anchor
          class Client
            include Legion::Extensions::Agentic::Self::Anchor::Runners::CognitiveAnchor
          end
        end
      end
    end
  end
end
