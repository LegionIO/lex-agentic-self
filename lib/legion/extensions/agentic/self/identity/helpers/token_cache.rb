# frozen_string_literal: true

require 'legion/extensions/agentic/self/settings'
require 'concurrent/map'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            module TokenCache
              TOKENS = Concurrent::Map.new

              extend self

              def store(worker_id:, token:, expires_in:, **)
                now = Time.now
                entry = { access_token: token.dup.freeze, expires_at: (now + expires_in).freeze, acquired_at: now.freeze }.freeze
                Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache::TOKENS[worker_id] = entry
                entry.transform_values(&:dup)
              end

              def fetch(worker_id:, **)
                entry = Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache::TOKENS[worker_id]
                return nil unless entry
                return nil if Time.now >= entry[:expires_at]

                entry.transform_values(&:dup)
              end

              def approaching_expiry?(worker_id:, buffer: Legion::Extensions::Agentic::Self.settings[:identity][:entra][:token_refresh_buffer], **)
                raise ArgumentError, 'invalid token refresh buffer' unless buffer.is_a?(Integer) && buffer >= 0

                entry = Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache::TOKENS[worker_id]
                return true unless entry

                (entry[:expires_at] - Time.now) < buffer
              end

              def clear(worker_id:, **)
                Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache::TOKENS.delete(worker_id)&.transform_values(&:dup)
              end

              def clear_all
                Legion::Extensions::Agentic::Self::Identity::Helpers::TokenCache::TOKENS.clear
                {}
              end
            end
          end
        end
      end
    end
  end
end
