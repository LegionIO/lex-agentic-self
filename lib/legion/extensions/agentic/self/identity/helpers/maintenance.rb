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
                permitted = entra.is_a?(Hash) && entra[maintenance_switch] == true
                enabled = permitted && data_connected? == true
                log.debug { "action=maintenance_admission switch=#{maintenance_switch} permitted=#{permitted} enabled=#{enabled}" }
                enabled
              rescue IOError, SystemCallError => e
                handle_exception(e, level: :warn, operation: :identity_actor_enabled)
                false
              end

              # Every checks enabled? on admission. Recheck before dispatch in
              # case the operator disabled a timer that is already running.
              def initialize(**)
                super
                admitted = enabled?
                log.info { "action=initialize_identity_maintenance switch=#{maintenance_switch} enabled=#{admitted}" }
                cancel unless admitted
              end

              def manual(**)
                unless enabled?
                  log.debug { "action=maintenance status=skipped switch=#{maintenance_switch} reason=maintenance_disabled" }
                  return { skipped: true, reason: :maintenance_disabled }
                end

                super()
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
