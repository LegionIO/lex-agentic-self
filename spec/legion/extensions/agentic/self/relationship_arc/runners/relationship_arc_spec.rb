# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/self/relationship_arc/helpers/constants'
require 'legion/extensions/agentic/self/relationship_arc/helpers/milestone'
require 'legion/extensions/agentic/self/relationship_arc/helpers/arc_engine'
require 'legion/extensions/agentic/self/relationship_arc/runners/relationship_arc'

RSpec.describe Legion::Extensions::Agentic::Self::RelationshipArc::Runners::RelationshipArc do
  let(:described_module) { described_class }
  let(:host) { Object.new.extend(described_module) }

  before { host.instance_variable_set(:@arc_engines, nil) }

  describe '#record_milestone' do
    it 'records a milestone for an agent' do
      result = host.record_milestone(agent_id: 'p1', type: :first_interaction,
                                     description: 'Hello', significance: 0.8)
      expect(result[:success]).to be true
      expect(result[:milestone][:type]).to eq(:first_interaction)
    end

    it 'returns error for unknown type' do
      result = host.record_milestone(agent_id: 'p1', type: :bogus,
                                     description: 'x', significance: 0.5)
      expect(result[:success]).to be false
    end

    it 'propagates a broken narrative client through the public milestone operation' do
      allow(host).to receive(:resolve_narrative_identity).and_return(Object.new)
      expect { host.record_milestone(agent_id: 'example', type: :first_interaction, description: 'example', significance: 0.8) }
        .to raise_error(NoMethodError)
    end

    it 'calls NarrativeIdentity record_episode when available' do
      narrator = double('narrator')
      allow(host).to receive(:resolve_narrative_identity).and_return(narrator)
      allow(narrator).to receive(:record_episode).and_return({ success: true })

      host.record_milestone(agent_id: 'p1', type: :first_interaction,
                            description: 'Hello', significance: 0.8)
      expect(narrator).to have_received(:record_episode)
        .with(hash_including(episode_type: :relationship, significance: 0.8))
    end

    %i[stamp_narrative_episode resolve_narrative_identity].each do |operation|
      it "reports a private #{operation} failure while retaining the milestone" do
        failure = IOError.new('sensitive fixture')
        failure.set_backtrace(['sensitive fixture'])
        if operation == :resolve_narrative_identity
          allow(Legion::Extensions::Agentic::Self::NarrativeIdentity::Client).to receive(:new).and_raise(failure)
        else
          narrator = instance_double(Legion::Extensions::Agentic::Self::NarrativeIdentity::Client)
          allow(host).to receive(:resolve_narrative_identity).and_return(narrator)
          allow(narrator).to receive(:record_episode).and_raise(failure)
        end

        expect(host).to receive(:handle_exception).with(an_instance_of(RuntimeError), level: :error, operation: operation, source_class: 'IOError') do |error|
          expect(error.cause).to be_nil
          expect(error.message).not_to include('sensitive fixture')
          expect(error.message).to include('IOError')
          expect(error.backtrace).to contain_exactly(include('relationship_arc.rb', operation.to_s))
        end
        result = host.record_milestone(agent_id: 'example', type: :first_interaction, description: 'example', significance: 0.8)
        expect(result).to include(success: true)
        expect(host.arc_stats(agent_id: 'example')[:milestone_count]).to eq(1)
      end
    end
  end

  describe '#update_arc' do
    it 'updates chapter based on attachment state' do
      3.times do
        host.record_milestone(agent_id: 'p1', type: :first_interaction,
                              description: 'x', significance: 0.5)
      end
      result = host.update_arc(agent_id: 'p1', attachment_state: { bond_stage: :forming })
      expect(result[:success]).to be true
    end

    it 'returns arc summary' do
      result = host.update_arc(agent_id: 'p1', attachment_state: {})
      expect(result).to have_key(:current_chapter)
      expect(result).to have_key(:milestone_count)
    end
  end

  describe '#arc_stats' do
    it 'returns stats' do
      result = host.arc_stats(agent_id: 'p1')
      expect(result).to have_key(:current_chapter)
    end
  end
end
