# frozen_string_literal: true

require 'legion/extensions/agentic/self/self_talk/actors/volume_decay'

RSpec.describe Legion::Extensions::Agentic::Self::SelfTalk::Actor::VolumeDecay do
  subject(:actor) { described_class.new }

  describe '#runner_class' do
    it { expect(actor.runner_class).to eq Legion::Extensions::Agentic::Self::SelfTalk::Runners::SelfTalk }
  end

  describe '#runner_function' do
    it { expect(actor.runner_function).to eq 'decay_voices' }
  end

  describe '#time' do
    it { expect(actor.time).to eq 300 }
  end

  describe '#run_now?' do
    it { expect(actor.run_now?).to be false }
  end

  describe '#use_runner?' do
    it { expect(actor.use_runner?).to be false }
  end

  describe '#check_subtask?' do
    it { expect(actor.check_subtask?).to be false }
  end

  describe '#generate_task?' do
    it { expect(actor.generate_task?).to be false }
  end
end
