# frozen_string_literal: true

RSpec.describe Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer do
  describe '.available?' do
    context 'when Legion::LLM is not defined' do
      it 'returns false' do
        hide_const('Legion::LLM')
        expect(described_class.available?).to be false
      end
    end

    context 'when Legion::LLM is defined but not started' do
      it 'returns false' do
        llm_double = double('Legion::LLM', started?: false)
        stub_const('Legion::LLM', llm_double)
        expect(described_class.available?).to be false
      end
    end

    context 'when Legion::LLM is started' do
      it 'returns true' do
        llm_double = double('Legion::LLM', started?: true)
        stub_const('Legion::LLM', llm_double)
        expect(described_class.available?).to be true
      end
    end

    context 'when Legion::LLM raises an error' do
      it 'returns false' do
        llm_double = double('Legion::LLM')
        allow(llm_double).to receive(:started?).and_raise(IOError)
        expect(described_class).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :self_talk_available)
        stub_const('Legion::LLM', llm_double)
        expect(described_class.available?).to be false
      end
    end
  end

  it 'does not swallow errors in the chat contract' do
    stub_const('Legion::LLM', Module.new)
    stub_const('Legion::LLM::LLMError', Class.new(StandardError))
    allow(Legion::LLM).to receive(:started?).and_return(true)
    allow(Legion::LLM).to receive(:chat).and_raise(NoMethodError, 'wrong signature')
    expect { described_class.generate_turn(voice_type: :critic, topic: 'test', prior_turns: []) }.to raise_error(NoMethodError)
  end

  describe '.generate_turn' do
    let(:prior_turns) do
      [
        { voice_name: 'Analyst', voice_id: 'uuid-1', position: :support,  content: 'The data supports this.' },
        { voice_name: 'Critic',  voice_id: 'uuid-2', position: :oppose,   content: 'There are serious risks.' }
      ]
    end

    context 'when LLM returns a valid formatted response' do
      it 'returns content and position hash' do
        response_double = double('response', message: { content: "POSITION: oppose\nCONTENT: The risks outweigh the benefits here." })
        llm_double = double('Legion::LLM', started?: true)
        expect(llm_double).to receive(:chat).once.with(hash_including(
                                                         message: a_kind_of(String), system: described_class::SYSTEM_PROMPT, debate: false, tools: [],
                                                         tool_choice: { mode: :none }, caller: hash_including(mode: :self_talk, phase: 'self_talk')
                                                       )).and_return(response_double)
        stub_const('Legion::LLM', llm_double)

        result = described_class.generate_turn(
          voice_type:  :critic,
          topic:       'Should we proceed with the plan?',
          prior_turns: prior_turns
        )

        expect(result).to be_a(Hash)
        expect(result[:content]).to eq('The risks outweigh the benefits here.')
        expect(result[:position]).to eq(:oppose)
      end
    end

    context 'when LLM returns a support position' do
      it 'parses support correctly' do
        response_double = double('response', message: { content: "POSITION: support\nCONTENT: I think we should go forward." })
        llm_double = double('Legion::LLM', started?: true)
        expect(llm_double).to receive(:chat).once.with(hash_including(
                                                         message: a_kind_of(String), system: described_class::SYSTEM_PROMPT, debate: false, tools: [],
                                                         tool_choice: { mode: :none }, caller: hash_including(mode: :self_talk, phase: 'self_talk')
                                                       )).and_return(response_double)
        stub_const('Legion::LLM', llm_double)

        result = described_class.generate_turn(
          voice_type:  :encourager,
          topic:       'Should we proceed?',
          prior_turns: []
        )

        expect(result[:position]).to eq(:support)
      end
    end

    context 'when LLM returns unparseable response' do
      it 'returns nil' do
        response_double = double('response', message: { content: 'This is not formatted correctly.' })
        llm_double = double('Legion::LLM', started?: true)
        expect(llm_double).to receive(:chat).once.with(hash_including(
                                                         message: a_kind_of(String), system: described_class::SYSTEM_PROMPT, debate: false, tools: [],
                                                         tool_choice: { mode: :none }, caller: hash_including(mode: :self_talk, phase: 'self_talk')
                                                       )).and_return(response_double)
        stub_const('Legion::LLM', llm_double)

        result = described_class.generate_turn(
          voice_type:  :analyst,
          topic:       'test',
          prior_turns: []
        )

        expect(result).to be_nil
      end
    end

    context 'when LLM returns nil' do
      it 'returns nil' do
        llm_double = double('Legion::LLM', started?: true)
        expect(llm_double).to receive(:chat).once.with(hash_including(
                                                         message: a_kind_of(String), system: described_class::SYSTEM_PROMPT, debate: false, tools: [],
                                                         tool_choice: { mode: :none }, caller: hash_including(mode: :self_talk, phase: 'self_talk')
                                                       )).and_return(nil)
        stub_const('Legion::LLM', llm_double)

        result = described_class.generate_turn(voice_type: :analyst, topic: 'test', prior_turns: [])
        expect(result).to be_nil
      end
    end

    context 'when an error occurs' do
      it 'returns nil and logs a warning' do
        stub_const('Legion::LLM', Module.new)
        stub_const('Legion::LLM::LLMError', Class.new(StandardError))
        allow(Legion::LLM).to receive(:started?).and_return(true)
        allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'timeout')
        expect(described_class).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :generate_turn)
        result = described_class.generate_turn(voice_type: :critic, topic: 'test', prior_turns: [])
        expect(result).to be_nil
      end
    end
  end

  describe '.summarize_dialogue' do
    let(:turns) do
      [
        { voice_name: 'Analyst', voice_id: 'uuid-1', position: :support,  content: 'Evidence is strong.' },
        { voice_name: 'Critic',  voice_id: 'uuid-2', position: :oppose,   content: 'Too risky.' },
        { voice_name: 'Pragmatist', voice_id: 'uuid-3', position: :clarify, content: 'Let us scope this down.' }
      ]
    end

    context 'when LLM returns a valid formatted response' do
      it 'returns summary and recommendation hash' do
        response_double = double('response', message: { content: "RECOMMENDATION: abstain\nSUMMARY: The dialogue was split. A smaller scope was suggested." })
        llm_double = double('Legion::LLM', started?: true)
        expect(llm_double).to receive(:chat).once.with(hash_including(
                                                         message: a_kind_of(String), system: described_class::SYSTEM_PROMPT, debate: false, tools: [],
                                                         tool_choice: { mode: :none }, caller: hash_including(mode: :self_talk, phase: 'self_talk')
                                                       )).and_return(response_double)
        stub_const('Legion::LLM', llm_double)

        result = described_class.summarize_dialogue(topic: 'Should we proceed?', turns: turns)

        expect(result).to be_a(Hash)
        expect(result[:recommendation]).to eq(:abstain)
        expect(result[:summary]).to include('smaller scope')
      end
    end

    context 'when LLM returns a support recommendation' do
      it 'parses support correctly' do
        response_double = double('response', message: { content: "RECOMMENDATION: support\nSUMMARY: The group agreed to move forward." })
        llm_double = double('Legion::LLM', started?: true)
        expect(llm_double).to receive(:chat).once.with(hash_including(
                                                         message: a_kind_of(String), system: described_class::SYSTEM_PROMPT, debate: false, tools: [],
                                                         tool_choice: { mode: :none }, caller: hash_including(mode: :self_talk, phase: 'self_talk')
                                                       )).and_return(response_double)
        stub_const('Legion::LLM', llm_double)

        result = described_class.summarize_dialogue(topic: 'test', turns: [])
        expect(result[:recommendation]).to eq(:support)
      end
    end

    context 'when LLM returns unparseable response' do
      it 'returns nil' do
        response_double = double('response', message: { content: 'No clear structure here.' })
        llm_double = double('Legion::LLM', started?: true)
        expect(llm_double).to receive(:chat).once.with(hash_including(
                                                         message: a_kind_of(String), system: described_class::SYSTEM_PROMPT, debate: false, tools: [],
                                                         tool_choice: { mode: :none }, caller: hash_including(mode: :self_talk, phase: 'self_talk')
                                                       )).and_return(response_double)
        stub_const('Legion::LLM', llm_double)

        result = described_class.summarize_dialogue(topic: 'test', turns: [])
        expect(result).to be_nil
      end
    end

    context 'when an error occurs' do
      it 'returns nil and logs a warning' do
        stub_const('Legion::LLM', Module.new)
        stub_const('Legion::LLM::LLMError', Class.new(StandardError))
        allow(Legion::LLM).to receive(:started?).and_return(true)
        allow(Legion::LLM).to receive(:chat).and_raise(IOError, 'network error')
        expect(described_class).to receive(:handle_exception).with(an_instance_of(IOError), level: :warn, operation: :summarize_dialogue)
        result = described_class.summarize_dialogue(topic: 'test', turns: [])
        expect(result).to be_nil
      end
    end
  end
end
