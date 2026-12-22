# frozen_string_literal: true

require 'legion/logging/helper'
require 'legion/extensions/agentic/self/reflection/helpers/constants'
require 'legion/extensions/agentic/self/reflection/helpers/reflection'
require 'legion/extensions/agentic/self/reflection/helpers/reflection_store'
require 'legion/extensions/agentic/self/reflection/helpers/monitors'
require 'legion/extensions/agentic/self/reflection/helpers/llm_enhancer'
require 'legion/extensions/agentic/self/reflection/runners/reflection'

module Legion
  module Extensions
    module Agentic
      module Self
        module Reflection
          class Client
            include Legion::Logging::Helper
            include Legion::Extensions::Agentic::Self::Reflection::Runners::Reflection

            attr_reader :reflection_store

            def initialize(store: nil, **)
              @reflection_store = store || Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionStore.new
            end
          end
        end
      end
    end
  end
end
