# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer do
  let(:turns) do
    [
      { voice_name: 'Analyst', voice_id: 'uuid-1', position: :support, content: 'The evidence supports this.' },
      { voice_name: 'Critic', voice_id: 'uuid-2', position: :oppose, content: 'The risk is high.' }
    ]
  end

  def reply(content:, **)
    Legion::LLM::Inference::Response.build(
      request_id: 'request', conversation_id: 'dialogue', message: { role: :assistant, content: content }, stop: { reason: :end_turn }
    )
  end

  before do
    allow(Legion::LLM).to receive(:started?).and_return(true)
  end

  it 'reports dialogue size and the rejected parse without presenting a malformed summary as a completed decision' do
    events = []
    markers = []
    allow(described_class.log).to receive(:debug) { |&block| events << block.call }
    expect(described_class.log).to(receive(:unknown).once.ordered { |line| markers << line })
    expect(Legion::LLM).to receive(:chat).once.ordered do |message:, system:, **|
      expect(markers).to eq(["action=gaia_llm_call source=lex-agentic-self operation=summarize_dialogue api=chat input_bytes=#{message.bytesize} " \
                             "system_bytes=#{system.bytesize} turns=2"])
      reply(content: 'missing fields')
    end
    expect(described_class.summarize_dialogue(topic: 'Approach', turns: turns)).to be_nil
    expect(events).to include(a_string_including('action=summarize_dialogue accepted=false', 'elapsed_ms='))
    expect(events.join).not_to include('action=gaia_llm_call')
  end

  it 'rejects a fully formatted but incomplete turn or recommendation' do
    answer = reply(content: "POSITION: support\nCONTENT: Proceed.\nRECOMMENDATION: support\nSUMMARY: Proceed.")
    tool = Legion::Extensions::Llm::Canonical::ToolCall.build(name: 'check', source: :client, status: :pending)
    rejected = [:error, :max_tokens, :content_filter, :tool_use, :pause_turn, nil].map { |reason| answer.with(stop: { reason: reason }) }
    rejected << answer.with(tools: [tool]) << answer.with(message: answer.message.merge(role: :tool))
    rejected.each do |response|
      allow(Legion::LLM).to receive(:chat).and_return(response)
      expect(described_class.generate_turn(voice_type: :analyst, topic: 'Release', prior_turns: [])).to be_nil
      expect(described_class.summarize_dialogue(topic: 'Release', turns: turns)).to be_nil
    end
  end

  describe '.available?' do
    it 'retains native helper interfaces and reports the actual service status' do
      expect(described_class.method(:llm_connected?).owner).to be(Legion::LLM::Helper)
      expect(described_class.method(:llm_chat).owner).to be(Legion::LLM::Helper)
      expect(described_class.available?).to be(true)
    end

    it 'skips both requests while the service is offline' do
      allow(Legion::LLM).to receive(:started?).and_return(false)
      expect(described_class.log).not_to receive(:unknown)
      expect(Legion::LLM).not_to receive(:chat)
      expect(described_class.available?).to be(false)
      expect(described_class.generate_turn(voice_type: :critic, topic: 'Release', prior_turns: [])).to be_nil
      expect(described_class.summarize_dialogue(topic: 'Release', turns: turns)).to be_nil
    end

    it 'propagates failures while checking service readiness' do
      allow(Legion::LLM).to receive(:started?).and_raise(IOError, 'status failed')
      expect { described_class.available? }.to raise_error(IOError, 'status failed')
    end
  end

  describe '.generate_turn' do
    it 'marks one actual voice request with its message size and turn count before calling chat' do
      markers = []
      expect(described_class.log).to(receive(:unknown).once.ordered { |line| markers << line })
      expect(Legion::LLM).to receive(:chat).once.ordered do |message:, system:, **|
        expect(markers).to eq(["action=gaia_llm_call source=lex-agentic-self operation=generate_turn api=chat input_bytes=#{message.bytesize} " \
                               "system_bytes=#{system.bytesize} prior_turns=2"])
        reply(content: "POSITION: support\nCONTENT: Proceed.")
      end
      expect(described_class.generate_turn(voice_type: :critic, topic: '選択', prior_turns: turns)).to eq(position: :support, content: 'Proceed.')
    end

    it 'reads the completed assistant message from one attributed request' do
      response = reply(content: "POSITION: oppose\nCONTENT: The risks outweigh the benefits here.")
      client = "lex-agentic-self/#{Legion::Extensions::Agentic::Self::VERSION}"
      expect(Legion::LLM).to receive(:chat).once.with(hash_including(
                                                        message: a_string_including('Release', 'critic', 'The evidence supports this.', 'The risk is high.'),
                                                        system: described_class::SYSTEM_PROMPT, debate: false, tools: [], tool_choice: { mode: :none },
                                                        caller: hash_including(extension: 'lex-agentic-self', mode: :self_talk, phase: 'self_talk',
                                                                               operation: :generate_turn, class: described_class.name,
                                                                               client: client, user_agent: client,
                                                                               requested_by: { type: :service, identity: 'gaia:mind', credential: :internal })
                                                      )).and_return(response)

      result = described_class.generate_turn(voice_type: :critic, topic: 'Release', prior_turns: turns, system: 'override', tools: ['override'])
      expect(result).to eq(position: :oppose, content: 'The risks outweigh the benefits here.')
    end

    it 'accepts a support position on the first turn' do
      answer = reply(content: "POSITION: support\nCONTENT: Proceed.").with(stop: { reason: :stop_sequence })
      allow(Legion::LLM).to receive(:chat).and_return(answer)
      result = described_class.generate_turn(voice_type: :encourager, topic: 'Release', prior_turns: [])
      expect(result).to eq(position: :support, content: 'Proceed.')
    end

    it 'leaves missing, blank and unparseable answers to the dialogue engine' do
      allow(Legion::LLM).to receive(:chat).and_return(nil, reply(content: nil), reply(content: ' '), reply(content: 'No position.'))
      4.times { expect(described_class.generate_turn(voice_type: :analyst, topic: 'Release', prior_turns: [])).to be_nil }
    end

    it 'propagates the original provider failure' do
      error = Legion::LLM::ProviderError.new('unavailable')
      allow(Legion::LLM).to receive(:chat).and_raise(error)
      expect { described_class.generate_turn(voice_type: :critic, topic: 'Release', prior_turns: []) }
        .to(raise_error { |raised| expect(raised).to equal(error) })
    end

    it 'surfaces a broken chat contract' do
      allow(Legion::LLM).to receive(:chat).and_raise(NoMethodError, 'wrong signature')
      expect { described_class.generate_turn(voice_type: :critic, topic: 'Release', prior_turns: []) }.to raise_error(NoMethodError, 'wrong signature')
    end
  end

  describe '.summarize_dialogue' do
    it 'reads a recommendation and summary from one completed response' do
      response = reply(content: "RECOMMENDATION: abstain\nSUMMARY: The dialogue was split. A smaller scope was suggested.")
      expect(Legion::LLM).to receive(:chat).once.with(hash_including(
                                                        message: a_string_including('Release', 'Analyst', 'Critic'), system: described_class::SYSTEM_PROMPT,
                                                        debate: false, tools: [], tool_choice: { mode: :none },
                                                        caller: hash_including(mode: :self_talk, phase: 'self_talk', operation: :summarize_dialogue)
                                                      )).and_return(response)
      expect(described_class.summarize_dialogue(topic: 'Release', turns: turns))
        .to eq(recommendation: :abstain, summary: 'The dialogue was split. A smaller scope was suggested.')
    end

    it 'accepts a support recommendation' do
      allow(Legion::LLM).to receive(:chat).and_return(reply(content: "RECOMMENDATION: support\nSUMMARY: Proceed."))
      expect(described_class.summarize_dialogue(topic: 'Release', turns: [])).to eq(recommendation: :support, summary: 'Proceed.')
    end

    it 'returns nil when the response has no usable summary' do
      allow(Legion::LLM).to receive(:chat).and_return(reply(content: 'No clear structure here.'), reply(content: nil))
      2.times { expect(described_class.summarize_dialogue(topic: 'Release', turns: [])).to be_nil }
    end

    it 'propagates request errors' do
      allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'network error')
      expect { described_class.summarize_dialogue(topic: 'Release', turns: []) }.to raise_error(IOError, 'network error')
    end
  end
end
