# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require 'legion/extensions/agentic/self/session'

RSpec.describe Legion::Extensions::Agentic::Self, 'settings' do
  let(:session) { Legion::Extensions::Agentic::Self.session(agent_id: 'local-agent', identity: 'reader') }
  let(:sample) { { communication_cadence: 0.3 } }
  let(:tick) { { working_memory_integration: { curiosity_intensity: 0.0, active_count: 5 }, prediction_engine: { confidence: 0.25 } } }

  def with_settings(**values, &)
    Legion::Settings.with_overlay({ extensions: { agentic: { self: values } } }, &)
  end

  it 'provides independent default weight tables for each settings merge' do
    defaults = Legion::Extensions::Agentic::Self.default_settings
    expect(defaults[:reflection][:health_weights]).to eq(
      prediction_calibration: 0.25, curiosity_effectiveness: 0.15, emotional_stability: 0.15,
      trust_drift: 0.15, memory_health: 0.15, cognitive_load: 0.15
    )
    expect(defaults[:reflection][:enhance]).to be(true)
    expect(defaults[:relationship_arc][:health_weights]).to eq(
      attachment_strength: 0.4, reciprocity_balance: 0.3, communication_consistency: 0.3
    )
    expect(defaults[:relationship_arc][:health_weights].values.sum).to eq(1.0)
    defaults[:personality][:signal_weights][:novel_domains] = 0.0
    defaults[:personality][:partner_weights][:partner_consistency] = 0.0
    defaults[:reflection][:health_weights][:trust_drift] = 0.0
    defaults[:relationship_arc][:health_weights][:attachment_strength] = 0.0
    expect(described_class.settings[:personality][:signal_weights][:novel_domains]).to eq(0.4)
    expect(described_class.settings[:personality][:partner_weights][:partner_consistency]).to eq(0.2)
    expect(described_class.settings[:reflection][:health_weights][:trust_drift]).to eq(0.15)
    expect(described_class.settings[:relationship_arc][:health_weights][:attachment_strength]).to eq(0.4)
  end

  it 'preserves the default weighted mean and bounds a stronger update by the measurement' do
    model = Legion::Extensions::Agentic::Self::Personality::Helpers::TraitModel.new
    model.update(curiosity_intensity: 1.0, novel_domains: 0.0)
    expect(model.trait(:openness)).to be_within(1e-9).of((0.5 * 0.98) + (0.02 * (0.3 / 0.7)))
    with_settings(personality: { trait_alpha: 1.0, signal_weights: { curiosity_intensity: 1.0 } }) do
      model.update(curiosity_intensity: 0.7)
      expect(model.trait(:openness)).to eq(0.7)
    end
  end

  it 'normalizes live positive health weights and leaves the stored category scores unchanged' do
    store = Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionStore.new
    store.update_category_score(:prediction_calibration, 0.25)
    saved = store.snapshot
    arc = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::ArcEngine.new(agent_id: 'reader')
    measurements = { attachment_strength: 1.0, reciprocity_balance: 0.0, communication_consistency: 0.0 }
    with_settings(reflection:       { health_weights: { prediction_calibration: 0.5 } },
                  relationship_arc: { health_weights: { attachment_strength: 0.2 } }) do
      expect(store.cognitive_health).to eq(0.7)
      expect(arc.relationship_health(**measurements)).to be_within(1e-9).of(0.25)
    end
    expect(store.cognitive_health).to eq(0.813)
    expect(arc.relationship_health(**measurements)).to eq(0.4)
    expect(store.snapshot).to eq(saved)
  end

  it 'changes the strength of a lone signal while preserving direction, other traits and saved observations' do
    original = Legion::Extensions::Agentic::Self::Personality::Helpers::TraitModel.new
    original.update(error_rate: 1.0, curiosity_intensity: 1.0)
    saved = original.snapshot
    expect(saved[:traits]).to include(conscientiousness: 0.49, openness: 0.51)
    with_settings(personality: { signal_weights: { error_rate: 0.2 } }) do
      adjusted = Legion::Extensions::Agentic::Self::Personality::Helpers::TraitModel.new
      adjusted.update(error_rate: 1.0, curiosity_intensity: 1.0)
      expect(adjusted.trait(:conscientiousness)).to be_within(1e-9).of(0.495)
      expect(adjusted.traits.except(:conscientiousness)).to eq(original.traits.except(:conscientiousness))
      adjusted.restore(snapshot: saved)
      expect(adjusted.snapshot).to eq(saved)
      adjusted.update(error_rate: 1.0)
      expect(adjusted.trait(:conscientiousness)).to be_within(1e-9).of(0.4851)
      expect(adjusted.snapshot[:history].first).to eq(saved[:history].first)
    end
    expect(original.snapshot).to eq(saved)
  end

  it 'scales a positive partner weight independently from the other partner measurements' do
    signals = { partner_engagement_frequency: 1.0, partner_direct_address_ratio: 1.0 }
    baseline = Legion::Extensions::Agentic::Self::Personality::Helpers::TraitModel.new
    baseline.apply_partner_signals(**signals)
    expect(baseline.traits).to include(extraversion: 0.51, agreeableness: 0.51)
    with_settings(personality: { partner_weights: { partner_engagement_frequency: 0.1 } }) do
      adjusted = Legion::Extensions::Agentic::Self::Personality::Helpers::TraitModel.new
      adjusted.apply_partner_signals(**signals)
      expect(adjusted.trait(:extraversion)).to be_within(1e-9).of(0.505)
      expect(adjusted.traits.except(:extraversion)).to eq(baseline.traits.except(:extraversion))
      expect(adjusted.observation_count).to eq(0)
    end
  end

  it 'uses the native root helper and resolves partial overrides without changing the caller or sibling extensions' do
    expect(described_class.method(:settings).owner).to be(Legion::Settings::Helper)
    configured = { personality: { signal_weights: { novel_domains: 0.25 } } }
    extensions = { agentic: { self: configured, competence: { initial: 0.9 } }, self: { competence: { initial: 0.7 } } }
    Legion::Settings.with_overlay(extensions: extensions) do
      expect(described_class.settings[:competence]).to include(initial: 0.5, calibration_alpha: 0.1)
      weights = described_class.settings[:personality][:signal_weights]
      expect(weights).to include(novel_domains: 0.25, curiosity_intensity: 0.3)
      with_settings(personality: { signal_weights: { novel_domains: 0.9 } }) do
        expect(described_class.settings[:personality][:signal_weights][:novel_domains]).to eq(0.9)
      end
      expect(weights[:novel_domains]).to eq(0.25)
      expect(configured).to eq(personality: { signal_weights: { novel_domains: 0.25 } })
    end
    expect(described_class.settings[:personality][:signal_weights][:novel_domains]).to eq(0.4)
  end

  it 'defaults session reflection enhancement on and preserves configuration and call opt-outs' do
    reflection = session.instance_variable_get(:@reflection)
    allow(reflection).to receive(:reflect).and_return(reflections_generated: 0)

    session.reflect(tick_results: tick)
    expect(reflection).to have_received(:reflect).with(tick_results: a_hash_including(:prediction_engine), enhance: true).once

    with_settings(reflection: { enhance: false }) { session.reflect(tick_results: tick) }
    session.reflect(tick_results: tick, enhance: false)
    expect(reflection).to have_received(:reflect).with(tick_results: a_hash_including(:prediction_engine), enhance: false).twice
  end

  it 'honors profile changes from nested clients in parallel without sharing settings' do
    profiles = [0.25, 0.75].map do |initial|
      Thread.new do
        with_settings(competence: { initial: initial }, personality: { trait_alpha: 0.0 }) do
          profile = Legion::Extensions::Agentic::Self::SelfModel::Client.new
          result = profile.add_self_capability(name: 'verify')
          client = Legion::Extensions::Agentic::Self.session(agent_id: 'agent', identity: 'reader')
          client.observe_tick(tick_results: tick)
          [result[:competence], client.personality_profile[:traits][:openness]]
        end
      end
    end
    expect(profiles.map(&:value)).to eq([[0.25, 0.5], [0.75, 0.5]])
    expect(described_class.settings[:competence][:initial]).to eq(0.5)
  end

  it 'registers standalone defaults once, respects preloaded values and replays the defaults on reload' do
    Dir.mktmpdir do |dir|
      program = <<~RUBY
        require 'legion/settings'
        file = File.join(Dir.pwd, 'test.json')
        File.write(file, Legion::JSON.dump({ extensions: { agentic: { self: { competence: { initial: 0.4 } }, sibling: { enabled: false } } } }))
        Legion::Settings.load(config_file: file)
        require 'legion/extensions/agentic/self/session'
        subject = Legion::Extensions::Agentic::Self
        abort unless subject.method_competence(outcomes: [{ method: 'verify', success: true }])['verify'][:competence] == 0.46
        abort unless Legion::Settings[:extensions][:agentic][:sibling][:enabled] == false
        capability = Legion::Extensions::Agentic::Self::SelfModel::Helpers::Capability.new(id: 'test', name: 'test', competence: 0.6)
        abort unless capability.competence_label == :moderate
        profile = { competence: { initial: 0.7, confidence_thresholds: { high: 0.55 } }, personality: { default_trait_value: 0.0 } }
        File.write(file, Legion::JSON.dump({ extensions: { agentic: { self: profile } } }))
        Legion::Settings.reload!
        abort unless subject.method_competence(outcomes: [{ method: 'verify', success: true }])['verify'][:competence] == 0.73
        abort unless subject.settings[:identity][:observation_alpha] == 0.1
        abort unless capability.competence_label == :high
        abort unless subject.session(agent_id: 'agent', identity: 'reader').personality_profile[:traits][:openness].zero?
      RUBY
      _, error, status = Open3.capture3({ 'LEGION_DNS_BOOTSTRAP' => 'false', 'HOME' => dir }, RbConfig.ruby, '-e', program, chdir: dir)
      expect(status).to be_success, error
    end
  end

  it 'loads each nested client in a fresh process before host discovery' do
    dialogue = <<~RUBY
      client = Legion::Extensions::Agentic::Self::SelfTalk::Client.new
      voice = client.register_voice(name: 'Reviewer', voice_type: :critic)
      dialogue = client.start_dialogue(topic: 'Read the report')
      result = client.generate_voice_turn(dialogue_id: dialogue[:dialogue][:id], voice_id: voice[:voice][:id])
      result[:source] == :mechanical && !Legion::LLM.started?
    RUBY
    checks = {
      'agency'                   => 'Legion::Extensions::Agentic::Self::Agency::Client.new.agency_stats[:success] == true',
      'anchor'                   => 'Legion::Extensions::Agentic::Self::Anchor::Client.new.create_anchor(anchor_type: :belief, ' \
                                    'domain: :test, content: "synthetic")[:success] == true',
      'anosognosia'              => 'Legion::Extensions::Agentic::Self::Anosognosia::Client.new.register_deficit(domain: :test, ' \
                                    'deficit_type: :knowledge, severity: 0.5)[:registered] == true',
      'architecture'             => 'Legion::Extensions::Agentic::Self::Architecture::Client.new.register_architecture_subsyste' \
                                    'm(name: :synthetic, subsystem_type: :cognition)[:status] == :registered',
      'default_mode_network'     => 'Legion::Extensions::Agentic::Self::DefaultModeNetwork::Client.new.generate_idle_thought[:success] == true',
      'fingerprint'              => 'Legion::Extensions::Agentic::Self::Fingerprint::Client.new.record_observation(category: :a' \
                                    'ccuracy, value: 0.5)[:status] == :recorded',
      'metacognitive_monitoring' => 'Legion::Extensions::Agentic::Self::MetacognitiveMonitoring::Client.new.record_judgment(typ' \
                                    'e: :confidence_rating, domain: :test)[:success] == true',
      'narrative_arc'            => 'Legion::Extensions::Agentic::Self::NarrativeArc::Client.new.create_arc(title: "synthetic")[:success] == true',
      'narrative_identity'       => 'Legion::Extensions::Agentic::Self::NarrativeIdentity::Client.new.record_episode(content: "' \
                                    'synthetic", episode_type: :discovery, emotional_valence: 0.0, significance: 0.5, domain: :' \
                                    'test)[:success] == true',
      'narrative_self'           => 'Legion::Extensions::Agentic::Self::NarrativeSelf::Client.new.record_narrative_self_episode' \
                                    '(description: "synthetic")[:success] == true',
      'relationship_arc'         => 'Legion::Extensions::Agentic::Self::RelationshipArc::Client.new.arc_stats(agent_id: "synthetic")[:milestone_count].zero?',
      'identity'                 => 'Legion::Extensions::Agentic::Self::Identity::Client.new.identity_status[:maturity] == :nascent',
      'metacognition'            => 'Legion::Extensions::Agentic::Self::Metacognition::Client.new.introspect[:cognitive][:status] == :no_tick_data',
      'personality'              => 'Legion::Extensions::Agentic::Self::Personality::Client.new.personality_profile[:traits][:openness] == 0.5',
      'self_model'               => 'Legion::Extensions::Agentic::Self::SelfModel::Client.new.add_self_knowledge(name: "test")[:state] == :ignorant',
      'reflection'               => 'Legion::Extensions::Agentic::Self::Reflection::Client.new.reflect(tick_results: {})[:cognitive_health] == 1.0',
      'self_talk'                => "begin\n#{dialogue}\nend"
    }
    Dir.mktmpdir do |dir|
      checks.each do |component, check|
        env = { 'LEGION_DNS_BOOTSTRAP' => 'false', 'HOME' => dir }
        program = "require 'legion/extensions/agentic/self/#{component}/client'\nabort unless #{check}"
        _, error, status = Open3.capture3(env, RbConfig.ruby, '-e', program, chdir: dir)
        expect(status).to be_success, "#{component} failed: #{error}"
      end
    end
  end

  it 'applies zero priors only to new traits and fingerprints and keeps the stored samples intact' do
    original = session.snapshot
    with_settings(personality: { default_trait_value: 0.0, compatibility_thresholds: { highly_compatible: 0.95 } },
                  identity:    { initial_mean: 0.0, initial_variance: 0.0, empty_entropy: 0.0 }) do
      profile = Legion::Extensions::Agentic::Self::Personality::Client.new
      expect(profile.personality_profile).to include(dominant: nil, traits: include(openness: 0.0))
      expect(profile.personality_compatibility(other_profile: { openness: 0.5 })).to include(compatibility: 0.9, interpretation: :compatible)
      profile.update_personality(tick_results: { curiosity: { intensity: 1.0 } })
      expect(profile.personality_profile[:dominant]).to eq(:openness)
      fingerprint = Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint.new(local_persistence: false)
      expect(fingerprint.model[:decision_patterns]).to include(mean: 0.0, variance: 0.0)
      expect(fingerprint.current_entropy).to eq(0.0)
      expect(session.snapshot).to eq(original)
      expect(session.personality_profile[:dominant]).to be_nil
    end
    expect(session.personality_profile[:traits][:openness]).to eq(0.5)
  end

  it 'uses current confidence and calibration bands without retraining capabilities' do
    model = Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel.new
    skill = model.add_capability(name: 'review', competence: 0.6)
    skill.record_attempt(predicted_success: 0.8, actual_success: false)
    expect(skill.to_h).to include(competence: 0.54, state: :competent, competence_label: :moderate)
    expect(model.calibration_report[:label]).to eq(:good)
    with_settings(competence: { confidence_thresholds: { high: 0.52 }, calibration_thresholds: { excellent: 0.09 }, expert_at: 0.53 }) do
      expect(skill.to_h).to include(competence: 0.54, attempts: 1, state: :expert, competence_label: :high)
      expect(model.strengths).to eq([skill])
      expect(model.calibration_report[:label]).to eq(:excellent)
    end
    expect(skill.state).to eq(:competent)
    expect(model.strengths).to be_empty
    with_settings(competence: { confidence_thresholds: { low: 0.55, moderate: 0.6 } }) do
      expect(model.weaknesses).to eq([skill])
    end
  end

  it 'limits knowledge domains and reevaluates stored evidence under live profile thresholds' do
    model = Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel.new
    client = Legion::Extensions::Agentic::Self::SelfModel::Client.new(model: model)
    with_settings(competence: { max_knowledge_domains: 1, initial_depth: 0.6, initial_breadth: 0.4 }) do
      expect(client.add_self_knowledge(name: 'testing')).to include(depth: 0.6, breadth: 0.4, state: :familiar)
      expect(client.add_self_knowledge(name: 'overflow')).to include(success: false, reason: :limit_reached)
    end
    domain = model.knowledge_domains.values.first
    with_settings(competence: { max_knowledge_domains: 0, knowledge_thresholds: { familiar: 0.65 }, knowledge_gap_threshold: 0.7,
                                confidence_thresholds: { moderate: 0.55 } }) do
      expect(domain.to_h).to include(state: :aware, knowledge_label: :low, confidence: 0.5)
      expect(model.knows_about?('testing')).to be(false)
      expect(model.knowledge_gaps).to eq([domain])
      expect(Legion::Extensions::Agentic::Self::SelfModel::Client.new.add_self_knowledge(name: 'disabled')[:success]).to be(false)
    end
    expect(domain.to_h).to include(state: :familiar, knowledge_label: :moderate)
    expect(model.knows_about?('testing')).to be(true)
    expect(model.knowledge_gaps).to be_empty
  end

  it 'applies snapshot retention, expiry, health and drive limits on live metacognition clients' do
    client = Legion::Extensions::Agentic::Self::Metacognition::Client.new
    data = { post_tick_reflection: { cognitive_health: 0.45 }, action_selection: { intentions: [{ drive: :help }, { drive: :learn }] } }
    with_settings(metacognition: { max_snapshots: 2, snapshot_ttl: 0, active_drive_limit: 1, history_limit: 1, health_trend_limit: 1,
                                   initial_health_score: 0.45, health_thresholds: { fair: 0.5 } }) do
      3.times { client.introspect(tick_results: data) }
      expect(client.snapshot_store.size).to eq(2)
      expect(client.snapshot_store.history.size).to eq(1)
      expect(client.snapshot_store).to be_stale
      expect(client.health_trend[:trend].size).to eq(1)
      expect(client.snapshot_store.latest[:cognitive][:active_drives]).to eq([:help])
      expect(Legion::Extensions::Agentic::Self::Metacognition::Helpers::SelfModel.health_label(0.45)).to eq(:degraded)
      registry = Object.new.extend(Legion::Extensions::Agentic::Self::Metacognition::Runners::Registry)
      registry.register_extension(name: 'example', module_name: 'Example')
      expect(registry.degraded_extensions[:extensions]).to include(a_hash_including(health_score: 0.45))
      expect(registry.degraded_extensions(threshold: 0.0)[:count]).to eq(0)
    end
    expect(client.snapshot_store).not_to be_stale
    expect(client.health_trend[:trend].size).to eq(2)
    with_settings(metacognition: { max_snapshots: 0 }) do
      client.introspect(tick_results: data)
      expect(client.snapshot_store.size).to eq(0)
    end
  end

  it 'uses live severity thresholds, unmeasured category scores and reflection output limits' do
    client = Legion::Extensions::Agentic::Self::Reflection::Client.new
    with_settings(reflection: { initial_category_score: 0.0, recent_limit: 0, severity_weights: { significant: 0.0 },
                                drop_thresholds: { critical: 0.95 } }) do
      expect(client.cognitive_health[:health]).to eq(0.0)
      result = client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } }, enhance: false)
      expect(result[:new_reflections].first[:severity]).to eq(:significant)
      expect(Legion::Extensions::Agentic::Self::Reflection::Helpers::ReflectionFactory.severity_weight(:significant)).to eq(0.0)
      expect(client.recent_reflections[:reflections]).to be_empty
      expect(client.recent_reflections(limit: 1)[:reflections].size).to eq(1)
    end
    expect(client.recent_reflections[:reflections].size).to eq(1)
    expect(client.cognitive_health[:category_scores]).to include(prediction_calibration: 0.1, memory_health: 1.0)
  end

  it 'requires both the configured milestone count and bond stage and never demotes an existing chapter' do
    arc = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::ArcEngine.new(agent_id: 'reader')
    arc.add_milestone(type: :first_interaction, description: 'test', significance: 0.1)
    with_settings(relationship_arc: { developing_at: 1, chapter_stages: { developing: 'established' },
                                       health_baselines: { reciprocity_balance: 0.0 } }) do
      arc.update_chapter!(bond_stage: :forming)
      expect(arc.current_chapter).to eq(:formative)
      arc.update_chapter!(bond_stage: :established)
      expect(arc.current_chapter).to eq(:developing)
      expect(arc.relationship_health).to be_within(1e-9).of(0.15)
    end
    arc.update_chapter!(bond_stage: :forming)
    expect(arc.current_chapter).to eq(:developing)
    expect(arc.relationship_health).to be_within(1e-9).of(0.3)
  end

  it 'rejects malformed sections, nonfinite values, weakened evidence requirements and oversized capacities' do
    invalid = {
      initiative:       [nil, false, { max_needs: 33 }, { max_history: 129 }, { max_support: 65 }, { max_options: 17 },
                         { min_inferred_support: 1 }, { min_explicit_support: 0 }, { min_explicit_support: 3, max_support: 2 },
                         { clarification_weight: Float::NAN }],
      competence:       [{ initial: 0.01 }, { ceiling: 1.1 }, { max_methods: 101 }, { max_history: 201 }, { calibration_alpha: 0 },
                         { developing_at: 0.5 }, { underconfidence: 0.1 }, { confidence_thresholds: { low: 0.6 } },
                         { max_knowledge_domains: -1 }, { knowledge_thresholds: { aware: 0.9 } }, { calibration_thresholds: { fair: 1.0 } }],
      metacognition:    [{ snapshot_ttl: -1 }, { active_drive_limit: -1 }, { health_thresholds: { fair: 0.8 } }],
      tick_metrics:     [{ mesh_scale: 0 }, { novelty_scale: '10' }, { empathy_scale: -1 }, { conflict_scale: 0.5 }],
      identity:         [{ observation_alpha: 1.1 }, { minimum_sigma: 0 }, { low_entropy: 0.8 }, { max_history: 201 }, { trend_window: 1 },
                         { deviation_scale: Float::INFINITY }, { established_at: 1 }, { initial_variance: -0.1 }],
      personality:      [{ max_history: 201 }, { partner_weights: false }, { signal_weights: { private_text: 1.0 } }, { trend_window: 4 },
                         { high_threshold: 0.35 }, { stability_scale: Float::NAN }, { default_trait_value: 1.5 }],
      reflection:       [{ enhance: nil }, { enhance: 'true' }, { metric_window_size: 21 }, { max_reflections: 101 },
                         { trend_samples: 0 }, { curiosity_resolution_high: 0.1 }, { health_weights: { cognitive_load: -1 } },
                         { emotion_flatness: 0.8 }, { mode_oscillation: 0 }],
      relationship_arc: [{ max_milestones: 201 }, { developing_at: 10 },  { health_weights: { attachment_strength: 2 } },
                         { chapter_stages: { developing: 'unknown' } }, { chapter_stages: { established: :initial } }]
    }
    invalid.each do |section, examples|
      examples.each do |settings|
        with_settings(section => settings) do
          expect do
            Legion::Extensions::Agentic::Self::Helpers::Validation.public_send(:"#{section}!", values: described_class.settings[section])
          end.to raise_error(ArgumentError)
        end
      end
    end
  end

  it 'never updates either component of a tick when its configuration is invalid' do
    original = session.snapshot
    [{ tick_metrics: { novelty_scale: 0 } }, { identity: { minimum_sigma: 0 } }, { personality: { partner_signal_threshold: -1 } }].each do |invalid|
      with_settings(**invalid) do
        expect { session.observe_tick(tick_results: tick, observations: sample) }.to raise_error(ArgumentError)
        expect(session.snapshot).to eq(original)
      end
    end

    zero = described_class.settings[:reflection][:health_weights].transform_values { 0.0 }
    with_settings(reflection: { health_weights: zero }) do
      expect { session.reflect(tick_results: tick) }.to raise_error(ArgumentError)
      expect(session.snapshot).to eq(original)
    end
  end

  it 'limits recent method evidence without discarding later attempts for a retained method' do
    outcomes = [{ method: 'old', success: true }, { method: 'verify', success: true },
                { method: 'other', success: true }, { method: 'verify', success: false }]
    with_settings(competence: { max_history: 3, max_methods: 1, initial: 0.4, calibration_alpha: 0.5 }) do
      scores = Legion::Extensions::Agentic::Self.method_competence(outcomes: outcomes, max_methods: 5)
      expect(scores).to eq('verify' => { competence: 0.35, attempts: 2, successes: 1 })
    end
    expect(Legion::Extensions::Agentic::Self.method_competence(outcomes: outcomes).keys).to eq(%w[old verify other])
  end

  it 'limits the live model histories and method count under the same profile as replay' do
    model = Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel.new
    skill = model.add_capability(name: 'verify')
    with_settings(competence: { max_history: 2, max_methods: 1 }) do
      expect(model.add_capability(name: 'another')).to be_nil
      4.times do
        model.predict_success(capability_id: skill.id)
        model.record_outcome(capability_id: skill.id, predicted: 0.5, actual: true)
      end
    end
    expect(model.history.size).to eq(2)
    expect(model.predictions.size).to eq(2)
    expect(skill.attempts).to eq(4)
  end

  it 'uses fractional budget utilization for integer elapsed times' do
    result = session.reflect(tick_results: { elapsed: 95, budget: 100 })
    expect(result[:new_reflections]).to include(a_hash_including(category: :cognitive_load))
    expect(session.cognitive_health[:category_scores][:cognitive_load]).to be_within(0.00001).of(0.05)
  end

  it 'recalibrates an existing capability without accepting malformed outcomes or partial changes' do
    skill = Legion::Extensions::Agentic::Self::SelfModel::Helpers::Capability.new(id: 'a', name: 'verify')
    with_settings(competence: { calibration_alpha: 1.0, floor: 0.25, ceiling: 0.75, expert_at: 0.7 }) do
      skill.record_attempt(predicted_success: 0.25, actual_success: true)
      expect(skill.to_h).to include(competence: 0.75, attempts: 1, successes: 1, state: :expert, calibration_error: -0.75)
      skill.record_attempt(predicted_success: 0.75, actual_success: false)
      expect(skill.competence).to eq(0.25)
    end
    before = skill.to_h
    with_settings(competence: { floor: 0.7 }) do
      expect { skill.record_attempt(predicted_success: false, actual_success: true) }.to raise_error(ArgumentError)
    end
    expect(skill.to_h).to eq(before)
  end

  it 'uses configured scales and fixed signal directions only for completed measurements of this owner' do
    with_settings(tick_metrics: { novelty_scale: 5, mesh_scale: 4, empathy_scale: 2, conflict_scale: 2 },
                  personality:  { trait_alpha: 1.0, formation_threshold: 1, signal_weights: { curiosity_intensity: 0.0 } }) do
      measured = tick.merge(mesh_interface: { message_count: 2 }, empathy: { model_count: 1 }, conflict: { active_count: 2 })
      profile = session.observe_tick(tick_results: measured)[:personality]
      expect(profile).to include(formed: true, observations: 1)
      expect(profile[:traits]).to include(openness: 1.0, conscientiousness: 0.5, extraversion: 0.5, agreeableness: 0.0)
      expect(session.observe_tick(tick_results: { curiosity: { intensity: 0.5, status: :failed } })).to include(updated: false)
    end

    with_settings(tick_metrics: { partner_message_minimum: 2 }, personality: { partner_signal_threshold: 0.7 }) do
      partner = { agent_id: 'reader', message_count: 1, direct_address_ratio: 0.6 }
      other = { agent_id: 'someone-else', message_count: 4, direct_address_ratio: 1.0 }
      expect(session.observe_tick(tick_results: { social: { partners: [partner, other] } })).to include(updated: false)
    end
  end

  it 'uses the same live entropy cutoff for classification and range without changing the identity schema' do
    session.observe_tick(tick_results: {}, observations: sample)
    observation = { communication_cadence: 0.6 }
    expect(session.check_entropy(observations: observation)).to include(classification: :normal, in_range: true)
    with_settings(identity: { high_entropy: 0.3, observation_alpha: 0.5, developing_at: 2 }) do
      expect(session.check_entropy(observations: observation)).to include(classification: :high_entropy, in_range: false)
      session.observe_tick(tick_results: {}, observations: observation)
      expect(session.identity_status).to include(maturity: :developing)
      expect(session.identity_status.dig(:model, :communication_cadence, :mean)).to be_within(1e-9).of(0.45)
    end
    expect(session.snapshot[:identity][:format]).to eq(2)
  end

  it 'uses current monitor thresholds and relative health weights without retaining raw inputs' do
    weights = described_class.settings[:reflection][:health_weights].transform_values { 0.0 }
    weights[:prediction_calibration] = 0.5
    with_settings(reflection: { prediction_confidence_low: 0.2, health_weights: weights }) do
      result = session.reflect(tick_results: tick.merge(private_text: 'not a measurement'))
      expect(result).to include(reflections_generated: 0, cognitive_health: 0.25)
      expect(json_dump(session.snapshot)).not_to include('not a measurement')
    end
    expect(session.reflect(tick_results: tick)[:reflections_generated]).to eq(1)
  end

  it 'restores a previously valid snapshot under tighter limits and trims each history on its next write' do
    4.times do
      session.observe_tick(tick_results: tick, observations: sample)
      session.check_entropy(observations: sample)
      session.reflect(tick_results: tick)
    end
    saved = session.snapshot
    with_settings(identity: { max_history: 2 }, personality: { max_history: 2 }, reflection: { max_reflections: 2, metric_window_size: 2 }) do
      restored = Legion::Extensions::Agentic::Self.session(agent_id: 'local-agent', identity: 'reader')
      expect(restored.restore(snapshot: saved)).to be(true)
      expect(restored.snapshot).to eq(saved)
      restored.observe_tick(tick_results: tick, observations: sample)
      restored.check_entropy(observations: sample)
      restored.reflect(tick_results: tick)
      updated = restored.snapshot
      expect(updated.dig(:identity, :entropy_history).size).to eq(2)
      expect(updated.dig(:personality, :history).size).to eq(2)
      expect(updated.dig(:reflection, :entries).size).to eq(2)
      expect(updated.dig(:reflection, :metric_history).size).to eq(2)
      expect(updated.dig(:reflection, :total_generated)).to eq(5)
      expect { restored.restore(snapshot: saved.merge(scope: 'foreign')) }.to raise_error(Legion::Extensions::Agentic::Self::InvalidSnapshot)
      expect(restored.snapshot).to eq(updated)
    end
  end

  it 'preserves chapter stage requirements while changing milestone counts and relative health weights' do
    engine = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::ArcEngine.new(agent_id: 'reader')
    with_settings(relationship_arc: { developing_at: 1, max_milestones: 2, health_weights: { attachment_strength: 0.0 } }) do
      3.times { engine.add_milestone(type: :first_interaction, description: 'scoped', significance: 0.5) }
      expect(engine.milestones.size).to eq(2)
      engine.update_chapter!(bond_stage: :initial)
      expect(engine.current_chapter).to eq(:formative)
      engine.update_chapter!(bond_stage: :forming)
      expect(engine.current_chapter).to eq(:developing)
      expect(engine.relationship_health(attachment_strength: 1.0, reciprocity_balance: 0.2, communication_consistency: 0.6)).to be_within(1e-9).of(0.4)
    end
  end
end
