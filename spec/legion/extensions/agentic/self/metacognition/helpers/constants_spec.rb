# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Metacognition::Helpers::Constants do
  it 'defaults to 50 snapshots' do
    expect(Legion::Extensions::Agentic::Self.default_settings[:metacognition][:max_snapshots]).to eq(50)
  end

  it 'uses a 30-second snapshot lifetime by default' do
    expect(Legion::Extensions::Agentic::Self.default_settings[:metacognition][:snapshot_ttl]).to eq(30)
  end

  it 'defines SUBSYSTEMS as frozen array' do
    expect(described_class::SUBSYSTEMS).to be_frozen
    expect(described_class::SUBSYSTEMS).to include(:tick, :cortex, :memory)
  end

  it 'defines CAPABILITY_CATEGORIES' do
    expect(described_class::CAPABILITY_CATEGORIES).to include(:perception, :cognition, :memory, :motivation, :safety)
  end

  it 'maps every extension to a capability category' do
    described_class::EXTENSION_CAPABILITIES.each_value do |cat|
      expect(described_class::CAPABILITY_CATEGORIES).to include(cat)
    end
  end

  it 'defines HEALTH_LABELS for full range' do
    labels = described_class::HEALTH_LABELS
    expect(labels).to eq(%i[critical degraded fair good excellent])
  end
end
