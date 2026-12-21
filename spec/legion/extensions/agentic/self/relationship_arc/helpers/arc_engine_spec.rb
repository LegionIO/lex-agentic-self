# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/self/relationship_arc/helpers/constants'
require 'legion/extensions/agentic/self/relationship_arc/helpers/milestone'
require 'legion/extensions/agentic/self/relationship_arc/helpers/arc_engine'

RSpec.describe Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::ArcEngine do
  subject(:engine) { described_class.new(agent_id: 'partner-1') }

  describe '#initialize' do
    it 'starts in formative chapter' do
      expect(engine.current_chapter).to eq(:formative)
    end

    it 'starts with empty milestones' do
      expect(engine.milestones).to be_empty
    end
  end

  describe '#add_milestone' do
    it 'adds a milestone' do
      engine.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8)
      expect(engine.milestones.size).to eq(1)
    end

    it 'returns the milestone' do
      ms = engine.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8)
      expect(ms).to be_a(Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Milestone)
    end

    it 'marks dirty' do
      engine.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8)
      expect(engine).to be_dirty
    end

    it 'caps at MAX_MILESTONES' do
      201.times { |i| engine.add_milestone(type: :first_interaction, description: "ms #{i}", significance: 0.1) }
      expect(engine.milestones.size).to eq(200)
    end
  end

  describe '#update_chapter!' do
    it 'transitions to developing after enough milestones' do
      4.times { engine.add_milestone(type: :first_interaction, description: 'x', significance: 0.5) }
      engine.update_chapter!(bond_stage: :forming)
      expect(engine.current_chapter).to eq(:developing)
    end

    it 'never regresses' do
      engine.instance_variable_set(:@current_chapter, :established)
      engine.update_chapter!(bond_stage: :initial)
      expect(engine.current_chapter).to eq(:established)
    end
  end

  describe '#relationship_health' do
    it 'computes weighted health score' do
      health = engine.relationship_health(
        attachment_strength:       0.8,
        reciprocity_balance:       0.6,
        communication_consistency: 0.7
      )
      expected = (0.8 * 0.4) + (0.6 * 0.3) + (0.7 * 0.3)
      expect(health).to be_within(0.01).of(expected)
    end

    it 'clamps to 0.0..1.0' do
      health = engine.relationship_health(
        attachment_strength:       1.5,
        reciprocity_balance:       1.5,
        communication_consistency: 1.5
      )
      expect(health).to eq(1.0)
    end
  end

  describe '#dirty? and #mark_clean!' do
    it 'starts clean' do
      expect(engine).not_to be_dirty
    end

    it 'keeps changes made after a tracker flush started' do
      revision = engine.dirty_revision
      engine.add_milestone(type: :first_interaction, description: 'later', significance: 0.5)
      expect(engine.mark_clean!(revision: revision)).to be(false)
      expect(engine).to be_dirty
      engine.mark_clean!(revision: engine.dirty_revision)
      expect(engine).not_to be_dirty
    end

    it 'cleans up' do
      engine.add_milestone(type: :first_interaction, description: 'x', significance: 0.5)
      engine.mark_clean!
      expect(engine).not_to be_dirty
    end
  end

  describe '#to_apollo_entries' do
    before { engine.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8) }

    it 'retains standalone tags without a GAIA host' do
      hide_const('Legion::Gaia')
      entries = engine.to_apollo_entries
      expect(entries).to be_an(Array)
      expect(entries.first[:tags]).to include('bond', 'relationship_arc', 'partner-1')
      expect(entries.first).to include(access_scope: 'private', source_channel: 'gaia')
    end

    it 'does not expose or query names with a pre-0.12 positional partner lookup' do
      registry = Module.new
      registry.define_singleton_method(:partner?) { |identity| identity == 'partner-1' }
      stub_const('Legion::Gaia::BondRegistry', registry)
      expect(Legion::Gaia::BondRegistry.method(:partner?).parameters).to eq([%i[req identity]])
      store = double('private store')
      expect(store).not_to receive(:query)
      expect(engine.to_apollo_entries).to be_empty
      expect(engine.from_apollo(store: store)).to be(false)
    end

    it 'does not export if the host is starting or the subject is blocked' do
      stub_const('Legion::Gaia', Module.new)
      expect(engine.to_apollo_entries).to be_empty
      stub_const('Legion::Gaia::BondRegistry', Module.new do
        def self.blocked?(identity:, **)
          identity == 'partner-1'
        end

        def self.partner?(identity:, **)
          identity == 'partner-1'
        end
      end)
      expect(engine.to_apollo_entries).to be_empty
    end

    context 'with a scoped GAIA host' do
      let(:persistence) { Module.new }
      let(:registry) { Module.new }
      let(:agent_tag) { "a:#{'a' * 62}" }
      let(:identity_tag) { "i:#{'b' * 62}" }
      let(:store) { double('private store') }
      let(:hosted) { described_class.new(agent_id: 'partner-1') }

      before do
        stub_const('Legion::Gaia::TrackerPersistence', persistence)
        stub_const('Legion::Gaia::BondRegistry', registry)
        allow(persistence).to receive(:agent_tag).and_return(agent_tag)
        allow(persistence).to receive(:identity_tag).with(identity: 'partner-1').and_return(identity_tag)
        allow(persistence).to receive(:record_order) { |entry:| entry[:id] }
        allow(registry).to receive(:blocked?).with(identity: 'partner-1').and_return(false)
        expect(store).not_to receive(:query)
      end

      it 'uses the same private agent and partner scope for writes and restoration' do
        hosted.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8)
        expect(persistence).to receive(:snapshot_entry).with(identity: 'partner-1', payload: a_kind_of(Hash),
                                                             tags: %w[bond relationship_arc]) do |identity:, payload:, tags:|
          { content: Legion::JSON.dump(payload.merge(identity: identity, identity_key: identity_tag, agent_tag: agent_tag)),
            tags: tags + [identity_tag, agent_tag], access_scope: 'private', source_channel: 'gaia', identity_principal_id: nil }
        end
        entry = hosted.to_apollo_entries.first
        expect(entry).to include(access_scope: 'private', source_channel: 'gaia', identity_principal_id: nil)
        expect(entry[:tags]).to include('bond', 'relationship_arc', identity_tag, agent_tag)
        expect(entry[:tags]).not_to include('partner-1')
        expect(persistence).to receive(:entries_for).with(store: store, tags: %w[bond relationship_arc] + [identity_tag])
                                                    .and_return([entry.merge(id: 2), { id: 1, content: 'stale' }])
        restored = described_class.new(agent_id: 'partner-1')
        expect(restored.from_apollo(store: store)).to be(true)
        expect(restored.milestones.map(&:id)).to eq(hosted.milestones.map(&:id))
      end

      it 'rejects writes and reads after a revocation or a change of active agent' do
        hosted.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8)
        expect(persistence).not_to receive(:snapshot_entry)
        expect(persistence).not_to receive(:entries_for)
        allow(registry).to receive(:blocked?).and_return(true)
        expect(hosted.to_apollo_entries).to be_empty
        expect(hosted.from_apollo(store: store)).to be(false)
        allow(registry).to receive(:blocked?).and_return(false)
        allow(persistence).to receive(:agent_tag).and_return("a:#{'c' * 62}")
        expect(hosted.to_apollo_entries).to be_empty
        expect(hosted.from_apollo(store: store)).to be(false)
      end

      it 'declines data for another owner or a revocation during the read' do
        state = { agent_id: 'partner-1', identity: 'other', milestones: [], current_chapter: :deepening }
        allow(persistence).to receive(:entries_for).and_return([{ content: Legion::JSON.dump(state) }])
        expect(hosted.from_apollo(store: store)).to be(false)
        allow(persistence).to receive(:entries_for) do
          allow(registry).to receive(:blocked?).and_return(true)
          [{ content: Legion::JSON.dump(state.merge(identity: 'partner-1')) }]
        end
        expect(hosted.from_apollo(store: store)).to be(false)
        expect(hosted.current_chapter).to eq(:formative)
      end
    end
  end

  describe '#from_apollo' do
    let(:mock_store) { double('apollo_local') }

    it 'declines malformed milestones and chapters before mutating state' do
      engine.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8)
      before = engine.to_h
      state = Legion::JSON.load(engine.to_apollo_entries.first[:content])
      [state.merge(current_chapter: 'alien'), state.merge(milestones: [nil]),
       state.merge(milestones: [state[:milestones].first.merge(created_at: 'invalid')])].each do |invalid|
        allow(mock_store).to receive(:query).and_return(success: true, results: [{ content: Legion::JSON.dump(invalid) }])
        expect(engine).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :restore_relationship_arc,
                                                                               source_class: Legion::Extensions::Agentic::Self::InvalidSnapshot.name)
        expect(engine.from_apollo(store: mock_store)).to be(false)
        expect(engine.to_h).to eq(before)
      end
    end

    it 'restores state from Apollo' do
      engine.add_milestone(type: :first_interaction, description: 'Hello', significance: 0.8)
      engine.instance_variable_set(:@current_chapter, :developing)
      content = engine.to_apollo_entries.first[:content]

      new_engine = described_class.new(agent_id: 'partner-1')
      allow(mock_store).to receive(:query)
        .and_return({ success: true, results: [{ content: content, tags: %w[bond relationship_arc partner-1] }] })

      expect(new_engine.from_apollo(store: mock_store)).to be true
      expect(new_engine.current_chapter).to eq(:developing)
      expect(new_engine.milestones.size).to eq(1)
    end
  end

  describe '#to_h' do
    it 'includes all fields' do
      h = engine.to_h
      expect(h).to include(:agent_id, :current_chapter, :milestones, :relationship_health)
    end

    it 'relationship_health is nil before relationship_health() is called' do
      expect(engine.to_h[:relationship_health]).to be_nil
    end

    it 'relationship_health reflects the last computed value' do
      engine.relationship_health(
        attachment_strength:       0.8,
        reciprocity_balance:       0.6,
        communication_consistency: 0.7
      )
      h = engine.to_h
      expected = (0.8 * 0.4) + (0.6 * 0.3) + (0.7 * 0.3)
      expect(h[:relationship_health]).to be_within(0.01).of(expected)
    end

    it 'includes milestone_count' do
      engine.add_milestone(type: :first_interaction, description: 'x', significance: 0.5)
      expect(engine.to_h[:milestone_count]).to eq(1)
    end
  end

  describe '#arc_state_hash (via to_apollo_entries)' do
    it 'includes milestones_today for milestones added today' do
      engine.add_milestone(type: :first_interaction, description: 'today', significance: 0.9)
      entries = engine.to_apollo_entries
      parsed = Legion::JSON.load(entries.first[:content])
      expect(parsed).to have_key(:milestones_today)
      expect(parsed[:milestones_today].size).to eq(1)
    end

    it 'milestones_today is empty when milestones have old timestamps' do
      ms = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Milestone.new(
        type: :first_interaction, description: 'old', significance: 0.5,
        created_at: Time.now.utc - (2 * 86_400)
      )
      engine.instance_variable_get(:@milestones) << ms
      entries = engine.to_apollo_entries
      parsed = Legion::JSON.load(entries.first[:content])
      expect(parsed[:milestones_today]).to eq([])
    end
  end
end
