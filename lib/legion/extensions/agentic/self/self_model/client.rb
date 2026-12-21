# frozen_string_literal: true

require 'legion/extensions/agentic/self/self_model/runners/self_model'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfModel
          class Client
            include Legion::Extensions::Agentic::Self::SelfModel::Runners::SelfModel

            def initialize(model: nil, **)
              @model = model || Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel.new
            end
          end
        end
      end
    end
  end
end
