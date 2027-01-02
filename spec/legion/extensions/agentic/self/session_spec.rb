# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Session do
  subject(:session) { Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'principal-a') }

  let(:owner) { { agent_id: 'agent-a', identity: 'principal-a' } }
  let(:observations) { { communication_cadence: 0.3 } }
  let(:tick) do
    { working_memory_integration: { status: :completed, meaningful: true, curiosity_intensity: 0.9, active_count: 8 },
      emotional_evaluation:       { momentum: { stability: 0.9 } },
      prediction_engine:          { confidence: 0.1, description: 'do not retain this input' } }
  end

  it 'rejects missing owner components' do
    expect { Legion::Extensions::Agentic::Self.session(agent_id: ' ', identity: 'principal-a') }.to raise_error(ArgumentError)
    expect { Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: nil) }.to raise_error(ArgumentError)
  end

  it 'observes completed provider fields without treating stated confidence as accuracy' do
    result = session.observe_tick(tick_results: tick, observations: observations)
    expect(result).to include(updated: true)
    expect(result[:identity]).to include(observation_count: 1, dimensions_observed: [:communication_cadence])
    expect(result[:personality]).to include(observations: 1, formed: false)
    expect(result[:personality][:traits]).to include(openness: 0.507, neuroticism: 0.492, conscientiousness: 0.5)
  end

  it 'ignores idle ticks, failed phases, unknown dimensions and nonfinite scores' do
    before = session.snapshot
    ignored = { working_memory_integration: { status: :failed, curiosity_intensity: 1.0 },
                prediction_engine:          { meaningful: false, accuracy: 1.0 },
                mesh_interface:             { status: :skipped, message_count: 1 },
                emotional_evaluation:       { volatility: Float::NAN },
                mood:                       { stability: Float::INFINITY } }
    invalid = { other: 0.2, communication_cadence: -1, temporal_patterns: '0.1', decision_patterns: Float::NAN }
    expect(session.observe_tick(tick_results: {}, observations: {})).to include(updated: false)
    expect(session.observe_tick(tick_results: ignored, observations: invalid)).to include(updated: false)
    expect(session.reflect(tick_results: ignored)).to include(status: :skipped, meaningful: false)
    expect(session.check_entropy(observations: invalid)).to include(status: :skipped, meaningful: false)
    expect(session.snapshot).to eq(before)
  end

  it 'filters partner-specific measurements by the authenticated owner' do
    other = { agent_id: 'principal-b', message_count: 9, direct_address_ratio: 1.0 }
    own = { agent_id: 'principal-a', direct_address_ratio: 0.8 }
    matched = session.observe_tick(tick_results: { social_cognition: { reputation_updates: [other, own] } })
    ignored = session.observe_tick(tick_results: { social: { partners: { 'principal-b' => other } } })
    expect(matched[:updated]).to be(true)
    expect(ignored[:updated]).to be(false)
    expect(session.personality_profile[:traits]).to include(extraversion: 0.5, agreeableness: 0.506)
  end

  it 'reports personality-only learning without incrementing identity samples' do
    result = session.observe_tick(tick_results: tick)
    expect(result[:updated]).to be(true)
    expect(result[:identity][:observation_count]).to eq(0)
    expect(result[:personality][:observations]).to eq(1)
  end

  it 'checks the prior baseline without training on the query or scoring missing dimensions' do
    expect(session.check_entropy(observations: observations)).to include(status: :deferred, reason: :no_baseline)
    100.times { session.observe_tick(tick_results: {}, observations: observations) }
    expect(session.check_entropy(observations: { temporal_patterns: 0.2 })).to include(status: :deferred)
    expect(session.check_entropy(observations: observations)[:entropy]).to be < 0.01
    drift = session.check_entropy(observations: { communication_cadence: 1.0, temporal_patterns: 0.2 })
    expect(drift).to include(classification: :high_entropy, status: :completed, meaningful: true, observation_count: 100)
    expect(session.identity_status[:entropy_history_size]).to eq(2)
  end

  it 'does not mistake the neutral defaults for previous behavior' do
    expect(session.personality_profile[:dominant]).to be_nil
    sample = { communication_cadence: 0.0, vocabulary_patterns: 1.0 }
    session.observe_tick(tick_results: {}, observations: sample)
    expect(session.check_entropy(observations: sample)[:entropy]).to eq(0.0)
  end

  it 'keeps sessions independent and rejects snapshots from another agent or human' do
    session.observe_tick(tick_results: tick, observations: observations)
    session.reflect(tick_results: tick, enhance: false)
    [owner.merge(agent_id: 'agent-b'), owner.merge(identity: 'principal-b')].each do |scope|
      other = Legion::Extensions::Agentic::Self.session(**scope)
      expect { other.restore(snapshot: session.snapshot) }.to raise_error(Legion::Extensions::Agentic::Self::InvalidSnapshot, /scope/)
      expect(other.personality_profile[:observations]).to eq(0)
      expect(other.identity_status[:observation_count]).to eq(0)
      expect(other.cognitive_health[:unacted_count]).to eq(0)
    end
    expect(Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'principal-a').identity_status[:observation_count]).to eq(0)
  end

  it 'round-trips the live state without consulting the shared fingerprint, an LLM or raw messages' do
    expect_any_instance_of(Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint).not_to receive(:load_from_local)
    expect_any_instance_of(Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint).not_to receive(:save_to_local)
    expect(Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer).not_to receive(:available?)

    10.times { session.observe_tick(tick_results: tick, observations: observations) }
    session.check_entropy(observations: observations)
    expect(session.reflect(tick_results: tick, enhance: false)).to include(reflections_generated: 1)
    encoded = json_dump(session.snapshot)
    expect(encoded).not_to include('do not retain this input', 'principal-a')
    restored = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'principal-a')
    expect(restored.restore(snapshot: json_load(encoded))).to be(true)
    expect(restored.snapshot).to eq(session.snapshot)
    expect(restored.cognitive_health).to eq(session.cognitive_health)
    expect(restored.observe_tick(tick_results: tick, observations: observations))
      .to eq(session.observe_tick(tick_results: tick, observations: observations))
    expect(restored.check_entropy(observations: observations)).to eq(session.check_entropy(observations: observations))
  end

  it 'restores trend measurements for future reflections' do
    5.times { session.reflect(tick_results: { prediction_engine: { confidence: 0.95 } }, enhance: false) }
    restored = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'principal-a')
    restored.restore(snapshot: session.snapshot)
    results = Array.new(5) { restored.reflect(tick_results: { prediction_engine: { confidence: 0.5 } }, enhance: false) }
    expect(results.last[:new_reflections]).to include(a_hash_including(category: :prediction_calibration))
  end

  it 'rejects a corrupted state atomically and exposes no mutable internals' do
    session.observe_tick(tick_results: tick, observations: observations)
    session.reflect(tick_results: tick, enhance: false)
    before = session.snapshot
    invalid = session.snapshot
    invalid[:identity][:model][:communication_cadence][:mean] = 1.0
    invalid[:personality][:traits][:openness] = 0.0
    invalid[:reflection][:entries].first[:observation].replace('mutated')
    invalid[:reflection][:entries].first[:recommendation] = 'unexpected'
    expect { session.restore(snapshot: invalid) }.to raise_error(Legion::Extensions::Agentic::Self::InvalidSnapshot)
    expect { session.restore(snapshot: before.merge(schema_version: 2)) }.to raise_error(Legion::Extensions::Agentic::Self::InvalidSnapshot)
    expect(session.snapshot).to eq(before)
  end

  it 'classifies nested corrupt timestamps without including the private value' do
    session.observe_tick(tick_results: tick, observations: observations)
    before = session.snapshot
    invalid = session.snapshot
    invalid[:identity][:model][:communication_cadence][:last_observed] = 'private invalid timestamp'
    expect { session.restore(snapshot: invalid) }.to raise_error(Legion::Extensions::Agentic::Self::InvalidSnapshot) do |error|
      expect(error.message).to eq('invalid self snapshot timestamp')
      expect(error.cause).to be_nil
    end
    invalid = session.snapshot
    invalid[:personality][:history].first[:at] = 'private invalid timestamp'
    expect { session.restore(snapshot: invalid) }.to raise_error(Legion::Extensions::Agentic::Self::InvalidSnapshot)
    expect(session.snapshot).to eq(before)
  end

  it 'forms reproducible but distinct traits after contrasting histories' do
    same = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'principal-a')
    opposite = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-b', identity: 'principal-a')
    100.times do
      session.observe_tick(tick_results: tick)
      same.observe_tick(tick_results: tick)
      opposite.observe_tick(tick_results: { working_memory_integration: { curiosity_intensity: 0.1, active_count: 2 } })
    end
    expect(session.personality_profile).to eq(same.personality_profile)
    expect(session.personality_profile).to include(formed: true, observations: 100)
    expect(session.personality_profile[:traits][:openness]).to eq(0.797)
    expect(opposite.personality_profile[:traits][:openness]).to eq(0.203)
  end
end
