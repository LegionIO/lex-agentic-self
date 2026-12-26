# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/actors/orphan_check'
require 'legion/extensions/agentic/self/identity/actors/credential_refresh'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Actor::OrphanCheck do
  subject(:actor) { described_class.new }

  let(:disabled_values) { [nil, false, 'true', 1] }

  it 'records a disabled maintenance decision without dispatching or connecting to Data' do
    events = []
    allow(actor.log).to receive(:debug) { |&block| events << block.call }
    expect(actor).not_to receive(:data_connected?)
    expect(actor.manual(task_id: 1)).to eq(skipped: true, reason: :maintenance_disabled)
    expect(events).to include(a_string_including('action=maintenance_admission', 'enabled=false'),
                              a_string_including('action=maintenance status=skipped', 'reason=maintenance_disabled'))
  end

  describe 'the default interval' do
    it 'is 14400 seconds (4 hours)' do
      expect(Legion::Extensions::Agentic::Self.default_settings[:identity][:entra][:orphan_check_interval]).to eq(14_400)
    end
  end

  describe '#runner_class' do
    it 'returns the Entra module' do
      expect(actor.runner_class).to eq(Legion::Extensions::Agentic::Self::Identity::Runners::Entra)
    end
  end

  describe '#runner_function' do
    it 'returns check_orphans' do
      expect(actor.runner_function).to eq('check_orphans')
    end
  end

  describe '#time' do
    it 'reads both intervals from the owning extension without sharing an actor namespace' do
      refresh = Legion::Extensions::Agentic::Self::Identity::Actor::CredentialRefresh.new
      expect(refresh.time).to eq(21_600)
      intervals = { orphan_check_interval: 120, credential_refresh_interval: 60 }
      Legion::Settings.with_overlay(extensions: { agentic: { self: { identity: { entra: intervals } } } }) do
        expect(actor.time).to eq(120)
        expect(refresh.time).to eq(60)
      end
    end

    it 'rejects a nonpositive interval' do
      Legion::Settings.with_overlay(extensions: { agentic: { self: { identity: { entra: { orphan_check_interval: 0 } } } } }) do
        expect { actor.time }.to raise_error(ArgumentError)
      end
    end

    it 'returns 14400' do
      expect(actor.time).to eq(14_400)
    end
  end

  describe '#use_runner?' do
    it 'returns false' do
      expect(actor.use_runner?).to be false
    end
  end

  describe '#check_subtask?' do
    it 'returns false' do
      expect(actor.check_subtask?).to be false
    end
  end

  describe '#generate_task?' do
    it 'returns false' do
      expect(actor.generate_task?).to be false
    end
  end

  {
    Legion::Extensions::Agentic::Self::Identity::Actor::OrphanCheck       => :orphan_check_enabled,
    Legion::Extensions::Agentic::Self::Identity::Actor::CredentialRefresh => :rotation_enabled
  }.each do |actor_type, setting|
    describe "#{actor_type}#enabled?" do
      let(:timer) { actor_type.new }
      let(:permission) { { agentic: { self: { identity: { entra: { setting => true } } } } } }

      it 'defaults off without probing Data, even with a legacy switch' do
        expect(Legion::Extensions::Agentic::Self.default_settings.dig(:identity, :entra, setting)).to be(false)
        expect(timer).not_to receive(:data_connected?)
        Legion::Settings.with_overlay(data: { connected: true }, identity: { entra: { setting => true } }) do
          expect(timer.enabled?).to be(false)
        end
      end

      it 'requires the exact operation switch and a live Data connection' do
        other = setting == :orphan_check_enabled ? :rotation_enabled : :orphan_check_enabled
        disabled_values.each do |value|
          policy = { agentic: { self: { identity: { entra: { setting => value, other => true } } } } }
          Legion::Settings.with_overlay(data: { connected: true }, extensions: policy) { expect(timer.enabled?).to be(false) }
        end
        Legion::Settings.with_overlay(extensions: permission) do
          Legion::Settings.with_overlay(data: { connected: nil }) { expect(timer.enabled?).to be(false) }
          Legion::Settings.with_overlay(data: { connected: false }) { expect(timer.enabled?).to be(false) }
          Legion::Settings.with_overlay(data: { connected: true }) { expect(timer.enabled?).to be(true) }
        end
      end
      it 'cancels a constructor timer when the maintenance switch is disabled' do
        disabled_permission = { agentic: { self: { identity: { entra: { setting => false } } } } }
        cancelled = false
        base = Class.new do
          include Legion::Extensions::Helpers::Lex
        end
        instrumented = Class.new(base) do
          define_method(:cancel) { cancelled = true }
          define_method(:maintenance_switch) { setting }
        end
        instrumented.include(Legion::Extensions::Agentic::Self::Identity::Helpers::Maintenance)
        Legion::Settings.with_overlay(data: { connected: true }, extensions: disabled_permission) { instrumented.new }
        expect(cancelled).to be(true)
      end

      it 'accepts additive keyword context on permitted dispatch' do
        base = Class.new do
          include Legion::Extensions::Helpers::Lex

          def manual
            { dispatched: true }
          end
        end
        test_actor = Class.new(base)
        test_actor.define_method(:maintenance_switch) { setting }
        test_actor.include(Legion::Extensions::Agentic::Self::Identity::Helpers::Maintenance)
        Legion::Settings.with_overlay(data: { connected: true }, extensions: permission) do
          expect(test_actor.new.manual(task_id: 1)).to eq(dispatched: true)
        end
      end

      it 'rechecks permission on a previously admitted callback before dispatch' do
        Legion::Settings.with_overlay(data: { connected: true }) do
          Legion::Settings.with_overlay(extensions: permission) { expect(timer.enabled?).to be(true) }
          expect(timer).not_to receive(:runner_class)
          expect(timer.manual).to eq(skipped: true, reason: :maintenance_disabled)
        end
      end

      it 'reports operational failures and skips work' do
        allow(timer).to receive(:data_connected?).and_raise(IOError)
        expect(timer).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :identity_actor_enabled)
        Legion::Settings.with_overlay(extensions: permission) { expect(timer.enabled?).to be(false) }
      end

      it 'propagates wiring errors' do
        allow(timer).to receive(:data_connected?).and_raise(NoMethodError)
        Legion::Settings.with_overlay(extensions: permission) { expect { timer.enabled? }.to raise_error(NoMethodError) }
      end

      it 'selects a callable local maintenance operation that skips work while disconnected' do
        expect(timer.use_runner?).to be(false)
        expect(timer.runner_class).to be(Legion::Extensions::Agentic::Self::Identity::Runners::Entra)
        Legion::Settings.with_overlay(data: { connected: false }) do
          outcome = timer.runner_class.public_send(timer.runner_function)
          expect(outcome).to match(a_hash_including(source: :unavailable).or(a_hash_including(error: 'data_unavailable')))
        end
      end
    end
  end
end
