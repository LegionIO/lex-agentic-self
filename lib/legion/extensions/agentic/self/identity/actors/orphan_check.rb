# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/self/identity/helpers/maintenance'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Actor
            # When enabled, check active workers every four hours by default.
            class OrphanCheck < Legion::Extensions::Actors::Every
              def remote_invocable? = false

              include Legion::Extensions::Agentic::Self::Identity::Helpers::Maintenance

              def runner_function
                log.debug { 'action=select_job function=check_orphans' }
                'check_orphans'
              end

              def time
                interval = Legion::Extensions::Agentic::Self.settings[:identity][:entra][:orphan_check_interval]
                raise ArgumentError, 'expected a positive orphan_check interval' unless interval.is_a?(Integer) && interval.positive?

                interval
              end

              def maintenance_switch = :orphan_check_enabled
            end
          end
        end
      end
    end
  end
end
