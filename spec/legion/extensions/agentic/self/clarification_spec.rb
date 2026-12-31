# frozen_string_literal: true

require 'legion/extensions/agentic/self/initiative'

RSpec.describe Legion::Extensions::Agentic::Self, '.choose_clarification' do
  around do |example|
    Legion::Settings.with_overlay(extensions: { coldstart: { enabled: true } }) { example.run }
  end

  let(:owner) { { agent_id: 'partner-agent', identity: 'a' * 64, generation: 'b' * 64 } }
  let(:imprint) { { observations_count: 1, active: true } }
  let(:hypothesis) do
    { agent_id: owner[:agent_id], identity: owner[:identity], scope: owner[:generation], id: 'c' * 64, kind: 'need', source: 'inferred',
      reason: 'needs_confirmation', supported: false, unresolved: true, relevance: 1.0, confidence: 0.85, evidence_ids: ['d' * 64] }
  end
  let(:reference) { hypothesis.merge(id: 'e' * 64, reason: 'reference_choice', source: 'explicit', supported: true) }

  def choose(candidates: [hypothesis], subject: owner, stage: imprint, **)
    described_class.choose_clarification(agent_id: subject[:agent_id], identity: subject[:identity], generation: subject[:generation],
                                         candidates: candidates, imprint: stage, **)
  end

  it 'selects just the fact whose approved reference can change the next decision' do
    options = [hypothesis, reference.merge(topic: 'Taller de instrumentos', value: 'sensitive example')]
    original = Legion::JSON.dump(options)
    expect(choose(candidates: options)).to eq(status: :selected, id: reference[:id])
    expect(choose(candidates: options.reverse)).to eq(status: :selected, id: reference[:id])
    expect(Legion::JSON.dump(options)).to eq(original)
    expect(choose(candidates: [reference.merge(supported: false), hypothesis])).to eq(status: :selected, id: hypothesis[:id])
    expect(choose(candidates: [reference.merge(kind: 'preference')])).to include(status: :abstained)
  end

  it 'uses uncertainty to break ties between open readings without promoting either to an actionable need' do
    conflict = hypothesis.merge(id: 'f' * 64, source: 'explicit', reason: 'conflicting_values')
    expect(choose(candidates: [conflict, hypothesis])).to eq(status: :selected, id: hypothesis[:id])
    Legion::Settings.with_overlay(extensions: { agentic: { self: { initiative: { clarification_weight: 0.0 } } } }) do
      expect(choose(candidates: [conflict, hypothesis])).to eq(status: :selected, id: conflict[:id])
    end
    expect(choose(candidates: [hypothesis.merge(relevance: 0.1), conflict])).to eq(status: :selected, id: conflict[:id])
    expect(choose(candidates: [reference.merge(source: 'inferred')])).to include(status: :abstained)
    expect(choose(candidates: [reference.merge(source: 'inferred', evidence_ids: ['1' * 64, '2' * 64])])).to include(status: :selected)
  end

  it 'requires the same verified person, agent, scope and independent evidence in every candidate' do
    [owner.merge(identity: '0' * 64), owner.merge(agent_id: 'another'), owner.merge(generation: '9' * 64)].each do |subject|
      expect(choose(subject: subject)).to include(status: :abstained)
    end
    expect(choose(subject: owner.merge(agent_id: 'anonymous'))).to include(reason: :invalid_scope)
    invalid = [
      { identity: nil }, { scope: nil }, { agent_id: nil }, { generation: '0' * 64 }, { id: 'plaintext' },
      { unresolved: false }, { supported: true }, { reason: 'act' }, { source: 'assistant' }, { kind: 'document' },
      { confidence: Float::INFINITY }, { confidence: 0.0 }, { relevance: 0 }, { relevance: Float::NAN },
      { evidence_ids: [] }, { evidence_ids: ['text'] }, { evidence_ids: ['a' * 64] * 2 }, { evidence_count: 2 }
    ]
    invalid.each { |row| expect(choose(candidates: [hypothesis.merge(row)])).to include(status: :abstained) }
    %i[withdrawn revoked dismissed declined resolved generated temporary stale quoted replayed sensitive incognito internal].each do |flag|
      expect(choose(candidates: [hypothesis.merge(flag => true)])).to include(status: :abstained)
    end
    expect(choose(candidates: [hypothesis, hypothesis.merge(withdrawn: true)])).to include(status: :abstained)
  end

  it 'requires an active imprint backed by accepted observations and the live Coldstart window' do
    [nil, {}, { active: true, observations_count: 0 }, { active: true, observations_count: -1 }, { active: false, observations_count: 1 }].each do |stage|
      expect(choose(stage: stage)).to include(reason: :inactive_imprint)
    end
    Legion::Settings.with_overlay(extensions: { coldstart: { imprint_entropy_baseline: 1, imprint_ramp_length: 1 } }) do
      expect(choose).to include(status: :selected)
      expect(choose(stage: { active: true, observations_count: 2, uncertainty: 1.0 })).to include(reason: :inactive_imprint)
    end
  end

  it 'respects live opt-outs and stricter capacity and support settings' do
    Legion::Settings.with_overlay(extensions: { coldstart: nil }) do
      Legion::Settings.with_overlay(extensions: { coldstart: {} }) do
        expect(Legion::Extensions::Coldstart.settings).not_to have_key(:enabled)
        expect(choose(enabled: true)).to include(reason: :disabled)
      end
    end
    [nil, false, 'true', 1].each do |enabled|
      Legion::Settings.with_overlay(extensions: { coldstart: { enabled: enabled } }) do
        expect(choose(enabled: true)).to include(reason: :disabled)
      end
    end
    Legion::Settings.with_overlay(extensions: { agentic: { self: { initiative: { clarifications_enabled: false } } } }) do
      expect(choose(clarifications_enabled: true)).to include(reason: :disabled)
    end
    Legion::Settings.with_overlay(extensions: { agentic: { self: { initiative: { clarifications_enabled: 'false' } } } }) do
      expect { choose }.to raise_error(ArgumentError, /clarifications_enabled/)
    end
    limits = { max_needs: 1, max_support: 2, min_explicit_support: 2 }
    Legion::Settings.with_overlay(extensions: { agentic: { self: { initiative: limits } } }) do
      expect(choose(candidates: [reference, hypothesis])).to include(reason: :invalid_input)
      expect(choose).to include(status: :abstained)
      expect(choose(candidates: [hypothesis.merge(evidence_ids: ['1' * 64, '2' * 64, '3' * 64])])).to include(status: :abstained)
    end
    expect(choose).to eq(status: :selected, id: hypothesis[:id])
  end
end
