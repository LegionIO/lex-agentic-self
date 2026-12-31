# frozen_string_literal: true

require 'legion/logging'
require 'legion/data/helper'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            module WorkerDirectory
              include Legion::Logging::Helper
              include Legion::Data::Helper

              def find_worker(worker_id)
                return unless data_connected?

                Legion::Data::Model::DigitalWorker.first(worker_id: worker_id)&.to_hash
              end

              def system_placeholder?(entra_app_id, worker_id)
                return true if entra_app_id.nil? || entra_app_id == 'system'
                return true if entra_app_id == worker_id
                return true if entra_app_id.start_with?('lex-')

                false
              end

              def resolve_graph_credentials
                tenant_id = Legion::Settings.dig(:identity, :entra, :tenant_id)
                return nil unless tenant_id

                secret = Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets.read_client_secret(worker_id: 'legion/identity')
                return nil unless secret && secret[:client_id] && secret[:client_secret]

                { tenant_id: tenant_id, client_id: secret[:client_id], client_secret: secret[:client_secret] }
              rescue IOError, SystemCallError, Timeout::Error, Faraday::Error => e
                handle_exception(e, level: :warn, operation: :resolve_graph_credentials)
                nil
              end

              def check_worker_orphan_status(conn, worker)
                # A denied, throttled or failed lookup cannot establish deletion.
                if worker.entra_object_id
                  return unless worker.entra_object_id.is_a?(String) && !worker.entra_object_id.strip.empty?

                  app_resp = conn.get("applications/#{worker.entra_object_id}")
                  return :entra_app_deleted if app_resp&.status == 404

                  unless app_resp&.success?
                    log.warn { "action=orphan_lookup stage=application status=#{app_resp&.status} result=inconclusive" }
                    return
                  end
                end

                return unless worker.owner_msid.is_a?(String) && !worker.owner_msid.strip.empty?

                user_resp = conn.get("users/#{worker.owner_msid}")
                return :owner_deleted if user_resp&.status == 404

                unless user_resp&.success? && user_resp.body.is_a?(Hash)
                  log.warn { "action=orphan_lookup stage=owner status=#{user_resp&.status} result=inconclusive" }
                  return
                end
                :owner_disabled if user_resp.body['accountEnabled'] == false
              end

              def auto_pause_orphan(worker, reason:, **)
                worker.update(lifecycle_state: 'paused', updated_at: Time.now.utc)

                if defined?(Legion::Events)
                  Legion::Events.emit('worker.orphan_detected', {
                                        worker_id:   worker.worker_id,
                                        owner_msid:  worker.owner_msid,
                                        reason:      reason,
                                        action:      :auto_paused,
                                        remediation: 'disable or reassign Entra app via Azure Portal',
                                        at:          Time.now.utc
                                      })
                end

                log.warn "[identity:entra] orphan detected: worker=#{worker.worker_id} reason=#{reason} — auto-paused"
              end
            end

            module GraphClient
              GRAPH_BASE = 'https://graph.microsoft.com/v1.0'

              extend self

              def connection(token:, base: Legion::Extensions::Agentic::Self::Identity::Helpers::GraphClient::GRAPH_BASE, **)
                require 'faraday'
                Faraday.new(url: base) do |conn|
                  conn.request :json
                  conn.response :json, content_type: /\bjson$/
                  conn.headers['Authorization'] = "Bearer #{token}"
                  conn.headers['Content-Type'] = 'application/json'
                end
              end
            end
          end
        end
      end
    end
  end
end
