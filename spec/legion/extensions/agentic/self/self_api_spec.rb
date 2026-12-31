# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self do
  describe 'local runner and actor boundaries' do
    let(:runner_surfaces) do
      {
        Legion::Extensions::Agentic::Self::Agency::Runners::Agency                                   => %i[
          record_mastery record_vicarious record_persuasion record_physiological update_agency check_efficacy
          should_attempt? strongest_domains weakest_domains agency_stats
        ],
        Legion::Extensions::Agentic::Self::Anchor::Runners::CognitiveAnchor                          => %i[
          create_anchor create_chain apply_bias list_anchors anchor_status
        ],
        Legion::Extensions::Agentic::Self::Anosognosia::Runners::Anosognosia                         => %i[
          register_deficit acknowledge_deficit reveal_blind_spot awareness_score awareness_gap blind_spots
          calibration_report decay_awareness anosognosia_status
        ],
        Legion::Extensions::Agentic::Self::Architecture::Runners::CognitiveArchitecture              => %i[
          register_architecture_subsystem create_architecture_connection activate_architecture_subsystem
          degrade_architecture_subsystem subsystem_status_report bottleneck_report architecture_health_report
          architecture_graph_report downstream_subsystems update_cognitive_architecture
          cognitive_architecture_stats
        ],
        Legion::Extensions::Agentic::Self::DefaultModeNetwork::Runners::DefaultModeNetwork           => %i[
          register_external_stimulus generate_idle_thought trigger_self_reflection trigger_social_replay
          trigger_spontaneous_plan trigger_wandering salient_thoughts dmn_mode_status update_dmn dmn_stats
        ],
        Legion::Extensions::Agentic::Self::Fingerprint::Runners::CognitiveFingerprint                => %i[
          record_observation verify_identity anomaly_check trait_profile strongest_traits weakest_traits
          identity_confidence fingerprint_hash fingerprint_report fingerprint_status erase_partner!
        ],
        Legion::Extensions::Agentic::Self::Identity::Runners::Entra                                  => %i[
          validate_worker_identity sync_owner transfer_ownership check_orphans resolve_governance_roles
          refresh_access_token rotate_client_secret credential_refresh_cycle
        ],
        Legion::Extensions::Agentic::Self::Identity::Runners::Identity                               => %i[
          observe_behavior observe_all check_entropy identity_status identity_maturity
        ],
        Legion::Extensions::Agentic::Self::Metacognition::Runners::Metacognition                     => %i[
          introspect self_narrative explain_subsystem architecture_overview health_trend architecture_changes
          metacognition_stats
        ],
        Legion::Extensions::Agentic::Self::Metacognition::Runners::Registry                          => %i[
          register_extension deregister_extension list_extensions extension_status update_extension
          category_distribution degraded_extensions seed_from_constants
        ],
        Legion::Extensions::Agentic::Self::MetacognitiveMonitoring::Runners::MetacognitiveMonitoring => %i[
          record_judgment resolve_judgment feeling_of_knowing judgment_of_learning detect_overconfidence
          detect_underconfidence calibration_report monitoring_report average_effort calibration_curve
        ],
        Legion::Extensions::Agentic::Self::NarrativeArc::Runners::Narrative                          => %i[
          create_arc add_beat get_arc active_arcs completed_arcs most_dramatic_arc arc_report
        ],
        Legion::Extensions::Agentic::Self::NarrativeIdentity::Runners::NarrativeIdentity             => %i[
          record_episode assign_episode_to_chapter create_chapter close_chapter add_theme link_theme
          reinforce_theme narrative_coherence identity_summary life_story most_defining_episodes prominent_themes
          current_chapter decay_themes narrative_report
        ],
        Legion::Extensions::Agentic::Self::NarrativeSelf::Runners::NarrativeSelf                     => %i[
          record_narrative_self_episode recent_episodes significant_episodes episodes_by_type create_thread
          strongest_threads timeline self_summary update_narrative_self narrative_self_stats
        ],
        Legion::Extensions::Agentic::Self::Personality::Runners::Personality                         => %i[
          update_personality personality_profile describe_personality trait_detail personality_compatibility
          personality_stats
        ],
        Legion::Extensions::Agentic::Self::Reflection::Runners::Reflection                           => %i[
          reflect reflect_on_dream cognitive_health recent_reflections reflections_by_category adapt
          reflection_stats
        ],
        Legion::Extensions::Agentic::Self::RelationshipArc::Runners::RelationshipArc                 => %i[
          record_milestone update_arc arc_stats
        ],
        Legion::Extensions::Agentic::Self::SelfModel::Runners::SelfModel                             => %i[
          add_self_capability add_self_knowledge predict_own_success record_self_outcome self_introspection
          self_strengths self_weaknesses self_blind_spots self_calibration_report self_model_stats
        ],
        Legion::Extensions::Agentic::Self::SelfTalk::Runners::SelfTalk                               => %i[
          register_voice start_dialogue add_turn conclude_dialogue generate_voice_turn deadlock_dialogue
          amplify_voice dampen_voice dialogue_report self_talk_status decay_voices
        ]
      }
    end

    it 'keeps only the reviewed business operations in native runner discovery' do
      expect(described_class.remote_invocable?).to be(false)
      expect(described_class.mcp_tools?).to be(false)
      runner_surfaces.each do |runner, functions|
        expect(runner.public_instance_methods(false)).to match_array(functions)
        expect(runner.private_instance_methods(false)).to be_empty
      end
    end

    it 'has public repo-owned helpers and catch-alls for keyword APIs' do
      owners = ObjectSpace.each_object(Module).select do |owner|
        owner.name == described_class.name || owner.name&.start_with?("#{described_class.name}::")
      end
      owners.sort_by(&:name).each do |owner|
        expect(owner.private_instance_methods(false) - [:initialize]).to be_empty
        [owner, owner.singleton_class].each do |scope|
          methods = scope.instance_methods(false) + scope.private_instance_methods(false)
          methods.uniq.each do |name|
            parameters = scope.instance_method(name).parameters.map(&:first)
            next unless parameters.intersect?(%i[key keyreq])

            expect(parameters).to include(:keyrest), "#{owner.name}##{name} must accept keyword context"
          end
        end
      end
    end

    it 'retains all five explicit local maintenance actors without fleet invocation' do
      timers = [Legion::Extensions::Agentic::Self::DefaultModeNetwork::Actor::Idle,
                Legion::Extensions::Agentic::Self::Identity::Actor::CredentialRefresh,
                Legion::Extensions::Agentic::Self::Identity::Actor::OrphanCheck,
                Legion::Extensions::Agentic::Self::NarrativeIdentity::Actor::NarrativeDecay,
                Legion::Extensions::Agentic::Self::SelfTalk::Actor::VolumeDecay]
      timers.each do |timer|
        actor = timer.allocate
        expect(actor.remote_invocable?).to be(false)
        expect(actor.use_runner?).to be(false)
        expect(actor.check_subtask?).to be(false)
        expect(actor.generate_task?).to be(false)
        expect(actor.runner_class.public_instance_methods).to include(actor.runner_function.to_sym)
      end
    end
  end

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
