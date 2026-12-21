# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/self/identity/helpers/maintenance'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Actor
            # Periodic orphan detection: scans active workers for disabled Entra apps
            # or inactive owners. Runs every 4 hours by default.
            # Requires legion-data for worker records.
            class OrphanCheck < Legion::Extensions::Actors::Every
              include Legion::Extensions::Agentic::Self::Identity::Helpers::Maintenance

              def runner_function
                'check_orphans'
              end

              def time
                interval = Legion::Extensions::Agentic::Self.settings[:identity][:entra][:orphan_check_interval]
                raise ArgumentError, 'expected a positive orphan_check interval' unless interval.is_a?(Integer) && interval.positive?

                interval
              end
            end
          end
        end
      end
    end
  end
end
