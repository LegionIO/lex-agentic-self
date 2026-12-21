# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer do
  let(:enhancer_mod) { described_class }

  describe '.enhance' do
    it 'uses the normal one-shot chat request and reads the completed message' do
      llm = Module.new
      stub_const('Legion::LLM', llm)
      allow(llm).to receive(:started?).and_return(true)
      response = Data.define(:message).new(message: { content: 'reflected' })
      expect(llm).to receive(:chat).once.with(hash_including(
                                                message: 'reflect on this', system: described_class::SYSTEM_PROMPT, tools: [],
                                                tool_choice: { mode: :none }, debate: false,
                                                caller: hash_including(phase: 'reflection', class: described_class.name,
                                                                       client: "lex-agentic-self/#{Legion::Extensions::Agentic::Self::VERSION}",
                                                                       requested_by: hash_including(type: :service, credential: :internal))
                                              )).and_return(response)

      expect(enhancer_mod.enhance(prompt: 'reflect on this')).to eq('reflected')
    end

    it 'returns nil when not available' do
      allow(enhancer_mod).to receive(:available?).and_return(false)
      expect(enhancer_mod.enhance(prompt: 'hello')).to be_nil
    end

    it 'accepts extra context but never forwards caller-supplied request options' do
      stub_const('Legion::LLM', Module.new)
      allow(Legion::LLM).to receive(:started?).and_return(true)
      expect(Legion::LLM).to receive(:chat).once do |**request|
        expect(request).not_to have_key(:unexpected)
        expect(request).to include(message: 'hello', system: described_class::SYSTEM_PROMPT, tools: [])
        nil
      end
      expect(enhancer_mod.enhance(prompt: 'hello', unexpected: true, system: 'override', tools: ['side effect'])).to be_nil
    end
  end

  describe '.available?' do
    context 'when Legion::LLM is not defined' do
      it 'returns a falsy value' do
        # Legion::LLM is not defined in the test environment
        expect(described_class.available?).to be_falsy
      end
    end

    context 'when Legion::LLM is defined but not started' do
      before do
        stub_const('Legion::LLM', double(respond_to?: true, started?: false))
      end

      it 'returns false' do
        expect(described_class.available?).to be false
      end
    end

    context 'when Legion::LLM is started' do
      before do
        stub_const('Legion::LLM', double(respond_to?: true, started?: true))
      end

      it 'returns true' do
        expect(described_class.available?).to be true
      end
    end

    it 'surfaces a programming error instead of reporting an unavailable provider' do
      llm = Module.new
      stub_const('Legion::LLM', llm)
      allow(llm).to receive(:started?).and_raise(NoMethodError, 'bad integration')
      expect { described_class.available? }.to raise_error(NoMethodError, 'bad integration')
    end
  end

  describe '.enhance_reflection' do
    let(:fake_response) do
      double(message: { content: <<~TEXT })
        EMOTION: My arousal is elevated at 0.7 while stability holds at 0.8, suggesting urgency without destabilization.
        PREDICTION: Confidence at 65% with a declining trend and 3 pending predictions signals I am losing ground in forward modeling.
        MEMORY: Memory health appears nominal with no concerning decay patterns detected this cycle.
        TRUST: Trust scores remain stable with no significant drift observed.
        CURIOSITY: Curiosity intensity is moderate; resolution rates suggest effective exploration.
        IDENTITY: Identity entropy is within expected bounds; no drift detected.
      TEXT
    end
    let(:monitors_data) do
      [
        {
          category:       :emotional_stability,
          observation:    'original',
          severity:       :notable,
          metrics:        { stability: 0.8 },
          recommendation: :no_action
        },
        {
          category:       :prediction_calibration,
          observation:    'original',
          severity:       :notable,
          metrics:        { confidence: 0.65 },
          recommendation: :increase_curiosity
        }
      ]
    end
    let(:health_scores) do
      {
        prediction_calibration:  0.65,
        curiosity_effectiveness: 0.8,
        emotional_stability:     0.8,
        trust_drift:             1.0,
        memory_health:           0.95,
        cognitive_load:          0.9,
        mode_patterns:           1.0
      }
    end

    before do
      stub_const('Legion::LLM', Module.new)
      stub_const('Legion::LLM::LLMError', Class.new(StandardError))
      allow(Legion::LLM).to receive(:started?).and_return(true)
      allow(Legion::LLM).to receive(:chat).and_return(fake_response)
    end

    it 'returns observations hash with at least some categories' do
      result = described_class.enhance_reflection(
        monitors_data: monitors_data,
        health_scores: health_scores
      )
      expect(result).to be_a(Hash)
      expect(result[:observations]).to be_a(Hash)
      expect(result[:observations]).not_to be_empty
    end

    it 'parses per-category observation text' do
      result = described_class.enhance_reflection(
        monitors_data: monitors_data,
        health_scores: health_scores
      )
      expect(result[:observations][:emotional_stability]).to include('arousal')
      expect(result[:observations][:prediction_calibration]).to include('Confidence')
    end

    context 'when LLM returns nil content' do
      before { allow(Legion::LLM).to receive(:chat).and_return(double(message: { content: nil })) }

      it 'returns nil' do
        result = described_class.enhance_reflection(
          monitors_data: monitors_data,
          health_scores: health_scores
        )
        expect(result).to be_nil
      end
    end

    context 'when LLM raises an error' do
      before { allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'LLM timeout') }

      it 'returns nil and logs a warning' do
        expect(described_class).to receive(:handle_exception)
          .with(an_instance_of(IOError), level: :warn, operation: 'reflection')
        result = described_class.enhance_reflection(
          monitors_data: monitors_data,
          health_scores: health_scores
        )
        expect(result).to be_nil
      end
    end
  end

  describe '.reflect_on_dream' do
    let(:fake_response) do
      double(message: { content: <<~TEXT })
        REFLECTION: The dream cycle surfaced 3 unresolved traces and resolved 1 contradiction. Memory consolidation is progressing normally with agenda items focused on identity coherence.
      TEXT
    end
    let(:dream_results) do
      {
        memory_audit:             { decayed: 5, pruned: 2, unresolved_count: 3 },
        contradiction_resolution: { detected: 2, resolved: 1 },
        agenda_formation:         { agenda_items: 4 },
        evidence:                 { questions: ['Which unresolved traces share a failed migration?'] }
      }
    end

    before do
      stub_const('Legion::LLM', Module.new)
      stub_const('Legion::LLM::LLMError', Class.new(StandardError))
      allow(Legion::LLM).to receive(:started?).and_return(true)
      allow(Legion::LLM).to receive(:chat).and_return(fake_response)
    end

    it 'keeps programming errors visible' do
      allow(Legion::LLM).to receive(:chat).and_raise(NoMethodError, 'unexpected request contract')
      expect { described_class.reflect_on_dream(dream_results: dream_results) }.to raise_error(NoMethodError)
    end

    it 'sends only supplied evidence in a separate data message' do
      expect(Legion::LLM).to receive(:chat).with(hash_including(
                                                   message: Legion::JSON.dump(dream_results[:evidence]), system: a_string_including('open question')
                                                 )).and_return(fake_response)
      described_class.reflect_on_dream(dream_results: dream_results)
    end

    it 'does not reflect on numbers, raw traces or arbitrary keys' do
      expect(Legion::LLM).not_to receive(:chat)
      data = dream_results.merge(evidence: { errors: ['internal'], questions: [3, '0.12'] })
      expect(described_class.reflect_on_dream(dream_results: data)).to be_nil
    end

    it 'returns a reflection string' do
      result = described_class.reflect_on_dream(dream_results: dream_results)
      expect(result).to be_a(Hash)
      expect(result[:reflection]).to be_a(String)
      expect(result[:reflection]).not_to be_empty
    end

    it 'includes dream cycle content in the reflection' do
      result = described_class.reflect_on_dream(dream_results: dream_results)
      expect(result[:reflection]).to include('unresolved traces')
    end

    context 'when LLM returns nil content' do
      before { allow(Legion::LLM).to receive(:chat).and_return(double(message: { content: nil })) }

      it 'returns nil' do
        result = described_class.reflect_on_dream(dream_results: dream_results)
        expect(result).to be_nil
      end
    end

    context 'when LLM raises an error' do
      before { allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'model error') }

      it 'returns nil and logs a warning' do
        expect(described_class).to receive(:handle_exception)
          .with(an_instance_of(IOError), level: :warn, operation: 'dream_reflection')
        result = described_class.reflect_on_dream(dream_results: dream_results)
        expect(result).to be_nil
      end
    end
  end
end
