# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions do
  describe '.new_identity_model' do
    it 'creates a model with 6 dimensions' do
      model = described_class.new_identity_model
      expect(model.size).to eq(6)
      described_class::IDENTITY_DIMENSIONS.each do |dim|
        expect(model[dim][:mean]).to eq(0.5)
      end
    end
  end

  describe '.compute_entropy' do
    it 'returns 0.5 for empty observations' do
      model = described_class.new_identity_model
      expect(described_class.compute_entropy(observations: {}, model: model)).to eq(0.5)
    end

    it 'returns low entropy for observations matching baseline' do
      model = described_class.new_identity_model
      model[:communication_cadence][:observations] = 50
      obs = { communication_cadence: 0.5 }
      entropy = described_class.compute_entropy(observations: obs, model: model)
      expect(entropy).to be < 0.3
    end

    it 'returns high entropy for observations diverging from baseline' do
      model = described_class.new_identity_model
      model[:communication_cadence][:observations] = 50
      model[:communication_cadence][:variance] = 0.1
      obs = { communication_cadence: 1.0 }
      entropy = described_class.compute_entropy(observations: obs, model: model)
      expect(entropy).to be > 0.3
    end

    context 'with an established baseline whose standard deviation is 0.3' do
      let(:model) do
        described_class.new_identity_model.tap do |baseline|
          baseline[:communication_cadence].merge!(mean: 0.1, variance: 0.09, observations: 50)
        end
      end

      it 'assigns one-third entropy to a one-sigma deviation' do
        entropy = described_class.compute_entropy(observations: { communication_cadence: 0.4 }, model: model)
        expect(entropy).to be_within(0.000001).of(1.0 / 3)
      end

      it 'assigns maximum entropy to a three-sigma deviation' do
        entropy = described_class.compute_entropy(observations: { communication_cadence: 1.0 }, model: model)
        expect(entropy).to be_within(0.000001).of(1.0)
      end

      it 'averages standardized deviations across observed dimensions' do
        model[:vocabulary_patterns].merge!(mean: 0.1, variance: 0.01, observations: 50)
        entropy = described_class.compute_entropy(observations: { communication_cadence: 0.4, vocabulary_patterns: 0.4 }, model: model)
        expect(entropy).to be_within(0.000001).of(2.0 / 3)
      end
    end

    context 'with a constant established baseline' do
      let(:model) do
        described_class.new_identity_model.tap do |baseline|
          baseline[:communication_cadence].merge!(mean: 0.5, variance: 0.0, observations: 50)
        end
      end

      it 'returns zero entropy for an exact match' do
        expect(described_class.compute_entropy(observations: { communication_cadence: 0.5 }, model: model)).to eq(0.0)
      end

      it 'keeps small deviations finite using the existing minimum scale' do
        entropy = described_class.compute_entropy(observations: { communication_cadence: 0.55 }, model: model)
        expect(entropy).to be_within(0.000001).of(1.0 / 6)
      end

      it 'still detects large deviations' do
        expect(described_class.compute_entropy(observations: { communication_cadence: 1.0 }, model: model)).to eq(1.0)
      end
    end
  end

  describe '.classify_entropy' do
    it 'classifies high entropy' do
      expect(described_class.classify_entropy(entropy: 0.8)).to eq(:high_entropy)
    end

    it 'classifies low entropy' do
      expect(described_class.classify_entropy(entropy: 0.1)).to eq(:low_entropy)
    end

    it 'classifies normal entropy' do
      expect(described_class.classify_entropy(entropy: 0.5)).to eq(:normal)
    end
  end
end
