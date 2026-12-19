# frozen_string_literal: true

require 'sequel'
require 'sequel/extensions/migration'
require 'sqlite3'
require 'tmpdir'

RSpec.describe Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint, 'local persistence' do
  context 'with an isolated SQLite database' do
    let(:db) { Sequel.sqlite(keep_reference: false) }
    let(:local) do
      connection = db
      Module.new do
        define_singleton_method(:connected?) { true }
        define_singleton_method(:connection) { connection }
      end
    end

    let(:migrations) do
      gem_dir = Gem.loaded_specs.fetch('lex-agentic-self').gem_dir
      File.join(gem_dir, 'lib/legion/extensions/agentic/self/identity/local_migrations')
    end

    before do
      Sequel::TimestampMigrator.new(db, migrations).run
      stub_const('Legion::Data::Local', local)
    end

    after { db.disconnect }

    it 'loads an empty database and saves all dimensions plus one metadata row' do
      fingerprint = described_class.new
      expect(fingerprint.load_from_local).to be(true)
      expect(fingerprint.observation_count).to eq(0)
      expect(fingerprint.save_to_local).to be(true)
      expect(db[:identity_fingerprint].select_map(:dimension)).to match_array(fingerprint.model.keys.map(&:to_s))
      expect(db[:identity_meta].count).to eq(1)
    end

    it 'updates existing rows and persists measured means and counts' do
      fingerprint = described_class.new
      fingerprint.observe(dimension: :vocabulary_patterns, value: 0.8)
      expect(fingerprint.save_to_local).to be(true)
      9.times { fingerprint.observe(dimension: :vocabulary_patterns, value: 0.9) }
      expect(fingerprint.save_to_local).to be(true)

      rows = db[:identity_fingerprint].where(dimension: 'vocabulary_patterns')
      expect(rows.count).to eq(1)
      expect(rows.get(:mean)).to be > 0.5
      expect(rows.get(:observations)).to eq(10)
      expect(db[:identity_meta].select_map(:observation_count)).to eq([10])
    end

    it 'round-trips the measured model, maturity and entropy trend' do
      first = described_class.new
      12.times { first.observe(dimension: :communication_cadence, value: 0.7) }
      8.times { first.observe(dimension: :vocabulary_patterns, value: 0.6) }
      5.times { first.current_entropy(observations: { communication_cadence: first.model[:communication_cadence][:mean] }) }
      5.times { first.current_entropy(observations: { communication_cadence: 0.0 }) }
      expect(first.entropy_trend).to eq(:rising)
      expect(first.save_to_local).to be(true)
      metadata = Legion::JSON.load(db[:identity_meta].get(:entropy_history))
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

    it 'converts legacy deviations once and preserves the old array of entropy samples' do
      db[:identity_fingerprint].insert(dimension: 'communication_cadence', mean: 0.5, variance: 0.3,
                                       observations: 42, last_observed: Time.now.utc)
      history = [{ entropy: 0.3, at: Time.utc(2026, 1, 1).iso8601 }]
      db[:identity_meta].insert(observation_count: 42, entropy_history: Legion::JSON.dump(history))
      fingerprint = described_class.new
      expect(fingerprint.model[:communication_cadence][:observations]).to eq(42)
      expect(fingerprint.model[:communication_cadence][:variance]).to be_within(1e-9).of(0.09)
      expect(fingerprint.entropy_history).to eq([{ entropy: 0.3, at: Time.utc(2026, 1, 1) }])
      expect(fingerprint.current_entropy(observations: { communication_cadence: 0.8 })).to be_within(1e-9).of(1.0 / 3)
      fingerprint.observe(dimension: :communication_cadence, value: 0.8)
      expect(fingerprint.model[:communication_cadence][:variance]).to be_within(1e-9).of(0.0891)
      expect(fingerprint.save_to_local).to be(true)
      expect(Legion::JSON.load(db[:identity_meta].get(:entropy_history))).to include(format: 2)

      restored = described_class.new
      expect(restored.observation_count).to eq(43)
      expect(restored.model[:communication_cadence][:variance]).to be_within(1e-9).of(0.0891)
    end

    it 'accepts the existing format-2 data with its original variance and skips unknown dimensions' do
      db[:identity_fingerprint].insert(dimension: 'temporal_patterns', mean: 0.75, variance: 0.04, observations: 6)
      db[:identity_fingerprint].insert(dimension: 'ignored_dimension', mean: 0.9, observations: 1)
      db[:identity_meta].insert(observation_count: 6,
                                entropy_history:   Legion::JSON.dump({ format: 2, entries: [] }))
      fingerprint = described_class.new
      expect(fingerprint.model[:temporal_patterns]).to include(mean: 0.75, variance: 0.04, observations: 6)
      expect(fingerprint.model).not_to have_key(:ignored_dimension)
      expect(fingerprint.model.size).to eq(6)
    end

    it 'restores the recorded observation count even when no dimension rows remain' do
      db[:identity_meta].insert(observation_count: 57, entropy_history: Legion::JSON.dump([]))
      expect(described_class.new.observation_count).to eq(57)
    end

    it 'rolls back the initial dimension rows if the format marker cannot be inserted' do
      fingerprint = described_class.new
      db.run(<<~SQL)
        CREATE TRIGGER reject_meta_insert BEFORE INSERT ON identity_meta
        BEGIN
          SELECT RAISE(FAIL, 'marker write failed');
        END;
      SQL

      expect(fingerprint.save_to_local).to be(false)
      expect(db[:identity_fingerprint].count).to eq(0)
      expect(db[:identity_meta].count).to eq(0)
    end

    it 'loads a consistent snapshot while another connection upgrades a legacy store' do
      Dir.mktmpdir('identity-fingerprint') do |directory|
        path = File.join(directory, 'fingerprint.sqlite3')
        reader_db = Sequel.sqlite(path, timeout: 5000, keep_reference: false)
        Sequel::TimestampMigrator.new(reader_db, migrations).run
        reader_db.run('PRAGMA journal_mode = WAL')
        writer_db = Sequel.sqlite(path, timeout: 5000, keep_reference: false)
        reader_db[:identity_fingerprint].insert(dimension: 'communication_cadence', mean: 0.5, variance: 0.3,
                                                observations: 1, last_observed: Time.now.utc)
        reader_db[:identity_meta].insert(observation_count: 1, entropy_history: Legion::JSON.dump([]))
        allow(local).to receive(:connection).and_return(reader_db)
        reader = described_class.new
        writer = described_class.new
        allow(writer).to receive(:local_data_connection).and_return(writer_db)

        # Commit the writer after the reader sees the old marker but before it reads the dimensions.
        saved = nil
        upgrade = -> { saved ||= writer.save_to_local }
        metadata = reader_db[:identity_meta].with_extend do
          define_method(:first) do |*args|
            super(*args).tap { upgrade.call }
          end
        end
        allow(reader_db).to receive(:[]).and_call_original
        allow(reader_db).to receive(:[]).with(:identity_meta).and_return(metadata)

        expect(reader.load_from_local).to be(true)
        expect(saved).to be(true)
        expect(reader.model[:communication_cadence][:variance]).to be_within(1e-9).of(0.09)
        expect(writer_db[:identity_fingerprint].where(dimension: 'communication_cadence').get(:variance)).to be_within(1e-9).of(0.09)
        expect(Legion::JSON.load(writer_db[:identity_meta].get(:entropy_history))).to include(format: 2)
        allow(local).to receive(:connection).and_return(writer_db)
        expect(described_class.new.model[:communication_cadence][:variance]).to be_within(1e-9).of(writer.model[:communication_cadence][:variance])
      ensure
        reader_db&.disconnect
        writer_db&.disconnect
      end
    end

    it 'rolls back the dimension writes if metadata cannot be committed' do
      fingerprint = described_class.new
      fingerprint.observe(dimension: :emotional_response, value: 0.3)
      expect(fingerprint.save_to_local).to be(true)
      saved = db[:identity_fingerprint].order(:id).all
      db.run(<<~SQL)
        CREATE TRIGGER reject_meta_update BEFORE UPDATE ON identity_meta
        BEGIN
          SELECT RAISE(ABORT, 'simulated metadata failure');
        END;
      SQL
      fingerprint.observe(dimension: :emotional_response, value: 0.9)
      expect(fingerprint.save_to_local).to be(false)
      expect(db[:identity_fingerprint].order(:id).all).to eq(saved)
      expect(described_class.new.observation_count).to eq(1)
    end

    it 'keeps the live state intact if the saved metadata is unreadable or unsupported' do
      fingerprint = described_class.new
      fingerprint.observe(dimension: :decision_patterns, value: 0.4)
      before = fingerprint.snapshot
      db[:identity_fingerprint].insert(dimension: 'decision_patterns', mean: 0.9, observations: 3)
      db[:identity_meta].insert(observation_count: 3, entropy_history: '{bad data')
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
      db[:identity_meta].update(entropy_history: Legion::JSON.dump({ format: 99, entries: [] }))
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
      saved = db[:identity_fingerprint].order(:id).all
      expect(local).not_to receive(:connected?)
      expect(local).not_to receive(:connection)

      session = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'partner-a')
      expect(session.identity_status[:observation_count]).to eq(0)
      session.observe_tick(tick_results: {}, observations: { communication_cadence: 0.05 })
      resumed = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'partner-a')
      expect(resumed.restore(snapshot: Legion::JSON.load(Legion::JSON.dump(session.snapshot)))).to be(true)
      expect(resumed.identity_status.dig(:model, :communication_cadence, :mean)).to be_within(0.0001).of(0.05)
      isolated = described_class.new(local_persistence: false)
      expect(isolated.save_to_local).to be_nil
      expect(isolated.load_from_local).to be_nil
      expect(db[:identity_fingerprint].order(:id).all).to eq(saved)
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
