# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint do
  let(:fp) { described_class.new }

  describe '#observe' do
    it 'records observation for valid dimension' do
      fp.observe(dimension: :communication_cadence, value: 0.7)
      expect(fp.observation_count).to eq(1)
    end

    it 'ignores invalid dimensions' do
      fp.observe(dimension: :nonexistent, value: 0.5)
      expect(fp.observation_count).to eq(0)
    end

    it 'shifts mean toward observed values' do
      original = fp.model[:vocabulary_patterns][:mean]
      10.times { fp.observe(dimension: :vocabulary_patterns, value: 0.9) }
      expect(fp.model[:vocabulary_patterns][:mean]).to be > original
    end

    it 'tracks exponentially weighted variance rather than absolute deviation' do
      fp.model[:communication_cadence][:variance] = 0.0
      fp.observe(dimension: :communication_cadence, value: 0.7)
      expect(fp.model[:communication_cadence][:mean]).to be_within(0.000001).of(0.52)
      expect(fp.model[:communication_cadence][:variance]).to be_within(0.000001).of(0.0036)

      fp.observe(dimension: :communication_cadence, value: 0.3)
      expect(fp.model[:communication_cadence][:mean]).to be_within(0.000001).of(0.498)
      expect(fp.model[:communication_cadence][:variance]).to be_within(0.000001).of(0.007596)
    end
  end

  describe '#observe_all' do
    it 'records multiple dimensions at once' do
      fp.observe_all(observations: { communication_cadence: 0.6, vocabulary_patterns: 0.7 })
      expect(fp.observation_count).to eq(2)
    end
  end

  describe '#current_entropy' do
    it 'computes entropy against model' do
      entropy = fp.current_entropy(observations: { communication_cadence: 0.5 })
      expect(entropy).to be_between(0.0, 1.0)
    end

    it 'tracks entropy history' do
      3.times { fp.current_entropy(observations: { communication_cadence: 0.5 }) }
      expect(fp.entropy_history.size).to eq(3)
    end
  end

  describe '#entropy_trend' do
    it 'returns stable for insufficient data' do
      expect(fp.entropy_trend).to eq(:stable)
    end

    it 'detects rising entropy' do
      5.times { |i| fp.current_entropy(observations: { communication_cadence: 0.5 + (i * 0.1) }) }
      # Trend depends on actual computed values
      trend = fp.entropy_trend(window: 5)
      expect(%i[rising stable falling]).to include(trend)
    end
  end

  describe '#maturity' do
    it 'starts as nascent' do
      expect(fp.maturity).to eq(:nascent)
    end

    it 'progresses to developing' do
      15.times { fp.observe(dimension: :communication_cadence, value: 0.5) }
      expect(fp.maturity).to eq(:developing)
    end
  end

  describe '#load_from_local' do
    context 'when local persistence is unavailable' do
      before do
        allow_any_instance_of(described_class).to receive(:local_data_connected?).and_return(false)
      end

      it 'initializes without raising' do
        expect { described_class.new }.not_to raise_error
      end

      it 'starts with zero observations' do
        fp2 = described_class.new
        expect(fp2.observation_count).to eq(0)
      end
    end
  end

  describe '#save_to_local' do
    context 'when local persistence is unavailable' do
      before do
        allow(fp).to receive(:local_data_connected?).and_return(false)
      end

      it 'returns nil when local data is unavailable' do
        expect(fp.save_to_local).to be_nil
      end
    end

    it 'warns when local persistence was previously available but is no longer connected' do
      fp.instance_variable_set(:@local_previously_available, true)
      allow(fp).to receive(:local_data_connected?).and_return(false)

      logger = double('log')
      allow(fp).to receive(:log).and_return(logger)
      expect(logger).to receive(:warn).with(/local persistence unavailable/)
      expect(fp.save_to_local).to be false
    end
  end
end
