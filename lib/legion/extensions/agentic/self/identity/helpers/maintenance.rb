# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/runners/entra'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            # Automatic maintenance requires explicit permission per operation
            # and a live Data connection. Direct runner calls remain independent.
            module Maintenance
              def runner_class
                Legion::Extensions::Agentic::Self::Identity::Runners::Entra
              end

              def enabled?
                identity = Legion::Extensions::Agentic::Self.settings[:identity]
                entra = identity[:entra] if identity.is_a?(Hash)
                entra.is_a?(Hash) && entra[maintenance_switch] == true && data_connected? == true
              rescue IOError, SystemCallError => e
                handle_exception(e, level: :warn, operation: :identity_actor_enabled)
                false
              end

              # Every checks enabled? on admission. Recheck before dispatch in
              # case the operator disabled a timer that is already running.
              def manual
                return { skipped: true, reason: :maintenance_disabled } unless enabled?

                super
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
