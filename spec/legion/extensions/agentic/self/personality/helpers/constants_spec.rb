# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Personality::Helpers::Constants do
  let(:defaults) { Legion::Extensions::Agentic::Self.default_settings.fetch(:personality) }

  it 'defines 5 traits (OCEAN)' do
    expect(described_class::TRAITS.size).to eq(5)
  end

  it 'includes all Big Five traits' do
    expect(described_class::TRAITS).to contain_exactly(
      :openness, :conscientiousness, :extraversion, :agreeableness, :neuroticism
    )
  end

  it 'has default trait value of 0.5' do
    expect(described_class::DEFAULT_TRAIT_VALUE).to eq(0.5)
  end

  it 'has a very low trait alpha for stability' do
    expect(defaults[:trait_alpha]).to eq(0.02)
  end

  it 'defines descriptors for every trait' do
    described_class::TRAITS.each do |trait|
      expect(described_class::TRAIT_DESCRIPTORS).to have_key(trait)
      expect(described_class::TRAIT_DESCRIPTORS[trait]).to include(:high, :mid, :low)
    end
  end

  it 'maps signals to traits' do
    expect(described_class::SIGNAL_MAP).not_to be_empty
    expect(defaults[:signal_weights].keys).to match_array(described_class::SIGNAL_MAP.keys)
    described_class::SIGNAL_MAP.each do |name, mapping|
      expect(mapping).to be_frozen
      expect(mapping.size).to eq(2)
      trait, direction = mapping
      expect(described_class::TRAITS).to include(trait)
      expect(%i[positive negative]).to include(direction)
      expect(defaults[:signal_weights].fetch(name)).to be_between(0.0, 1.0)
    end
  end

  it 'keeps the high descriptor threshold above the low threshold' do
    expect(defaults[:high_threshold]).to be > defaults[:low_threshold]
  end
end
