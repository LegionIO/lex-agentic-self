# frozen_string_literal: true

require 'legion/logging/helper'
require 'legion/extensions/agentic/self/identity/helpers/dimensions'
require 'legion/extensions/agentic/self/identity/helpers/fingerprint'
require 'legion/extensions/agentic/self/identity/runners/identity'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          class Client
            include Legion::Logging::Helper
            include Legion::Extensions::Agentic::Self::Identity::Runners::Identity

            def initialize(**)
              @identity_fingerprint = Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint.new
            end

            private

            attr_reader :identity_fingerprint
          end
        end
      end
    end
  end
end
