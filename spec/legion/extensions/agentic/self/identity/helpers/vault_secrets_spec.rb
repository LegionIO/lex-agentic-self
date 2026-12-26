# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/helpers/vault_secrets'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Helpers::VaultSecrets do
  {
    store_client_secret: false, read_client_secret: nil, delete_client_secret: false, vault_available?: false
  }.each do |operation, fallback|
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
