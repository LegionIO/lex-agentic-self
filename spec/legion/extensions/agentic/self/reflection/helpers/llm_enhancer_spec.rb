# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer do
  def reply(content:, **)
    Legion::LLM::Inference::Response.build(
      request_id: 'request', conversation_id: 'reflection', message: { role: :assistant, content: content }, stop: { reason: :end_turn }
    )
  end

  describe 'native one-shot request boundary' do
    it 'preserves all five controlled requests through the real request builder before executor dispatch' do
      talk = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer
      responses = [
        reply(content: 'A synthetic observation.'),
        reply(content: 'EMOTION: A synthetic observation.'),
        reply(content: 'REFLECTION: A synthetic reflection.'),
        reply(content: "POSITION: support\nCONTENT: A synthetic turn."),
        reply(content: "RECOMMENDATION: abstain\nSUMMARY: A synthetic summary.")
      ]
      requests = []
      allow(Legion::LLM).to receive(:started?).and_return(true)
      expect(Legion::LLM).not_to receive(:start)
      expect(Legion::LLM::Inference::Executor).to receive(:new).exactly(5).times.and_wrap_original do |original, request|
        executor = original.call(request)
        expect(executor.request).to equal(request)
        expect(executor.native_dispatch_tools).to include(:legion_list_special_tools)
        expect(executor).to receive(:call).once.and_return(responses.fetch(requests.size))
        requests << request
        executor
      end

      # Native routing admission uses a disposable configured model. Execution
      # is intercepted on the actual executor before routing or provider work.
      Legion::Settings.with_overlay(llm: { default_model: 'synthetic-local-model' }) do
        expect(described_class.enhance(prompt: 'Reflect')).to eq('A synthetic observation.')
        expect(described_class.enhance_reflection(monitors_data: [], health_scores: {}))
          .to eq(observations: { emotional_stability: 'A synthetic observation.' })
        expect(described_class.reflect_on_dream(dream_results: { evidence: { questions: ['What changed?'] } }))
          .to eq(reflection: 'A synthetic reflection.')
        expect(talk.generate_turn(voice_type: :analyst, topic: 'Review', prior_turns: []))
          .to eq(content: 'A synthetic turn.', position: :support)
        expect(talk.summarize_dialogue(topic: 'Review', turns: []))
          .to eq(recommendation: :abstain, summary: 'A synthetic summary.')
      end

      expected = [
        [described_class::SYSTEM_PROMPT, :reflection, 'reflection'],
        [described_class::SYSTEM_PROMPT, :reflection, 'reflection'],
        [described_class::DREAM_PROMPT, :reflection, 'dream_reflection'],
        [talk::SYSTEM_PROMPT, :self_talk, 'self_talk'],
        [talk::SYSTEM_PROMPT, :self_talk, 'self_talk']
      ]
      requests.zip(expected).each do |request, (system, mode, phase)|
        expect(request).to be_a(Legion::LLM::Inference::Request)
        expect(request.messages.size).to eq(1)
        expect(request.messages.first).to be_a(Legion::Extensions::Llm::Canonical::Message)
        expect(request.messages.first.role).to eq(:user)
        expect(request.system).to eq(system)
        expect(request.tools).to eq([])
        expect(request.tool_choice).to eq(mode: :auto)
        expect(request.extra).to include(debate: false)
        expect(request.caller).to include(
          extension: 'lex-agentic-self', mode: mode, phase: phase,
          requested_by: { type: :service, identity: 'gaia:mind', credential: :internal }
        )
        expect(request.caller[:client]).to eq("lex-agentic-self/#{Legion::Extensions::Agentic::Self::VERSION}")
        expect(request.caller[:user_agent]).to eq(request.caller[:client])
      end
    end
  end

  describe 'completed response validation' do
    before { allow(Legion::LLM).to receive(:started?).and_return(true) }

    it 'counts only admitted dream evidence and reports actual request and response sizes' do
      details = []
      allow(described_class.log).to receive(:debug) { |&block| details << block.call }
      data = { questions: ['What changed?', nil], observations: ['説明'] }
      prompt = json_dump({ questions: ['What changed?'], observations: ['説明'] })
      text = 'REFLECTION: A changed observation'
      marker = "action=gaia_llm_call source=lex-agentic-self operation=reflect_on_dream api=chat input_bytes=#{prompt.bytesize} " \
               "system_bytes=#{Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer::DREAM_PROMPT.bytesize} admitted=2"
      expect(described_class.log).to receive(:unknown).with(marker).once.ordered
      expect(Legion::LLM).to receive(:chat).with(hash_including(message: prompt)).once.ordered.and_return(reply(content: text))
      expect(described_class.reflect_on_dream(dream_results: { evidence: data })).to eq(reflection: 'A changed observation')
      expect(details).to include(a_string_including('action=dream_evidence', 'questions', 'observations', 'inputs=3 admitted=2'))
      expect(details.join).not_to include('action=gaia_llm_call')
      expect(details).to include(a_string_matching(/status=completed response_bytes=#{text.bytesize} elapsed_ms=\d+/))
      expect(details.join).not_to include(data[:questions].first)
    end

    it 'distinguishes missing evidence from a rejected partial answer' do
      events = []
      allow(described_class.log).to receive(:debug) { |&block| events << block.call }
      allow(described_class.log).to receive(:warn) { |&block| events << block.call }
      expect(Legion::LLM).to receive(:chat).once.and_return(reply(content: 'unfinished').with(stop: { reason: :max_tokens }))
      expect(described_class.reflect_on_dream(dream_results: {})).to be_nil
      expect(described_class.reflect_on_dream(dream_results: { evidence: { questions: ['Check this'] } })).to be_nil
      expect(events).to include(a_string_including('status=skipped reason=no_evidence'), a_string_including('status=rejected reason=no_completed_text'))
    end

    it 'accepts a completed stop sequence and keeps multilingual text intact' do
      answer = reply(content: '  ¿Qué cambió?  ').with(stop: { reason: :stop_sequence })
      expect(Legion::LLM).to receive(:chat).once.and_return(answer)
      expect(described_class.enhance(prompt: 'Reflect')).to eq('¿Qué cambió?')
    end

    it 'rejects plausible observations and dream reflections without a successful terminal reason' do
      answer = reply(content: "PREDICTION: An observation.\nREFLECTION: An explanation.")
      [:error, :max_tokens, :content_filter, :tool_use, :pause_turn, :unknown, nil].each do |reason|
        allow(Legion::LLM).to receive(:chat).and_return(answer.with(stop: { reason: reason }))
        expect(described_class.enhance(prompt: 'Reflect')).to be_nil
        expect(described_class.enhance_reflection(monitors_data: [], health_scores: {})).to be_nil
        expect(described_class.reflect_on_dream(dream_results: { evidence: { questions: ['What changed?'] } })).to be_nil
      end
    end

    it 'rejects malformed, non-assistant and pending client-tool envelopes before parsing text' do
      answer = reply(content: 'A plausible observation.')
      tool = Legion::Extensions::Llm::Canonical::ToolCall.build(name: 'check', source: :client, status: :pending)
      invalid = "\xFF".dup.force_encoding(Encoding::UTF_8)
      [
        double(message: answer.message, stop: answer.stop, tools: []), answer.with(stop: {}), answer.with(stop: nil),
        answer.with(message: nil), answer.with(message: answer.message.merge(role: :user)), answer.with(tools: [tool]),
        reply(content: invalid), reply(content: '  '), reply(content: ['A fragment.'])
      ].each do |response|
        allow(Legion::LLM).to receive(:chat).and_return(response)
        expect(described_class.enhance(prompt: 'Reflect')).to be_nil
      end
    end

    it 'accepts a completed registered tool round once and keeps its result out of reflection text' do
      tool = Legion::Extensions::Llm::Canonical::ToolCall.build(
        name: 'lookup', source: :registry, status: :success, result: 'REFLECTION: Tool data is not a human report.'
      )
      allow(Legion::LLM).to receive(:started?).and_return(true)
      expect(Legion::LLM).to receive(:chat).once.and_return(
        reply(content: 'REFLECTION: Final observation.').with(tools: [tool])
      )
      result = described_class.reflect_on_dream(dream_results: { evidence: { observations: ['A question remains.'] } })
      expect(result).to eq(reflection: 'Final observation.')
    end
  end

  describe '.enhance' do
    it 'counts a failed chat once before the provider raises and measures bytes without logging the message' do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      prompt = 'Réfléchir à ceci'
      marker = "action=gaia_llm_call source=lex-agentic-self operation=enhance api=chat input_bytes=#{prompt.bytesize} " \
               "system_bytes=#{Legion::Extensions::Agentic::Self::Reflection::Helpers::LlmEnhancer::SYSTEM_PROMPT.bytesize}"
      expect(described_class.log).to receive(:unknown).with(marker).once.ordered
      expect(Legion::LLM).to receive(:chat).with(hash_including(message: prompt)).once.ordered.and_raise(IOError, 'provider failed')
      expect { described_class.enhance(prompt: prompt) }.to raise_error(IOError, 'provider failed')
    end

    it 'rejects a missing one-shot message without logging a provider attempt' do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      expect(described_class.log).not_to receive(:unknown)
      expect(Legion::LLM).not_to receive(:chat)
      expect { described_class.enhance(prompt: nil) }.to raise_error(ArgumentError)
    end

    it 'uses the normal one-shot chat request and reads the completed message' do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      response = reply(content: 'reflected')
      expect(Legion::LLM).to receive(:chat).once.with(hash_including(
                                                        message: 'reflect on this', system: described_class::SYSTEM_PROMPT, debate: false,
                                                        caller: hash_including(phase: 'reflection', class: described_class.name,
                                                                               client: "lex-agentic-self/#{Legion::Extensions::Agentic::Self::VERSION}",
                                                                               requested_by: hash_including(type: :service, credential: :internal))
                                                      )).and_return(response)

      expect(described_class.enhance(prompt: 'reflect on this')).to eq('reflected')
    end

    it 'returns nil when not available' do
      allow(Legion::LLM).to receive(:started?).and_return(false)
      expect(described_class.log).not_to receive(:unknown)
      expect(Legion::LLM).not_to receive(:chat)
      expect(described_class.enhance(prompt: 'hello')).to be_nil
      expect(described_class.enhance_reflection(monitors_data: [], health_scores: {})).to be_nil
      expect(described_class.reflect_on_dream(dream_results: { evidence: { observations: ['A valid observation.'] } })).to be_nil
    end

    it 'propagates invalid requests without trying another call' do
      expect(Legion::LLM).to receive(:chat).once.and_raise(Legion::LLM::Errors::InvalidRequest, 'invalid prompt')
      allow(Legion::LLM).to receive(:started?).and_return(true)
      expect { described_class.enhance(prompt: 'reflect') }.to raise_error(Legion::LLM::Errors::InvalidRequest, 'invalid prompt')
    end

    it 'accepts extra context but never forwards caller-supplied request options' do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      expect(Legion::LLM).to receive(:chat).once do |**request|
        expect(request).not_to have_key(:unexpected)
        expect(request).to include(message: 'hello', system: described_class::SYSTEM_PROMPT)
        expect(request).not_to have_key(:tools)
        expect(request).not_to have_key(:tool_choice)
        nil
      end
      expect(described_class.enhance(prompt: 'hello', unexpected: true, system: 'override', tools: ['side effect'])).to be_nil
    end
  end

  describe '.available?' do
    it 'checks the native service without starting it' do
      expect(Legion::LLM).not_to receive(:start)
      expect(described_class.available?).to be(false)
    end

    it 'returns true when the service has started' do
      allow(Legion::LLM).to receive(:started?).and_return(true)
      expect(described_class.available?).to be(true)
    end

    it 'surfaces a programming error in the availability check' do
      allow(Legion::LLM).to receive(:started?).and_raise(NoMethodError, 'bad integration')
      expect { described_class.available? }.to raise_error(NoMethodError, 'bad integration')
    end
  end

  describe '.enhance_reflection' do
    let(:fake_response) do
      reply(content: <<~TEXT)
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

    it 'reports one post-tick chat with the actual message size and monitor counts before dispatch' do
      markers = []
      expect(described_class.log).to(receive(:unknown).once.ordered { |line| markers << line })
      expect(Legion::LLM).to receive(:chat).once.ordered do |message:, system:, **|
        expect(markers).to eq(["action=gaia_llm_call source=lex-agentic-self operation=enhance_reflection api=chat input_bytes=#{message.bytesize} " \
                               "system_bytes=#{system.bytesize} monitors=2 health_scores=7"])
        fake_response
      end
      expect(described_class.enhance_reflection(monitors_data: monitors_data, health_scores: health_scores)).to have_key(:observations)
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
      before { allow(Legion::LLM).to receive(:chat).and_return(reply(content: nil)) }

      it 'returns nil' do
        result = described_class.enhance_reflection(
          monitors_data: monitors_data,
          health_scores: health_scores
        )
        expect(result).to be_nil
      end
    end

    it 'propagates the original post-tick request failure' do
      error = Legion::LLM::ProviderError.new('request failed')
      allow(Legion::LLM).to receive(:chat).and_raise(error)
      expect { described_class.enhance_reflection(monitors_data: monitors_data, health_scores: health_scores) }
        .to(raise_error { |raised| expect(raised).to equal(error) })
    end
  end

  describe '.reflect_on_dream' do
    let(:fake_response) do
      reply(content: <<~TEXT)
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
      allow(Legion::LLM).to receive(:started?).and_return(true)
      allow(Legion::LLM).to receive(:chat).and_return(fake_response)
    end

    it 'keeps programming errors visible' do
      allow(Legion::LLM).to receive(:chat).and_raise(NoMethodError, 'unexpected request contract')
      expect { described_class.reflect_on_dream(dream_results: dream_results) }.to raise_error(NoMethodError)
    end

    it 'sends only supplied evidence in a separate data message' do
      expect(Legion::LLM).to receive(:chat).with(hash_including(
                                                   message: json_dump(dream_results[:evidence]), system: a_string_including('open question')
                                                 )).and_return(fake_response)
      described_class.reflect_on_dream(dream_results: dream_results)
    end

    it 'does not reflect on numbers, raw traces or arbitrary keys' do
      expect(described_class.log).not_to receive(:unknown)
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
      before { allow(Legion::LLM).to receive(:chat).and_return(reply(content: nil)) }

      it 'returns nil' do
        result = described_class.reflect_on_dream(dream_results: dream_results)
        expect(result).to be_nil
      end
    end

    it 'propagates I/O errors from dream reflection' do
      allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'model error')
      expect { described_class.reflect_on_dream(dream_results: dream_results) }.to raise_error(IOError, 'model error')
    end
  end
end
