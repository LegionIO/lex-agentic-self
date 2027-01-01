# frozen_string_literal: true

require 'tmpdir'
require 'legion/data/local'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint, 'local persistence' do
  context 'with an isolated native local store' do
    let(:local) { Legion::Data::Local }
    let(:storage) { Legion::Data::Model::Local::Identity::Fingerprint }

    around do |example|
      Dir.mktmpdir('self-identity') do |directory|
        Legion::Settings.with_overlay(data: { log: false, local: { query_log: false } }) do
          local.setup(database: File.join(directory, 'identity.sqlite3'))
          require 'legion/extensions/agentic/self/identity/local_models'
          example.run
        ensure
          local.shutdown
        end
      end
    end

    def stored_state(**)
      names = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS.map(&:to_s)
      Legion::Data::Model::Local::Identity::Fingerprint.read_state(dimensions: names)
    end

    def write_state(dimensions:, metadata:, **)
      names = dimensions.map { |row| row.fetch(:dimension) }
      state = Legion::Data::Model::Local::Identity::Fingerprint.read_state(dimensions: names)
      Legion::Data::Model::Local::Identity::Fingerprint.save_state(
        dimensions: dimensions, metadata: metadata, expected_metadata: state[:metadata]
      )
    end

    it 'loads an empty database and saves all dimensions plus one metadata row' do
      fingerprint = described_class.new
      expect(fingerprint.load_from_local).to be(true)
      expect(fingerprint.observation_count).to eq(0)
      expect(fingerprint.save_to_local).to be(true)
      expect(stored_state[:dimensions].map { |row| row[:dimension] }).to match_array(fingerprint.model.keys.map(&:to_s))
      expect(stored_state[:metadata]).to include(observation_count: 0)
    end

    it 'updates existing rows and persists measured means and counts' do
      fingerprint = described_class.new
      fingerprint.observe(dimension: :vocabulary_patterns, value: 0.8)
      expect(fingerprint.save_to_local).to be(true)
      9.times { fingerprint.observe(dimension: :vocabulary_patterns, value: 0.9) }
      expect(fingerprint.save_to_local).to be(true)

      rows = stored_state[:dimensions].select { |row| row[:dimension] == 'vocabulary_patterns' }
      expect(rows.size).to eq(1)
      expect(rows.first[:mean]).to be > 0.5
      expect(rows.first[:observations]).to eq(10)
      expect(stored_state[:metadata]).to include(observation_count: 10)
    end

    it 'round-trips the measured model, maturity and entropy trend' do
      first = described_class.new
      12.times { first.observe(dimension: :communication_cadence, value: 0.7) }
      8.times { first.observe(dimension: :vocabulary_patterns, value: 0.6) }
      5.times { first.current_entropy(observations: { communication_cadence: first.model[:communication_cadence][:mean] }) }
      5.times { first.current_entropy(observations: { communication_cadence: 0.0 }) }
      expect(first.entropy_trend).to eq(:rising)
      expect(first.save_to_local).to be(true)
      metadata = json_load(stored_state[:metadata][:entropy_history])
      expect(metadata).to include(format: 2)
      expect(metadata[:entries].size).to eq(10)
      expect(metadata[:entries].first).to include(:entropy, :at)

      fresh = described_class.new
      expect(fresh.observation_count).to eq(20)
      expect(fresh.maturity).to eq(:developing)
      expect(fresh.entropy_history).to eq(first.entropy_history)
      expect(fresh.entropy_trend).to eq(:rising)
      first.model.each do |name, dimension|
        expect(fresh.model[name][:observations]).to eq(dimension[:observations])
        expect(fresh.model[name][:mean]).to be_within(1e-10).of(dimension[:mean])
        expect(fresh.model[name][:variance]).to be_within(1e-10).of(dimension[:variance])
      end
    end

    it 'keeps legacy standard deviations and history in their existing wire representation' do
      history = [{ entropy: 0.3, at: Time.utc(2026, 1, 1).iso8601 }]
      write_state(
        dimensions: [{ dimension: 'communication_cadence', mean: 0.5, variance: 0.3, observations: 42, last_observed: Time.now.utc }],
        metadata:   { observation_count: 42, entropy_history: json_dump(history) }
      )
      fingerprint = described_class.new
      expect(fingerprint.model[:communication_cadence][:observations]).to eq(42)
      expect(fingerprint.model[:communication_cadence][:variance]).to be_within(1e-9).of(0.09)
      expect(fingerprint.entropy_history).to eq([{ entropy: 0.3, at: Time.utc(2026, 1, 1) }])
      expect(fingerprint.current_entropy(observations: { communication_cadence: 0.8 })).to be_within(1e-9).of(1.0 / 3)
      fingerprint.observe(dimension: :communication_cadence, value: 0.8)
      expect(fingerprint.model[:communication_cadence][:variance]).to be_within(1e-9).of(0.0891)
      expect(fingerprint.save_to_local).to be(true)
      expect(json_load(stored_state[:metadata][:entropy_history])).to be_a(Array)
      legacy = stored_state[:dimensions].find { |row| row[:dimension] == 'communication_cadence' }
      expect(legacy[:variance]).to be_within(1e-10).of(Math.sqrt(0.0891))

      restored = described_class.new
      expect(restored.observation_count).to eq(43)
      expect(restored.model[:communication_cadence][:variance]).to be_within(1e-9).of(0.0891)
    end

    it 'accepts the existing format-2 data with its original variance and skips unknown dimensions' do
      write_state(
        dimensions: [{ dimension: 'temporal_patterns', mean: 0.75, variance: 0.04, observations: 6, last_observed: nil },
                     { dimension: 'ignored_dimension', mean: 0.9, variance: 0.0, observations: 1, last_observed: nil }],
        metadata:   { observation_count: 6, entropy_history: json_dump({ format: 2, entries: [] }) }
      )
      fingerprint = described_class.new
      expect(fingerprint.model[:temporal_patterns]).to include(mean: 0.75, variance: 0.04, observations: 6)
      expect(fingerprint.model).not_to have_key(:ignored_dimension)
      expect(fingerprint.model.size).to eq(6)
    end

    it 'restores the recorded observation count even when no dimension rows remain' do
      write_state(dimensions: [], metadata: { observation_count: 57, entropy_history: json_dump([]) })
      expect(described_class.new.observation_count).to eq(57)
    end

    it 'reports partial native effects truthfully and can resume an identical save' do
      fingerprint = described_class.new
      fingerprint.observe(dimension: :emotional_response, value: 0.3)
      original = storage.method(:write_dimension)
      calls = 0
      allow(storage).to receive(:write_dimension) do |**arguments|
        calls += 1
        raise IOError, 'synthetic interruption' if calls == 2

        original.call(**arguments)
      end
      expect(fingerprint.save_to_local).to be(false)
      expect(stored_state[:dimensions].size).to eq(1)
      expect(stored_state[:metadata][:observation_count]).to eq(1)
      allow(storage).to receive(:write_dimension).and_call_original
      expect(fingerprint.save_to_local).to be(true)
      expect(stored_state[:dimensions].size).to eq(6)
      expect(described_class.new.observation_count).to eq(1)
    end

    it 'keeps the live state intact if the saved metadata is unreadable or unsupported' do
      fingerprint = described_class.new
      fingerprint.observe(dimension: :decision_patterns, value: 0.4)
      before = fingerprint.snapshot
      write_state(dimensions: [{ dimension: 'decision_patterns', mean: 0.9, variance: 0.0, observations: 3, last_observed: nil }],
                  metadata:   { observation_count: 3, entropy_history: '{bad data' })
      expect(fingerprint).to receive(:handle_exception).with(
        an_instance_of(Legion::JSON::ParseError), level: :warn, operation: :identity_fingerprint_decode
      ) do |error|
        expect(error.message).not_to include('bad data')
        expect(error.data).to be_nil
        expect(error.cause).to be_nil
        expect(error.backtrace).not_to be_empty
        expect(error.backtrace.join).not_to include('/', 'bad data')
      end
      expect(fingerprint).to receive(:handle_exception).with(
        an_instance_of(Legion::Extensions::Agentic::Self::InvalidSnapshot), level: :warn, operation: :identity_fingerprint_decode
      )
      expect(fingerprint.load_from_local).to be(false)
      expect(fingerprint.snapshot).to eq(before)
      write_state(dimensions: [], metadata: { observation_count: 3, entropy_history: json_dump({ format: 99, entries: [] }) })
      expect(fingerprint.load_from_local).to be(false)
      expect(fingerprint.snapshot).to eq(before)
    end

    it 'propagates programming errors while loading a saved model' do
      fingerprint = described_class.new
      allow(fingerprint).to receive(:restore).and_raise(ArgumentError, 'unexpected keyword')
      expect { fingerprint.load_from_local }.to raise_error(ArgumentError, 'unexpected keyword')
    end

    it 'never accesses node storage for isolated sessions, including on restoration' do
      legacy = described_class.new
      legacy.observe(dimension: :communication_cadence, value: 0.9)
      expect(legacy.save_to_local).to be(true)
      saved = stored_state
      RSpec::Mocks.with_temporary_scope do
        expect(local).not_to receive(:connected?)
        expect(storage).not_to receive(:read_state)
        expect(storage).not_to receive(:save_state)

        session = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'partner-a')
        expect(session.identity_status[:observation_count]).to eq(0)
        session.observe_tick(tick_results: {}, observations: { communication_cadence: 0.05 })
        resumed = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'partner-a')
        expect(resumed.restore(snapshot: json_load(json_dump(session.snapshot)))).to be(true)
        expect(resumed.identity_status.dig(:model, :communication_cadence, :mean)).to be_within(0.0001).of(0.05)
        isolated = described_class.new(local_persistence: false)
        expect(isolated.save_to_local).to be_nil
        expect(isolated.load_from_local).to be_nil
      end
      expect(stored_state).to eq(saved)
    end
  end

  context 'when node storage is unavailable' do
    before { allow(Legion::Data::Local).to receive(:connected?).and_return(false) }

    it 'keeps a fresh local model and makes persistence calls harmless' do
      fingerprint = described_class.new
      expect(fingerprint.model[:communication_cadence][:mean]).to eq(0.5)
      expect(fingerprint.observation_count).to eq(0)
      expect(fingerprint.entropy_history).to be_empty
      expect(fingerprint.save_to_local).to be_nil
      expect(fingerprint.load_from_local).to be_nil
    end
  end
end
