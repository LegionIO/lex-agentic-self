# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/helpers/vault_secrets'
require 'legion/crypt/vault/client'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets do
  it 'retains the historical logical address through native transport independently of the configured KV mount' do
    stubs = Faraday::Adapter::Test::Stubs.new
    connection = Faraday.new { |builder| builder.adapter :test, stubs }
    client = Class.new { include Legion::Crypt::Vault::Client }.new
    client.vault_client_configure(address: 'https://vault.example.com', namespace: 'fixture-team')
    allow(client).to receive(:build_connection).and_return(connection)
    secret = { client_secret: 'fixture', entra_app_id: 'example-app' }
    path = '/v1/secret/data/legion/workers/example/entra'

    [nil, :fixture].each do |cluster|
      allow(Legion::Crypt::Vault).to receive(:active_session).with(cluster_name: cluster).and_return(client)
      stubs.get(path) { [200, {}, Legion::JSON.dump({ data: { data: secret, metadata: { version: 1 } } })] }
      stubs.put(path) do |request|
        expect(Legion::JSON.load(request.body)).to eq(data: secret)
        expect(request.request_headers['X-Vault-Namespace']).to eq('fixture-team')
        [200, {}, Legion::JSON.dump({ data: { version: 2 } })]
      end
      stubs.get(path) { [200, {}, Legion::JSON.dump({ data: { data: secret, metadata: { version: 2 } } })] }
      stubs.delete(path) { [204, {}, nil] }
      stubs.get(path) { [404, {}, nil] }
      stubs.delete(path) { [403, {}, Legion::JSON.dump({ errors: ['fixture refusal'] })] }
      clusters = cluster ? { fixture: { token: 'synthetic', connected: true } } : {}

      Legion::Settings.with_overlay(crypt: { vault: { connected: true, kv_path: 'other-mount', clusters: clusters, default: cluster } }) do
        expect(described_class.secret_path('example')).to eq('secret/data/legion/workers/example/entra')
        expect(described_class.read_client_secret(worker_id: 'example')).to eq(secret)
        expect(described_class.store_client_secret(worker_id: 'example', **secret, task_id: 1)).to be(true)
        expect(described_class.read_client_secret(worker_id: 'example', task_id: 1)).to eq(secret)
        expect(described_class.delete_client_secret(worker_id: 'example', task_id: 1)).to be(true)
        expect(described_class.read_client_secret(worker_id: 'example')).to be_nil
        expect(described_class.delete_client_secret(worker_id: 'example')).to be(false)
      end
    end
    stubs.verify_stubbed_calls
  end

  {
    store_client_secret: false, read_client_secret: nil, delete_client_secret: false, vault_available?: false
  }.each do |operation, fallback|
    it "propagates programming failures from #{operation}" do
      if operation == :vault_available?
        Legion::Settings.with_overlay(crypt: { vault: Object.new }) do
          expect { described_class.vault_available? }.to raise_error(NoMethodError)
        end
      else
        allow(described_class).to receive(:vault_available?).and_raise(NoMethodError, 'missing operation')
        args = { worker_id: 'example' }
        args[:client_secret] = 'example' if operation == :store_client_secret
        expect { described_class.public_send(operation, **args) }.to raise_error(NoMethodError, 'missing operation')
      end
    end

    it "preserves the #{operation} fallback and excludes private exception details" do
      failure = IOError.new('sensitive fixture')
      failure.set_backtrace(['sensitive fixture'])
      if operation == :vault_available?
        faulty_vault = Object.new
        faulty_vault.define_singleton_method(:[]) { |_key| raise failure }
        settings_overlay = { crypt: { vault: faulty_vault } }
      else
        allow(described_class).to receive(:vault_available?).and_raise(failure)
      end

      expect(described_class).to receive(:handle_exception).with(an_instance_of(RuntimeError), level: :error, operation: operation,
                                                                                            source_class: 'IOError') do |error|
        expect(error.cause).to be_nil
        expect(error.message).not_to include('sensitive fixture')
        expect(error.message).to include('IOError')
        expect(error.backtrace).to contain_exactly(include('vault_secrets.rb', operation.to_s))
      end
      args = operation == :vault_available? ? {} : { worker_id: 'example' }
      args[:client_secret] = Object.new if operation == :store_client_secret
      if settings_overlay
        Legion::Settings.with_overlay(settings_overlay) do
          expect(described_class.public_send(operation, **args)).to be(fallback)
        end
      else
        expect(described_class.public_send(operation, **args)).to be(fallback)
      end
    end
  end
end
