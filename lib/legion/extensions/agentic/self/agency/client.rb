# frozen_string_literal: true

require 'legion/extensions/agentic/self/agency/version'
require 'legion/extensions/agentic/self/agency/helpers/constants'
require 'legion/extensions/agentic/self/agency/helpers/outcome_event'
require 'legion/extensions/agentic/self/agency/helpers/efficacy_model'
require 'legion/extensions/agentic/self/agency/runners/agency'

module Legion
  module Extensions
    module Agentic
      module Self
        module Agency
          class Client
            include Legion::Extensions::Agentic::Self::Agency::Runners::Agency

            attr_reader :efficacy_model

            def initialize(efficacy_model: nil, **)
              @efficacy_model = efficacy_model || Legion::Extensions::Agentic::Self::Agency::Helpers::EfficacyModel.new
            end
          end
        end
      end
    end
  end
end
