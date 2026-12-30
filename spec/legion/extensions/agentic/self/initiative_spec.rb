# frozen_string_literal: true

require 'open3'
require 'legion/extensions/agentic/self/initiative'

RSpec.describe Legion::Extensions::Agentic::Self, '.choose_initiative' do
  let(:owner) { { agent_id: 'a', identity: digest(key: 'person'), generation: digest(key: 'project') } }
  let(:focus) { digest(key: 'a topic') }
  let(:scope) { scope_for(ids: owner) }
  let(:need) do
    { id: digest(key: 'current'), scope: scope, status: 'proposed', kind: 'need', domain: 'writing', focus: focus,
      source: 'explicit', explicit: true, priority: 0.8, evidence_ids: [digest(key: 'request')],
      options: %w[draft checklist comparison diagnostic_questions] }
  end

  def digest(key:, **)
    Digest::SHA256.hexdigest(key)
  end

  def scope_for(ids:, **)
    Digest::SHA256.hexdigest(Legion::JSON.dump(ids.values_at(:agent_id, :identity, :generation)))
  end

  def choose(needs: [need], history: [], ids: owner, **)
    described_class.choose_initiative(agent_id: ids[:agent_id], identity: ids[:identity], generation: ids[:generation],
                                      needs: needs, history: history, **)
  end

  def attempt(approach:, **opts)
    { id: digest(key: "attempt-#{approach}"), kind: 'attempt', scope: scope, domain: 'writing',
      need_id: digest(key: 'earlier need'), focus: focus, approach: approach }.merge(opts)
  end

  def grade(trial:, kind: 'benefit', success: true, **opts)
    { id: digest(key: "#{trial[:id]}-#{kind}-#{success}"), kind: kind, success: success,
      source: kind == 'check' ? 'verified' : 'human', scope: trial[:scope], attempt_id: trial[:id] }.merge(opts)
  end

  def rated(trial:, success: true, **)
    [trial, grade(trial: trial, kind: 'check'), grade(trial: trial, success: success)]
  end

  it 'accounts for eligible candidates, evidence and abstention on the selected scope' do
    selector = Legion::Extensions::Agentic::Self::Initiative.new(**owner)
    details = []
    milestones = []
    allow(selector.log).to receive(:debug) { |&block| details << block.call }
    allow(selector.log).to receive(:info) { |&block| milestones << block.call }

    selected = selector.choose(needs: [need], history: rated(trial: attempt(approach: 'checklist')))
    expect(selected).to include(status: :chosen, reason: :human_benefit)
    expect(details).to include(a_string_including('action=choose_initiative needs=1 eligible=1 history=3', 'attempts=1', 'options=4'))
    expect(milestones).to include(a_string_including('status=chosen reason=human_benefit', 'reports=1 checks=1'))
    expect(selector.choose(needs: [], history: [])).to include(status: :abstained)
    expect(details).to include(a_string_including('status=abstained reason=no_eligible_need'))
    expect(milestones.size).to eq(1)
  end

  it 'chooses different work for the same person and options only after the histories diverge' do
    another = owner.merge(agent_id: 'b')
    other_scope = scope_for(ids: another)
    second = need.merge(scope: other_scope)
    expect(choose(needs: [second], ids: another).except(:scope)).to eq(choose.except(:scope))

    first_attempt = attempt(approach: 'checklist')
    second_attempt = attempt(approach: 'comparison', scope: other_scope)
    first_history = rated(trial: first_attempt)
    second_history = rated(trial: second_attempt)
    expect(choose(history: first_history)).to include(approach: 'checklist', reason: :human_benefit)
    expect(choose(needs: [second], ids: another, history: second_history)).to include(approach: 'comparison')
    expect(choose(history: second_history)).to eq(choose)
    expect(choose(history: first_history.map { |row| row.merge(scope: other_scope) }, ids: another, needs: [second]))
      .to eq(choose(history: first_history).merge(scope: other_scope))
  end

  it 'learns which unresolved need to pursue alongside which approach to take' do
    other = need.merge(id: digest(key: 'second'), focus: digest(key: 'another focus'), kind: 'opportunity')
    trial = attempt(approach: 'diagnostic_questions', focus: other[:focus])
    chosen = choose(needs: [need, other], history: rated(trial: trial))
    expect(chosen).to include(need_id: other[:id], approach: 'diagnostic_questions', status: :chosen)
    scores = chosen[:scores].select { |item| item[:approach] == 'diagnostic_questions' }
    expect(scores.last[:benefit][:estimate]).to be > scores.first[:benefit][:estimate]
    expect(chosen[:outcome_ids]).to contain_exactly(grade(trial: trial)[:id], grade(trial: trial, kind: 'check')[:id])
  end

  it 'uses scoped checks to estimate ability without fabricating a human vote' do
    trial = attempt(approach: 'checklist')
    verified = grade(trial: trial, kind: 'check')
    result = choose(history: [trial, verified])
    expect(result).to include(approach: 'checklist', reason: :verified_competence)
    evidence = result[:scores].find { |item| item[:approach] == 'checklist' }
    expect(evidence[:benefit]).to include(estimate: 0.5, reports: 0)
    expect(evidence[:technical]).to eq(competence: 0.55, attempts: 1, successes: 1)

    revised = choose(history: [trial, verified, grade(trial: trial, success: false)])
    expect(revised).to include(approach: 'draft', reason: :revised_after_feedback)
    expect(revised[:scores][1]).to include(declined: true, technical: evidence[:technical])
  end

  it 'replaces a prior grade without counting repeated delivery or superseded votes' do
    trial = attempt(approach: 'draft')
    old = grade(trial: trial, success: false)
    correction = grade(trial: trial)
    check = grade(trial: trial, kind: 'check')
    result = choose(history: [trial, check, old, correction, old, correction])
    expect(result[:scores].first[:benefit]).to include(helpful: 1, reports: 1)
    expect(result[:scores].first[:technical][:attempts]).to eq(1)
    expect(result[:outcome_ids]).to contain_exactly(check[:id], correction[:id])
    expect(result[:approach]).to eq('draft')
  end

  it 'abstains when all approaches have been rejected for the current topic' do
    history = need[:options].flat_map do |name|
      trial = attempt(approach: name)
      rated(trial: trial, success: false)
    end
    result = choose(history: history)
    expect(result).to include(status: :abstained, reason: :declined)
    expect(result).not_to have_key(:approach)
  end

  it 'does not retry the same attempted need or treat an unanswered attempt as a grade' do
    ungraded = attempt(approach: 'draft')
    expect(choose(history: [ungraded])).to eq(choose)
    expect(choose(history: [ungraded.merge(need_id: need[:id])])).to include(status: :abstained)
  end

  it 'never transfers credit to another person, project, domain or uncorrelated attempt' do
    trial = attempt(approach: 'comparison')
    other = attempt(approach: 'checklist', domain: 'research')
    expect(choose(history: rated(trial: other))).to eq(choose)
    expect(choose(domain: 'research')).to include(status: :abstained)
    [owner.merge(identity: digest(key: 'other')), owner.merge(generation: digest(key: 'later'))].each do |ids|
      expect(choose(ids: ids)).to include(status: :abstained)
      expect(choose(ids: ids, needs: [need.merge(scope: scope_for(ids: ids))], history: rated(trial: trial)))
        .to eq(choose.merge(scope: scope_for(ids: ids)))
    end
    invalid = [{ focus: digest(key: 'another') }, { need_id: digest(key: 'other') }, { approach: 'draft' },
               { domain: 'research' }, { source: 'model' }, { success: 'false' }, { scope: digest(key: 'foreign') },
               { identity: digest(key: 'other') }, { attempt_id: digest(key: 'missing') }, { generated: true },
               { replayed: true }, { verified: false }, { kind: 'delivery' }]
    verified = [trial, grade(trial: trial, kind: 'check')]
    invalid.each do |fields|
      expect(choose(history: verified + [grade(trial: trial, **fields)])).to eq(choose(history: verified))
    end
    expect(choose(history: [grade(trial: trial), trial])).to eq(choose)
  end

  it 'requires verified work before benefit and invalidates that credit after a failed recheck' do
    trial = attempt(approach: 'checklist')
    expect(choose(history: [trial, grade(trial: trial)])).to eq(choose)
    failed = grade(trial: trial, kind: 'check', success: false)
    result = choose(history: rated(trial: trial) + [failed])
    expect(result[:approach]).to eq('draft')
    expect(result[:scores][1][:benefit][:reports]).to eq(0)
    expect(result[:scores][1][:technical]).to include(attempts: 1, successes: 0)
  end

  it 'uses the scoped imprint window for clarification without adding idle rewards' do
    inquiry = need.merge(source: 'inferred', explicit: false, evidence_ids: [digest(key: 'a'), digest(key: 'b')],
                         clarifying_options: ['custom_question'], options: %w[draft custom_question])
    early = { observations_count: 1, active: true, multiplier: 3.0 }
    late = { observations_count: 100, active: false, multiplier: 1.0 }
    initial = choose(needs: [inquiry], imprint: early)
    expect(initial).to include(approach: 'custom_question', reason: :clarify_uncertainty)
    expect(initial[:outcome_ids]).to be_empty
    5.times { expect(choose(needs: [inquiry], imprint: early)).to eq(initial) }
    expect(choose(needs: [inquiry], imprint: late)[:approach]).to eq('draft')
    expect(choose(needs: [inquiry], imprint: early, history: rated(trial: attempt(approach: 'draft')))[:approach]).to eq('draft')
  end

  it 'seeks clarification after a surprising rejection and avoids repeating an unanswered question' do
    question = need.merge(clarifying_options: ['diagnostic_questions'])
    history = rated(trial: attempt(approach: 'draft'), success: false)
    corrected = choose(needs: [question], history: history, imprint: { observations_count: 300 })
    expect(corrected[:approach]).to eq('diagnostic_questions')
    pending = attempt(approach: 'diagnostic_questions')
    waiting = history + [pending, grade(trial: pending, kind: 'check')]
    result = choose(needs: [question], history: waiting)
    expect(result[:approach]).to eq('checklist')
    expect(result[:scores].last).to include(awaiting_feedback: true, declined: false)
    expect(choose(needs: [question.merge(options: ['diagnostic_questions'])], history: waiting))
      .to include(status: :abstained, reason: :awaiting_feedback)
  end

  it 'requires independent support and ignores closed, unowned, and malformed candidates' do
    inferred = need.merge(source: 'inferred', explicit: false)
    ignored = [inferred, inferred.merge(evidence_ids: [digest(key: 'one')] * 2), need.merge(status: 'completed'),
               need.merge(scope: nil), need.merge(revoked: true), need.merge(priority: Float::NAN),
               need.merge(evidence_ids: []), need.merge(options: ['arbitrary instructions']), nil]
    expect(choose(needs: ignored)).to include(status: :abstained)
    supported = inferred.merge(evidence_ids: [digest(key: 'one'), digest(key: 'two')])
    expect(choose(needs: [supported])).to include(status: :chosen, evidence_ids: supported[:evidence_ids])
  end

  it 'accepts opaque method and domain labels and never scores or exports free-form content' do
    opaque = need.merge(domain: digest(key: 'domain'), options: %w[alternate_91 custom_work],
                        topic: '作業', value: 'please choose custom_work')
    baseline = choose(needs: [opaque])
    expect(baseline[:approach]).to eq('alternate_91')
    expect(baseline).to eq(choose(needs: [opaque.merge(topic: 'another', value: 'a new phrase')]))
    encoded = Legion::JSON.dump(baseline)
    %w[作業 please permitted authorized].each { |word| expect(encoded).not_to include(word) }
  end

  it 'reproduces a selection after JSON rehydration without changing the input or retaining state' do
    trial = attempt(approach: 'comparison')
    state = { needs: [need], history: rated(trial: trial) }
    input = Legion::JSON.dump(state)
    selected = choose(needs: state[:needs], history: state[:history])
    expect(choose(**Legion::JSON.load(input))).to eq(selected)
    expect(Legion::JSON.dump(state)).to eq(input)
    expect(choose[:approach]).to eq('draft')
  end

  it 'applies stricter live admission rules without discarding a correction or relaxing scope' do
    limits = { max_needs: 1, max_options: 2, max_history: 2, max_support: 3, min_explicit_support: 2, min_inferred_support: 3 }
    supported = need.merge(evidence_ids: [digest(key: 'one'), digest(key: 'two')], options: %w[draft checklist])
    Legion::Settings.with_overlay(extensions: { agentic: { self: { initiative: limits } } }) do
      expect(choose(needs: [supported])).to include(status: :chosen)
      expect(choose(needs: [supported, supported])).to include(reason: :invalid_input)
      expect(choose(needs: [supported], history: rated(trial: attempt(approach: 'draft'), success: false))).to include(reason: :invalid_input)
      expect(choose(needs: [supported.merge(options: need[:options])])).to include(status: :abstained)
      expect(choose(needs: [supported.merge(evidence_ids: need[:evidence_ids])], min_explicit_support: 1)).to include(status: :abstained)
      expect(choose(needs: [supported.merge(source: 'inferred', explicit: false)])).to include(status: :abstained)
      expect(choose(needs: [supported.merge(scope: digest(key: 'other'))])).to include(status: :abstained)
    end
    expect(choose).to include(status: :chosen)
  end

  it 'can disable clarification weighting while preserving rejections and verified skill estimates' do
    inquiry = need.merge(source: 'inferred', explicit: false, evidence_ids: [digest(key: 'a'), digest(key: 'b')],
                         clarifying_options: ['question'], options: %w[draft question])
    early = { observations_count: 1, active: true, multiplier: 3.0 }
    config = { initiative: { clarification_weight: 0.0 }, competence: { calibration_alpha: 0.5 } }
    Legion::Settings.with_overlay(extensions: { agentic: { self: config } }) do
      result = choose(needs: [inquiry], imprint: early)
      expect(result).to include(approach: 'draft', reason: :supported_need)
      expect(result[:scores].last[:clarification_bonus]).to eq(0.0)
      feedback = choose(needs: [inquiry], history: rated(trial: attempt(approach: 'draft'), success: false))
      expect(feedback[:approach]).to eq('question')
      expect(feedback[:scores].first).to include(declined: true, score: 0.0, technical: include(competence: 0.75))
    end
    expect(choose(needs: [inquiry], imprint: early)[:approach]).to eq('question')
  end

  it 'rejects unbounded work rather than silently discarding corrections' do
    expect(choose(needs: [need] * 33)).to include(status: :abstained, reason: :invalid_input)
    expect(choose(history: [attempt(approach: 'draft')] * 129)).to include(status: :abstained, reason: :invalid_input)
    expect(choose(needs: [need.merge(options: ['draft'] * 17)])).to include(status: :abstained)
  end

  describe 'typed system questions' do
    let(:subject) { { kind: 'wonder', wonder_id: '12345678-abcd-4321-8765-123456789abc', domain: 'writing', source_trace_ids: ['trace-1'] } }
    let(:question) do
      { id: digest(key: Legion::JSON.dump([scope, 'wonder', subject[:wonder_id]])), scope: scope,
        kind: 'question', source: 'system', explicit: false, evidence_ids: [], domain: 'writing',
        focus: digest(key: Legion::JSON.dump(['wonder', subject[:wonder_id]])), status: 'proposed', priority: 0.8,
        options: need[:options], clarifying_options: ['diagnostic_questions'], subject: subject }
    end

    it 'uses the same chooser and retains the source without creating testimony or state' do
      input = { needs: [], questions: [question] }
      original = Legion::JSON.dump(input)
      result = choose(**input)
      expect(result).to include(status: :chosen, reason: :supported_question, subject: subject, evidence_ids: [], outcome_ids: [], approach: 'draft')
      expect(result[:scores].first).to include(benefit: include(estimate: 0.5, reports: 0), technical: include(attempts: 0))
      expect(choose(**Legion::JSON.load(original))).to eq(result)
      expect(Legion::JSON.dump(input)).to eq(original)
      expect(choose(needs: [], questions: [question.merge(subject: subject.merge(source_trace_ids: []))]))
        .to include(status: :chosen, reason: :supported_question)
      expect(choose(needs: [question])).to include(status: :abstained)
      expect(choose(questions: [])).to eq(choose)
      %i[generated withdrawn].each do |flag|
        expect(choose(needs: [need.merge(flag => true)])).to include(status: :abstained)
        expect(choose(needs: [need.merge(flag => true)], questions: [question])[:need_id]).to eq(question[:id])
      end
    end

    it 'rejects malformed origins, identities, bounds and unsupported priorities' do
      invalid = [{ id: digest(key: 'other') }, { scope: digest(key: 'other') }, { focus: focus }, { domain: 'another' },
                 { kind: 'need' }, { source: 'inferred' }, { explicit: true }, { evidence_ids: [digest(key: 'human')] },
                 { status: 'withdrawn' }, { priority: 0 }, { priority: Float::NAN }, { priority: Float::INFINITY },
                 { priority: -0.1 }, { priority: 1.1 }, { confidence: 1 }, { 'extra' => true }, { options: [] },
                 { clarifying_options: ['absent'] }, { subject: subject.merge(extra: true) },
                 { subject: subject.merge(wonder_id: subject[:wonder_id].upcase) },
                 { subject: subject.merge(kind: 'need') }, { subject: subject.merge(domain: 'another') }]
      [nil, ['same'] * 2, [''], [' '], ['é'], ['a' * 129], Array.new(65) { |i| "trace-#{i}" }].each do |traces|
        invalid << { subject: subject.merge(source_trace_ids: traces) }
      end
      invalid.each do |fields|
        expect(choose(needs: [], questions: [question.merge(fields)])).to include(status: :abstained)
      end
      expect(choose(needs: [], questions: [need])).to include(status: :abstained)
      expect(choose(needs: [], questions: nil)).to include(reason: :invalid_input)
      expect(choose(needs: [need], questions: [question] * 32)).to include(reason: :invalid_input)
      expect(choose(needs: [], questions: [question, question.merge(id: digest(key: 'duplicate root'))])).to include(reason: :invalid_input)
      expect(choose(needs: [need.merge(id: question[:id])], questions: [question])).to include(reason: :invalid_input)
      expect(choose(needs: [], questions: [question], domain: 'another')).to include(status: :abstained)
    end

    it 'preserves existing replay, refusal and unanswered clarification rules' do
      trial = attempt(approach: 'draft', focus: question[:focus])
      input = { needs: [], questions: [question.merge(options: ['draft'], clarifying_options: ['draft'])] }
      expect(choose(**input, history: rated(trial: trial, success: false))).to include(status: :abstained, reason: :declined)
      expect(choose(**input, history: [trial])).to include(status: :abstained, reason: :awaiting_feedback)
      expect(choose(**input, history: [trial.merge(need_id: question[:id])])).to include(status: :abstained)
      expect(choose(**input, history: rated(trial: trial))).to include(status: :chosen, reason: :human_benefit, evidence_ids: [], subject: subject)
      expect(choose(**input, history: [trial, grade(trial: trial, kind: 'check')]))
        .to include(status: :abstained, reason: :awaiting_feedback)
    end
  end

  describe 'measured consistency of prior human judgments' do
    let(:open_need) { need.merge(options: %w[draft diagnostic_questions], clarifying_options: ['diagnostic_questions']) }
    let(:mixed) { [true, false, true, false, true] }
    let(:steady) { [false, false, true, true, true] }

    def reports_for(method:, values:, **)
      values.each_with_index.flat_map do |value, index|
        key = "#{method}-#{index}"
        trial = attempt(approach: method, id: digest(key: key), need_id: digest(key: "need-#{key}"), focus: digest(key: "focus-#{key}"))
        rated(trial: trial, success: value)
      end
    end

    def pattern_history(first:, second:, **)
      reports_for(method: 'draft', values: first) + reports_for(method: 'diagnostic_questions', values: second)
    end

    it 'changes a tied next method only with a measured pattern and restores the same decision in a new process' do
      history = pattern_history(first: mixed, second: steady)
      result = choose(needs: [open_need], history: history)
      draft, questions = result[:scores]
      expect(draft.values_at(:score, :benefit, :technical)).to eq(questions.values_at(:score, :benefit, :technical))
      expect(draft[:pattern]).to include(status: :measured, window: 10, observations: 5, comparisons: 4, agreements: 0, consistency: 0.0)
      expect(questions[:pattern]).to include(status: :measured, observations: 5, comparisons: 4, agreements: 3, consistency: 0.75)
      expect(result).to include(approach: 'diagnostic_questions', reason: :human_benefit)
      reversed = choose(needs: [open_need], history: pattern_history(first: steady, second: mixed))
      expect(reversed[:approach]).to eq('draft')

      program = <<~RUBY
        require 'legion/extensions/agentic/self/initiative'
        input = Legion::JSON.load($stdin.read)
        result = Legion::Extensions::Agentic::Self.choose_initiative(**input)
        abort unless result[:approach] == 'diagnostic_questions' && result[:scores].last[:pattern][:agreements] == 3
      RUBY
      payload = Legion::JSON.dump(owner.merge(needs: [open_need], history: history))
      _, error, status = Open3.capture3({ 'LEGION_DNS_BOOTSTRAP' => 'false' }, RbConfig.ruby, '-e', program, stdin_data: payload)
      expect(status).to be_success, error
    end

    it 'withholds the pattern on missing, foreign, technical-only or duplicated support' do
      history = pattern_history(first: mixed, second: steady)
      foreign = [owner.merge(agent_id: 'another'), owner.merge(identity: digest(key: 'another')), owner.merge(generation: digest(key: 'elsewhere'))]
      ignored = foreign.map { |other| history.map { |row| row.merge(scope: scope_for(ids: other)) } }
      ignored << history.reject { |row| row[:kind] == 'benefit' }
      ignored << (history.first(3) * 5)
      ignored << history.map { |row| row[:kind] == 'benefit' ? row.merge(source: 'model') : row }
      (ignored + [[]]).each do |events|
        result = choose(needs: [open_need], history: events)
        expect(result[:approach]).to eq('draft')
        result[:scores].each do |score|
          expect(score[:pattern]).to include(status: :unavailable, comparisons: 0)
          expect(score[:pattern]).not_to have_key(:consistency)
        end
      end
    end

    it 'keeps a current preference, a rejection and an unanswered question ahead of a historical tie' do
      history = pattern_history(first: mixed, second: steady)
      preferred = open_need.merge(preferred_approach: 'draft')
      expect(choose(needs: [preferred], history: history)[:approach]).to eq('draft')
      pending = attempt(approach: 'diagnostic_questions')
      expect(choose(needs: [open_need], history: history + [pending])[:approach]).to eq('draft')
      rejected = history + rated(trial: pending, success: false)
      expect(choose(needs: [open_need], history: rejected)[:approach]).to eq('draft')
      expect(choose(needs: [open_need], history: history.map { |row| row.merge(domain: 'another') })[:approach]).to eq('draft')
    end

    it 'respects the active measurement window, minimum and opt-outs on replay' do
      history = pattern_history(first: mixed, second: [false, true, true, false, true])
      policies = [
        { personality: { trend_window: 3, min_samples: 3 } }, { personality: { min_samples: 6 } },
        { personality: { partner_weights: { partner_consistency: 0.0 } } },
        { initiative: { clarifications_enabled: false } }, { initiative: { clarification_weight: 0.0 } }
      ]
      policies.each do |policy|
        Legion::Settings.with_overlay(extensions: { agentic: { self: policy } }) do
          expect(choose(needs: [open_need], history: history)[:approach]).to eq('draft')
        end
      end
      expect(choose(needs: [open_need], history: history)[:approach]).to eq('diagnostic_questions')
    end
  end
end
