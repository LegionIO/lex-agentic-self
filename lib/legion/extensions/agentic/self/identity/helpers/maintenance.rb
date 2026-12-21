# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/runners/entra'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            # Both identity timers run local maintenance. A disconnected host
            # must not invoke the worker model or produce downstream tasks.
            module Maintenance
              def runner_class
                Legion::Extensions::Agentic::Self::Identity::Runners::Entra
              end

              def enabled?
                data_connected? == true
              rescue IOError, SystemCallError => e
                handle_exception(e, level: :warn, operation: :identity_actor_enabled)
                false
              end

              def use_runner? = false
              def check_subtask? = false
              def generate_task? = false
            end
          end
        end
      end
    end
  end
end
