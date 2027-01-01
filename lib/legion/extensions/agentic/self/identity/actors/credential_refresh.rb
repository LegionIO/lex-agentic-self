# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/self/identity/helpers/maintenance'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Actor
            class CredentialRefresh < Legion::Extensions::Actors::Every
              def remote_invocable? = false

              include Legion::Extensions::Agentic::Self::Identity::Helpers::Maintenance

              def runner_function
                log.debug { 'action=select_job function=credential_refresh_cycle' }
                'credential_refresh_cycle'
              end

              def time
                interval = Legion::Extensions::Agentic::Self.settings[:identity][:entra][:credential_refresh_interval]
                raise ArgumentError, 'expected a positive credential_refresh interval' unless interval.is_a?(Integer) && interval.positive?

                interval
              end

              def maintenance_switch = :rotation_enabled
            end
          end
        end
      end
    end
  end
end
