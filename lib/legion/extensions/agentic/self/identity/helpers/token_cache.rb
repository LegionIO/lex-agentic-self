# frozen_string_literal: true

require 'legion/extensions/agentic/self/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            module TokenCache
              @mutex = Mutex.new
              @tokens = {}

              module_function

              def store(worker_id:, token:, expires_in:, **)
                @mutex.synchronize do
                  @tokens[worker_id] = {
                    access_token: token,
                    expires_at:   Time.now + expires_in,
                    acquired_at:  Time.now
                  }
                end
              end

              def fetch(worker_id:, **)
                @mutex.synchronize do
                  entry = @tokens[worker_id]
                  return nil unless entry
                  return nil if Time.now >= entry[:expires_at]

                  entry
                end
              end

              def approaching_expiry?(worker_id:, buffer: Legion::Extensions::Agentic::Self.settings[:identity][:entra][:token_refresh_buffer], **)
                raise ArgumentError, 'invalid token refresh buffer' unless buffer.is_a?(Integer) && buffer >= 0

                @mutex.synchronize do
                  entry = @tokens[worker_id]
                  return true unless entry

                  (entry[:expires_at] - Time.now) < buffer
                end
              end

              def clear(worker_id:, **)
                @mutex.synchronize { @tokens.delete(worker_id) }
              end

              def clear_all
                @mutex.synchronize { @tokens.clear }
              end
            end
          end
        end
      end
    end
  end
end
