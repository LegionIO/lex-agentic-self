# frozen_string_literal: true

require 'spec_helper'
require 'legion/extensions/agentic/self/relationship_arc/helpers/constants'

RSpec.describe Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants do
  describe 'CHAPTERS' do
    it 'defines 4 chapters in order' do
      expect(described_class::CHAPTERS).to eq(%i[formative developing established deepening])
    end
  end

  describe 'MILESTONE_TYPES' do
    it 'includes expected types' do
      expect(described_class::MILESTONE_TYPES).to include(:first_interaction, :stage_transition,
                                                          :prediction_accuracy, :absence_return)
    end
  end

  describe 'chapter stages' do
    it 'preserves the required bond stages independently of milestone counts' do
      expect(described_class::BOND_STAGE_ORDER).to eq(%i[initial forming established deep])
      expect(Legion::Extensions::Agentic::Self.default_settings[:relationship_arc][:chapter_stages]).to eq(
        developing: :forming, established: :established, deepening: :deep
      )
    end
  end

  describe 'MAX_MILESTONES' do
    it 'caps at 200' do
      expect(described_class::MAX_MILESTONES).to eq(200)
    end
  end
end
