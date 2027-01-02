# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Reflection::Runners::Reflection do
  let(:client) { Legion::Extensions::Agentic::Self::Reflection::Client.new }

  describe '#reflect' do
    it 'returns results with no tick data' do
      result = client.reflect(tick_results: {})
      expect(result[:reflections_generated]).to eq(0)
      expect(result[:cognitive_health]).to eq(1.0)
    end

    it 'generates reflections from problematic tick results' do
      result = client.reflect(tick_results: {
                                prediction_engine:    { confidence: 0.2 },
                                emotional_evaluation: { stability: 0.1 },
                                memory_consolidation: { pruned: 90, total: 100 }
                              })
      expect(result[:reflections_generated]).to be >= 2
      expect(result[:cognitive_health]).to be < 1.0
    end

    it 'accumulates metric history over multiple calls' do
      5.times { client.reflect(tick_results: { prediction_engine: { confidence: 0.9 } }) }
      5.times { client.reflect(tick_results: { prediction_engine: { confidence: 0.4 } }) }

      # Should detect trend
      result = client.reflect(tick_results: { prediction_engine: { confidence: 0.3 } })
      predictions = result[:new_reflections].select { |r| r[:category] == :prediction_calibration }
      expect(predictions).not_to be_empty
    end
  end

  describe '#cognitive_health' do
    it 'returns full health with no data' do
      result = client.cognitive_health
      expect(result[:health]).to eq(1.0)
    end

    it 'degrades with bad tick results' do
      client.reflect(tick_results: {
                       prediction_engine:    { confidence: 0.2 },
                       emotional_evaluation: { stability: 0.1 }
                     })
      result = client.cognitive_health
      expect(result[:health]).to be < 1.0
      expect(result[:category_scores][:prediction_calibration]).to eq(0.2)
    end

    it 'updates trust_drift from social cognition results' do
      client.reflect(tick_results: { social_cognition: { trust_drift: 0.4 } })

      result = client.cognitive_health

      expect(result[:category_scores][:trust_drift]).to eq(0.6)
      expect(result[:health]).to be < 1.0
    end

    it 'updates mode_patterns from tick mode transition counts' do
      client.reflect(tick_results: { tick_state: { mode_transitions: 5 } })

      result = client.cognitive_health

      expect(result[:category_scores][:mode_patterns]).to eq(0.0)
    end
  end

  describe '#recent_reflections' do
    it 'returns recent reflections' do
      client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      result = client.recent_reflections(limit: 5)
      expect(result[:reflections]).not_to be_empty
    end
  end

  describe '#reflections_by_category' do
    it 'filters by category' do
      client.reflect(tick_results: {
                       prediction_engine:    { confidence: 0.1 },
                       emotional_evaluation: { stability: 0.1 }
                     })
      result = client.reflections_by_category(category: :emotional_stability)
      result[:reflections].each do |r|
        expect(r[:category]).to eq(:emotional_stability)
      end
    end
  end

  describe '#adapt' do
    it 'marks a reflection as acted upon' do
      client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      reflections = client.recent_reflections[:reflections]
      id = reflections.first[:reflection_id]

      result = client.adapt(reflection_id: id)
      expect(result[:adapted]).to be true
    end

    it 'returns error for unknown id' do
      result = client.adapt(reflection_id: 'nonexistent')
      expect(result[:error]).to eq(:not_found)
    end
  end

  describe '#reflection_stats' do
    it 'returns comprehensive stats' do
      client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      stats = client.reflection_stats
      expect(stats[:total_generated]).to be >= 1
      expect(stats[:cognitive_health]).to be_a(Float)
      expect(stats[:severity_counts]).to be_a(Hash)
    end
  end

  describe '#reflect with LLM enhancement' do
    let(:llm_observation) { 'My prediction confidence is critically low at 10%, strongly correlated with declining memory health.' }
    let(:fake_response) do
      text = <<~TEXT
        EMOTION: Emotional state appears stable this tick.
        PREDICTION: #{llm_observation}
        MEMORY: Memory health is nominal.
        TRUST: Trust scores unchanged.
        CURIOSITY: Curiosity levels normal.
        IDENTITY: Identity entropy within bounds.
      TEXT
      Legion::LLM::Inference::Response.build(request_id: 'request', conversation_id: 'reflection', stop: { reason: :end_turn },
                                             message: { role: :assistant, content: text })
    end

    before do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      allow(Legion::LLM).to receive(:chat).and_return(fake_response)
    end

    it 'uses the setting default and permits an explicit false opt-out' do
      Legion::Settings.with_overlay(extensions: { agentic: { self: { reflection: { enhance: false } } } }) do
        expect(Legion::LLM).not_to receive(:chat)
        client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      end

      expect(Legion::LLM).not_to receive(:chat)
      client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } }, enhance: false)
    end

    it 'surfaces inference failures during post-tick reflection' do
      allow(Legion::LLM).to receive(:chat).and_raise(Legion::LLM::ProviderError, 'provider failed')
      expect { client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } }) }
        .to raise_error(Legion::LLM::ProviderError, 'provider failed')
    end

    it 'replaces mechanical observation text with LLM-generated text' do
      result = client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      prediction_reflection = result[:new_reflections].find { |r| r[:category] == :prediction_calibration }
      expect(prediction_reflection).not_to be_nil
      expect(prediction_reflection[:observation]).to include('critically low')
    end

    it 'does not change recommendation symbols when using LLM' do
      result = client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      prediction_reflection = result[:new_reflections].find { |r| r[:category] == :prediction_calibration }
      expect(prediction_reflection).not_to be_nil
      expect(prediction_reflection[:recommendation]).to eq(:increase_curiosity)
    end

    it 'leaves the measured observation intact after an error with usable-looking text' do
      expect(Legion::LLM).to receive(:chat).once.and_return(fake_response.with(stop: { reason: :error }))
      client.reflect(tick_results: { prediction_engine: { confidence: 0.1 } })
      record = client.recent_reflections[:reflections].find { |row| row[:category] == :prediction_calibration }
      expect(record[:observation]).not_to include(llm_observation)
      expect(record[:recommendation]).to eq(:increase_curiosity)
    end

    it 'falls back to mechanical observations when LLM returns nil' do
      allow(Legion::LLM).to receive(:chat).and_return(double(message: { content: nil }))

      result = client.reflect(tick_results: {
                                prediction_engine:    { confidence: 0.2 },
                                emotional_evaluation: { stability: 0.1 }
                              })
      expect(result[:reflections_generated]).to be >= 1
      # Mechanical observations still present (LLM returned nil)
      result[:new_reflections].each do |r|
        expect(r[:observation]).to be_a(String)
        expect(r[:observation]).not_to be_empty
      end
    end
  end

  describe '#reflect_on_dream' do
    context 'without LLM' do
      it 'uses mechanical fallback for empty dream results' do
        result = client.reflect_on_dream(dream_results: {})
        expect(result[:reflection]).to eq('Dream cycle completed.')
        expect(result[:source]).to eq(:mechanical)
      end

      it 'builds mechanical reflection from dream phase data' do
        result = client.reflect_on_dream(dream_results: {
                                           memory_audit:             { decayed: 3, unresolved_count: 2 },
                                           contradiction_resolution: { detected: 1, resolved: 1 },
                                           agenda_formation:         { agenda_items: 3 }
                                         })
        expect(result[:reflection]).to include('Memory audit')
        expect(result[:source]).to eq(:mechanical)
      end
    end

    it 'uses a single completed inference response for dream reflection' do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      completed = Legion::LLM::Inference::Response.build(request_id: 'request', conversation_id: 'dream', stop: { reason: :end_turn },
                                                         message: { role: :assistant, content: 'REFLECTION: I found the missing check.' })
      expect(Legion::LLM).to receive(:chat).once.with(hash_including(
                                                        message: a_string_including('missing check'), system: a_string_including('reflection'),
                                                        caller: hash_including(requested_by: hash_including(type: :service)), debate: false
                                                      )).and_return(completed)
      expect(client.reflect_on_dream(dream_results: { evidence: { questions: ['What is the missing check?'] } }))
        .to include(source: :llm, reflection: 'I found the missing check.')
    end

    context 'with LLM available' do
      let(:fake_response) do
        text = <<~TEXT
          REFLECTION: The dream cycle consolidated 3 traces and resolved a contradiction in the identity domain. I notice a strengthening of procedural memory pathways.
        TEXT
        Legion::LLM::Inference::Response.build(request_id: 'request', conversation_id: 'dream', stop: { reason: :stop_sequence },
                                               message: { role: :assistant, content: text })
      end

      before do
        allow(Legion::LLM).to receive(:started?).and_return(true)
        allow(Legion::LLM).to receive(:chat).and_return(fake_response)
      end

      it 'propagates a failed dream request to the caller' do
        allow(Legion::LLM).to receive(:chat).and_raise(Legion::LLM::Errors::InvalidRequest, 'invalid evidence')
        expect { client.reflect_on_dream(dream_results: { evidence: { questions: ['What changed?'] } }) }
          .to raise_error(Legion::LLM::Errors::InvalidRequest, 'invalid evidence')
      end

      it 'keeps the local question when the provider truncates a dream reflection' do
        expect(Legion::LLM).to receive(:chat).once.and_return(fake_response.with(stop: { reason: :max_tokens }))
        result = client.reflect_on_dream(dream_results: { evidence: { questions: ['What changed?'] } })
        expect(result).to eq(source: :mechanical, reflection: 'What changed?')
      end

      it 'keeps a scoped local reflection grounded without spending the narration request' do
        expect(Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer.log).not_to receive(:unknown)
        expect(Legion::LLM).not_to receive(:chat)
        evidence = { questions: ['Can we roll back?'], next_checks: ['Try the old reader.'] }
        result = client.reflect_on_dream(dream_results: { evidence: evidence }, enhance: false)
        expect(result).to include(source: :mechanical, reflection: 'Can we roll back? Try the old reader.',
                                  proposal: { field: :next_checks, index: 0 })
      end

      it 'references a screened check at its original position and skips unusable inputs without inference' do
        expect(Legion::LLM).not_to receive(:chat)
        evidence = { next_checks: [3, 'Check the label.'], questions: ['Which label changed?'] }
        result = client.reflect_on_dream(dream_results: { evidence: evidence }, enhance: false)
        expect(result[:proposal]).to eq(field: :next_checks, index: 1)
        Legion::Settings.with_overlay(extensions: { agentic: { self: { reflection: { dream_item_limit: 1 } } } }) do
          answer = client.reflect_on_dream(dream_results: { evidence: evidence }, enhance: false)
          expect(answer[:proposal]).to eq(field: :questions, index: 0)
        end
        [{ status: :failed }, { success: false }, { revoked: true }, { withdrawn: true }, { stale: true }].each do |flag|
          expect(client.reflect_on_dream(dream_results: { evidence: evidence }.merge(flag), enhance: false)).not_to have_key(:proposal)
        end
        data = { evidence: { observations: ['A general statement.'], questions: [false], next_checks: [3] } }
        expect(client.reflect_on_dream(dream_results: data, enhance: false)).not_to have_key(:proposal)
      end

      it 'uses LLM-generated reflection when available' do
        result = client.reflect_on_dream(dream_results: {
                                           evidence:                 { observations: ['Three traces share one migration conflict.'] },
                                           memory_audit:             { decayed: 3, unresolved_count: 2 },
                                           contradiction_resolution: { detected: 1, resolved: 1 }
                                         })
        expect(result[:reflection]).to include('consolidated 3 traces')
        expect(result[:source]).to eq(:llm)
        expect(result).not_to have_key(:proposal)
      end

      it 'falls back to mechanical when LLM returns nil' do
        allow(Legion::LLM).to receive(:chat).and_return(double(message: { content: nil }))

        result = client.reflect_on_dream(dream_results: {
                                           evidence:     { questions: ['What changed?'] },
                                           memory_audit: { decayed: 1, unresolved_count: 0 }
                                         })
        expect(result[:source]).to eq(:mechanical)
        expect(result[:reflection]).to be_a(String)
        expect(result[:reflection]).not_to be_empty
      end
    end
  end
end
