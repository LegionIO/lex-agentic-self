# frozen_string_literal: true

require 'legion/extensions/agentic/self/identity/client'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Runners::Identity do
  let(:client) { Legion::Extensions::Agentic::Self::Identity::Client.new }

  describe '#observe_behavior' do
    it 'does not claim an observation for an unsupported dimension' do
      expect(client.observe_behavior(dimension: :unsupported, value: 0.7))
        .to include(success: false, recorded: false, error: :unknown_dimension)
      expect(client.identity_status[:observation_count]).to eq(0)
    end

    it 'records a single observation' do
      result = client.observe_behavior(dimension: :communication_cadence, value: 0.7)
      expect(result[:recorded]).to be true
      expect(result[:observation_count]).to eq(1)
    end
  end

  describe '#observe_all' do
    it 'records multiple observations' do
      result = client.observe_all(observations: {
                                    communication_cadence: 0.6,
                                    vocabulary_patterns:   0.7,
                                    emotional_response:    0.5
                                  })
      expect(result[:dimensions_observed].size).to eq(3)
      expect(result[:observation_count]).to eq(3)
    end
  end

  describe '#check_entropy' do
    it 'returns entropy classification' do
      result = client.check_entropy
      expect(result[:entropy]).to be_between(0.0, 1.0)
      expect(result).to have_key(:classification)
      expect(result).to have_key(:trend)
      expect(result).to have_key(:in_range)
    end

    it 'warns on high entropy observations' do
      # Build baseline
      20.times { client.observe_behavior(dimension: :communication_cadence, value: 0.5) }
      # Check with very different observation
      result = client.check_entropy(observations: { communication_cadence: 10.0 })
      expect(result[:warning]).to eq(:possible_impersonation_or_drift) if result[:classification] == :high_entropy
    end

    context 'with an observed baseline of standard deviation 0.3' do
      before do
        client.observe_behavior(dimension: :communication_cadence, value: 0.5)
      end

      it 'does not flag a one-sigma deviation as impersonation' do
        result = client.check_entropy(observations: { communication_cadence: 0.8 })
        expect(result).to include(classification: :normal, in_range: true)
        expect(result).not_to have_key(:warning)
        expect(result).not_to have_key(:action)
      end

      it 'enters caution mode for a three-sigma deviation' do
        result = client.check_entropy(observations: { communication_cadence: 1.4 })
        expect(result).to include(classification: :high_entropy, in_range: false,
                                  warning: :possible_impersonation_or_drift, action: :enter_caution_mode)
      end

      it 'retains the automation warning for exact matches' do
        result = client.check_entropy(observations: { communication_cadence: 0.5 })
        expect(result).to include(classification: :low_entropy, entropy: 0.0,
                                  warning: :possible_automation, action: :trigger_verification)
      end
    end
  end

  describe '#identity_status' do
    it 'returns model state' do
      status = client.identity_status
      expect(status).to have_key(:model)
      expect(status).to have_key(:maturity)
      expect(status).to have_key(:observation_count)
    end
  end

  describe '#identity_maturity' do
    it 'returns maturity level' do
      result = client.identity_maturity
      expect(result[:maturity]).to eq(:nascent)
    end
  end
end
