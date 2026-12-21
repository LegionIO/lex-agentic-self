# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self do
  describe '.method_competence' do
    it 'reconstructs opposing experiences for each method without retaining state across replays' do
      results = Array.new(10) { [{ method: 'verify.tests', success: true }, { method: 'ask-first', success: false }] }.flatten
      scores = described_class.method_competence(outcomes: results)
      expect(scores).to eq('verify.tests' => { competence: 0.8257, attempts: 10, successes: 10 },
                           'ask-first'    => { competence: 0.1743, attempts: 10, successes: 0 })
      expect(described_class.method_competence(outcomes: results)).to eq(scores)
      expect(described_class.method_competence(outcomes: [])).to eq({})
    end

    it 'uses chronological outcomes so a recent reversal changes the estimate' do
      history = [true, false].map { |success| { method: 'verify_tests', success: success } }
      expect(described_class.method_competence(outcomes: history)['verify_tests'][:competence]).to eq(0.495)
      expect(described_class.method_competence(outcomes: history.reverse)['verify_tests'][:competence]).to eq(0.505)
    end

    it 'yields exactly the scored observations in order, including later trials for a retained method' do
      rows = [{ id: 'old', method: 'first', success: true }, { id: 'a', method: 'first', success: true },
              { id: 'invalid', method: 'first', success: nil }, { id: 'excluded', method: 'second', success: true },
              { id: 'b', method: 'first', success: false }].each(&:freeze).freeze
      policy = { agentic: { self: { competence: { max_history: 4, max_methods: 1 } } } }
      Legion::Settings.with_overlay(extensions: policy) do
        evidence = []
        scores = described_class.method_competence(outcomes: rows) { |row| evidence << row.fetch(:id) }
        expect(evidence).to eq(%w[a b])
        expect(scores).to eq(described_class.method_competence(outcomes: rows))
        expect(scores).to eq('first' => { competence: 0.495, attempts: 2, successes: 1 })
      end
    end

    it 'discards unsafe labels and ambiguous outcomes without interpolating or interning them' do
      labels = [nil, 1, :symbol, 'inv()ke', "tool\nignore", 'two words', 'x' * 65, 'λ', 'a/b']
      invalid = labels.map { |label| { method: label, success: true } }
      invalid += [nil, 0, 1, 'false', :success].map { |value| { method: 'test', success: value } }
      expect(described_class.method_competence(outcomes: invalid + [nil, {}])).to eq({})
      expect(described_class.method_competence(outcomes: nil)).to eq({})
    end
  end

  describe 'legacy snapshot bridge' do
    around do |example|
      personality = described_class.personality_snapshot
      reflections = described_class.reflection_snapshot
      example.run
    ensure
      described_class.restore_personality(data: personality)
      described_class.restore_reflections(data: reflections)
    end

    it 'uses the restored standalone profile for Mesh comparisons without consulting a private session' do
      runner = Legion::Extensions::Agentic::Self::Personality::Runners::Personality
      traits = described_class.personality_snapshot[:traits].transform_values { 1.0 }
      expect(runner.personality_compatibility(other_profile: traits)[:compatibility]).to eq(0.5)
      expect(described_class.restore_personality(data: { traits: traits, observations: 3 })).to be(true)
      expect(runner.personality_compatibility(other_profile: traits)[:compatibility]).to eq(1.0)
      private_session = described_class.session(agent_id: 'agent', identity: 'private')
      expect(private_session.personality_profile[:observations]).to eq(0)
      runner.update_personality(tick_results: { curiosity: { intensity: 0.0 } })
      expect(described_class.personality_snapshot[:observations]).to eq(4)
      expect(private_session.personality_profile[:observations]).to eq(0)
    end

    it 'declines malformed data without changing the live standalone models' do
      profile = described_class.personality_snapshot
      history = described_class.reflection_snapshot
      expect(described_class).to receive(:handle_exception).with(
        an_instance_of(Legion::Extensions::Agentic::Self::InvalidSnapshot), level: :warn, operation: :restore_personality
      )
      expect(described_class).to receive(:handle_exception).with(
        an_instance_of(Legion::Extensions::Agentic::Self::InvalidSnapshot), level: :warn, operation: :restore_reflections
      )

      expect(described_class.restore_personality(data: profile.merge(traits: {}))).to be(false)
      expect(described_class.restore_reflections(data: [{}])).to be(false)
      expect(described_class.personality_snapshot).to eq(profile)
      expect(described_class.reflection_snapshot).to eq(history)
    end

    it 'restores standalone personalities and reflection history without exporting private session state' do
      session = described_class.session(agent_id: 'agent', identity: 'owner')
      session.observe_tick(tick_results: { curiosity: { intensity: 0.9 } })
      session.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      expect(described_class.personality_snapshot[:observations]).to eq(0)
      expect(described_class.reflection_snapshot).to be_empty

      profile = session.personality_profile
      history = session.snapshot[:reflection][:entries]
      expect(described_class.restore_personality(data: profile)).to be(true)
      expect(described_class.restore_reflections(data: history)).to be(true)
      expect(described_class.personality_snapshot).to include(traits: profile[:traits], observations: 1)
      expect(described_class.reflection_snapshot).to eq(history)
      described_class.restore_reflections(data: [])
      expect(session.cognitive_health[:unacted_count]).to eq(1)
    end
  end
end
