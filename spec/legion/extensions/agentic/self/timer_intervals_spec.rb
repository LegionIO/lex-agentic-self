# frozen_string_literal: true

require 'legion/extensions/agentic/self/default_mode_network/actors/idle'
require 'legion/extensions/agentic/self/narrative_identity/actors/narrative_decay'
require 'legion/extensions/agentic/self/self_talk/actors/volume_decay'

RSpec.describe Legion::Extensions::Agentic::Self do
  [
    [Legion::Extensions::Agentic::Self::DefaultModeNetwork::Actor::Idle, :default_mode_network, :idle_interval, 30],
    [Legion::Extensions::Agentic::Self::NarrativeIdentity::Actor::NarrativeDecay, :narrative_identity, :decay_interval, 600],
    [Legion::Extensions::Agentic::Self::SelfTalk::Actor::VolumeDecay, :self_talk, :volume_decay_interval, 300]
  ].each do |timer, section, key, default|
    describe "#{section}.#{key}" do
      subject(:actor) { timer.allocate }

      it 'uses the configured interval without changing the default or dispatch policy' do
        expect(actor.time).to eq(default)
        policy = { section => { key => 17 } }
        Legion::Settings.with_overlay(extensions: { agentic: { self: policy } }) do
          expect(actor.time).to eq(17)
          expect(actor.use_runner?).to be(false)
          expect(actor.run_now?).to be(false)
          expect(actor.runner_class.public_method_defined?(actor.runner_function)).to be(true)
        end
        expect(actor.time).to eq(default)
      end

      it 'rejects invalid intervals before starting the timer' do
        [nil, false, '17', 0, -1, 0.25, Float::INFINITY, Float::NAN].each do |value|
          policy = { section => { key => value } }
          Legion::Settings.with_overlay(extensions: { agentic: { self: policy } }) do
            expect { actor.time }.to raise_error(ArgumentError, /#{key}/)
          end
        end
      end

      it 'rejects a malformed settings section' do
        Legion::Settings.with_overlay(extensions: { agentic: { self: { section => false } } }) do
          expect { actor.time }.to raise_error(ArgumentError, /#{key}/)
        end
      end
    end
  end
end
