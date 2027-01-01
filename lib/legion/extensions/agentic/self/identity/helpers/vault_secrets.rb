# frozen_string_literal: true

require 'timeout'
require 'faraday'

require 'legion/logging'
require 'legion/crypt'
require 'legion/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            # Vault secret path conventions for Digital Worker Entra ID credentials.
            #
            # Secrets are stored in Vault KV v2 under a well-known path:
            #   secret/data/legion/workers/{worker_id}/entra
            #
            # This is a logical address on the existing secret mount, not a path
            # relative to Crypt's configured KV mount. The selected native session
            # owns the cluster and namespace for all operations.
            # Legion uses legion-crypt for Vault access. If Vault is not connected,
            # methods return nil/false gracefully.
            # Report only the rescue location because provider messages, causes
            # and backtraces can carry private request data.
            module VaultSecrets
              extend Legion::Logging::Helper

              VAULT_PATH_PREFIX = 'secret/data/legion/workers'

              def self.secret_path(worker_id)
                "#{Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets::VAULT_PATH_PREFIX}/#{worker_id}/entra"
              end

              # Store Entra app client_secret in Vault.
              # Returns true on success, false if Vault is unavailable.
              def self.store_client_secret(worker_id:, client_secret:, entra_app_id: nil, **)
                return false unless vault_available?

                data = { client_secret: client_secret }
                data[:entra_app_id] = entra_app_id if entra_app_id

                cluster = Legion::Crypt.selected_connected_cluster_name
                client = Legion::Crypt.vault_client(cluster)
                client.logical_write(path: secret_path(worker_id), data: { data: data })
                log.info "[identity:vault] stored Entra credentials for worker=#{worker_id}"
                true
              rescue IOError, SystemCallError, Timeout::Error, Faraday::Error, Legion::Crypt::Vault::HTTPError, Legion::JSON::ParseError => e
                error = RuntimeError.new("Identity secret storage failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :store_client_secret, source_class: e.class.name)
                false
              end

              # Read Entra app client_secret from Vault.
              # Returns the secret hash on success, nil if unavailable or not found.
              def self.read_client_secret(worker_id:, **)
                return nil unless vault_available?

                path = secret_path(worker_id)
                entry = Legion::Crypt.read(path, cluster_name: Legion::Crypt.selected_connected_cluster_name)
                log.debug { "action=read_client_secret found=#{!entry.nil?}" }
                entry
              rescue IOError, SystemCallError, Timeout::Error, Faraday::Error, Legion::Crypt::Vault::HTTPError, Legion::JSON::ParseError => e
                error = RuntimeError.new("Identity secret read failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :read_client_secret, source_class: e.class.name)
                nil
              end

              # Delete Entra app credentials from Vault (used during worker termination).
              # Returns true on success, false if Vault is unavailable.
              def self.delete_client_secret(worker_id:, **)
                return false unless vault_available?

                path = secret_path(worker_id)
                result = Legion::Crypt.delete(path, cluster_name: Legion::Crypt.selected_connected_cluster_name)
                return false unless result[:success] == true

                log.info "[identity:vault] deleted Entra credentials for worker=#{worker_id}"
                true
              rescue IOError, SystemCallError, Timeout::Error, Faraday::Error, Legion::Crypt::Vault::HTTPError, Legion::JSON::ParseError => e
                error = RuntimeError.new("Identity secret deletion failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :delete_client_secret, source_class: e.class.name)
                false
              end

              def self.vault_available?(**)
                Legion::Settings[:crypt][:vault][:connected] == true
              rescue IOError, SystemCallError, Timeout::Error, Faraday::Error, Legion::Crypt::Vault::HTTPError, Legion::JSON::ParseError => e
                error = RuntimeError.new("Identity provider availability check failed (#{e.class.name})")
                error.set_backtrace(["#{File.basename(__FILE__)}:#{__LINE__}:in '#{__method__}'"])
                handle_exception(error, level: :error, operation: :vault_available?, source_class: e.class.name)
                false
              end
            end
          end
        end
      end
    end
  end
end
