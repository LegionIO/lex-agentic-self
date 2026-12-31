# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/helpers/vault_secrets'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets do
  it 'writes the existing absolute secret path through the native owner with additive context' do
    Legion::Settings.with_overlay(crypt: { vault: { connected: true } }) do
      expect(Legion::Crypt).to receive(:write).with('secret/data/legion/workers/example/entra', client_secret: 'fixture', entra_app_id: 'example-app')
      expect(described_class.store_client_secret(worker_id: 'example', client_secret: 'fixture', entra_app_id: 'example-app', task_id: 1)).to be(true)
    end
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
