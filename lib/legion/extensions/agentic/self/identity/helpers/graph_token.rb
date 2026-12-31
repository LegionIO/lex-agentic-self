# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Identity
          module Helpers
            module GraphToken
              extend Legion::Logging::Helper

              TOKEN_ENDPOINT = 'https://login.microsoftonline.com/%<tenant_id>s/oauth2/v2.0/token'
              GRAPH_SCOPE = 'https://graph.microsoft.com/.default'

              class GraphTokenError < StandardError; end

              extend self

              def fetch(tenant_id:, client_id:, client_secret:, **)
                require 'faraday'
                url = format(Legion::Extensions::Agentic::Self::Identity::Helpers::GraphToken::TOKEN_ENDPOINT, tenant_id: tenant_id)
                conn = Faraday.new(url: url) do |c|
                  c.request :url_encoded
                  c.response :json, content_type: /\bjson$/
                end
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond)
                resp = conn.post('', grant_type: 'client_credentials', client_id: client_id,
                                     client_secret: client_secret, scope: Legion::Extensions::Agentic::Self::Identity::Helpers::GraphToken::GRAPH_SCOPE)
                log.debug { "action=graph_token success=#{resp.success?} elapsed_ms=#{::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond) - started}" }
                unless resp.success?
                  raise Legion::Extensions::Agentic::Self::Identity::Helpers::GraphToken::GraphTokenError,
                        "Graph token request failed (HTTP #{resp.status})"
                end

                resp.body['access_token']
              end
            end
          end
        end
      end
    end
  end
end
