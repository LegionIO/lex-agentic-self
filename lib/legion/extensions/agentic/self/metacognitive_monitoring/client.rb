# frozen_string_literal: true

require 'legion/extensions/agentic/self/metacognitive_monitoring/version'
require 'legion/extensions/agentic/self/metacognitive_monitoring/helpers/constants'
require 'legion/extensions/agentic/self/metacognitive_monitoring/helpers/monitoring_judgment'
require 'legion/extensions/agentic/self/metacognitive_monitoring/helpers/calibration_tracker'
require 'legion/extensions/agentic/self/metacognitive_monitoring/helpers/monitoring_engine'

require 'legion/extensions/agentic/self/metacognitive_monitoring/runners/metacognitive_monitoring'

module Legion
  module Extensions
    module Agentic
      module Self
        module MetacognitiveMonitoring
          class Client
            include Legion::Extensions::Agentic::Self::MetacognitiveMonitoring::Runners::MetacognitiveMonitoring

            def initialize(engine: nil, **)
              @monitoring_engine = engine || Legion::Extensions::Agentic::Self::MetacognitiveMonitoring::Helpers::MonitoringEngine.new
            end

            attr_reader :monitoring_engine
          end
        end
      end
    end
  end
end
