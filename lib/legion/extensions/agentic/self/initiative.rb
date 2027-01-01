# frozen_string_literal: true

require 'legion/json/helper'

require 'legion/logging'

require 'legion/extensions/agentic/self/helpers/validation'
require 'digest/sha2'
require 'legion/json'
require 'legion/extensions/agentic/self/version'
require 'legion/extensions/agentic/self/self_model'
require 'legion/extensions/agentic/self/personality/helpers/trait_model'
require 'legion/extensions/agentic/self/snapshot_fields'
require 'legion/extensions/agentic/affect/helpers/initiative_drive'
require 'legion/extensions/agentic/learning/outcome_listener/helpers/initiative_attempts'
require 'legion/extensions/coldstart/helpers/imprint'
require 'legion/extensions/synapse/helpers/confidence'

module Legion
  module Extensions
    module Agentic
      module Self
        # Executive supplies unresolved needs, allowed approaches and a bounded
        # chronological history. This returns a proposal and has no side effects.
        # Keep the established explicit keywords when adding the independent question input.
        def self.choose_initiative(agent_id:, identity:, generation:, needs:, history: [], domain: nil, imprint: nil, questions: [], **)
          Legion::Extensions::Agentic::Self::Initiative.new(
            agent_id: agent_id, identity: identity, generation: generation
          ).choose(needs: needs, history: history, domain: domain, imprint: imprint, questions: questions)
        end

        # GAIA supplies the unresolved decisions that survived its consent,
        # relevance and reference checks for this exact relationship.
        def self.choose_clarification(agent_id:, identity:, generation:, imprint:, candidates:, **)
          Legion::Extensions::Agentic::Self::Initiative.new(
            agent_id: agent_id, identity: identity, generation: generation
          ).clarify(candidates: candidates, imprint: imprint)
        end

        class Initiative
          include Legion::JSON::Helper
          include Legion::Logging::Helper

          DIGEST = /\A[0-9a-f]{64}\z/
          LABEL = /\A[a-z][a-z0-9_.-]{0,63}\z/
          QUESTION_FIELDS = %i[id kind source explicit evidence_ids scope domain focus status priority options clarifying_options subject].freeze
          SUBJECT_FIELDS = %i[kind wonder_id domain source_trace_ids].freeze
          UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/
          EXCLUDED = %i[revoked resolved temporary replayed incognito withdrawn quoted generated internal].freeze

          def initialize(agent_id:, identity:, generation:, **)
            return unless owner?(agent_id) && digest?(identity) && digest?(generation)

            @owner = { agent_id: agent_id, identity: identity, generation: generation }
            @scope = Digest::SHA256.hexdigest(json_dump(@owner.values))
          end

          def choose(needs:, history:, domain: nil, imprint: nil, questions: [], **)
            return abstain(:invalid_scope) unless @scope && (domain.nil? || token?(domain))

            limits = Legion::Extensions::Agentic::Self.settings[:initiative]
            Legion::Extensions::Agentic::Self::Helpers::Validation.initiative!(values: limits)
            unless bounded?(needs, limits[:max_needs]) && bounded?(questions, limits[:max_needs]) &&
                   needs.size + questions.size <= limits[:max_needs] && bounded?(history, limits[:max_history])
              return abstain(:invalid_input)
            end
            return abstain(:invalid_input) unless unique_questions?(needs, questions)

            questions = questions.select { |question| eligible_question?(question, domain, limits) }

            attempts = Legion::Extensions::Agentic::Learning::OutcomeListener::Helpers::InitiativeAttempts.replay(
              scope: @scope, history: history, agent_id: @owner[:agent_id], identity: @owner[:identity], generation: @owner[:generation]
            )
            uncertainty = Legion::Extensions::Coldstart::Helpers::Imprint.initiative_uncertainty(imprint: imprint)
            candidates = untried_needs(needs, questions, domain, attempts, limits)
            scores = candidates.flat_map { |need| score_options(need, attempts, uncertainty, limits) }
            log.debug do
              "action=choose_initiative needs=#{needs.size} eligible=#{candidates.size} history=#{history.size} " \
                "attempts=#{attempts.size} options=#{scores.size} declined=#{scores.count { |row| row[:declined] }} " \
                "awaiting_feedback=#{scores.count { |row| row[:awaiting_feedback] }}"
            end
            select_work(candidates, scores, limits)
          end

          def clarify(candidates:, imprint:, **)
            return abstain(:invalid_scope) unless @scope

            limits = Legion::Extensions::Agentic::Self.settings[:initiative]
            Legion::Extensions::Agentic::Self::Helpers::Validation.initiative!(values: limits)
            return abstain(:disabled) unless limits[:clarifications_enabled] && Legion::Extensions::Coldstart.settings[:enabled] == true
            return abstain(:invalid_input) unless bounded?(candidates, limits[:max_needs])
            return abstain(:inactive_imprint) unless imprint.is_a?(Hash) && imprint[:active] == true

            stage = Legion::Extensions::Coldstart::Helpers::Imprint.initiative_context(imprint: imprint)
            return abstain(:inactive_imprint) unless %i[imprinting consolidating].include?(stage[:calibration_state])

            # A second description of one decision cannot outvote a withdrawal.
            rows = candidates.grep(Hash).group_by { |row| row[:id] }.values.filter_map do |entries|
              entries.first if entries.one? && open_decision?(entries.first, limits)
            end
            log.debug { "action=choose_clarification candidates=#{candidates.size} eligible=#{rows.size} stage=#{stage[:calibration_state]}" }
            selected = rows.max_by { |row| clarification_priority(row, stage[:uncertainty], limits) }
            return abstain(:no_open_decision) unless selected

            log.info { "action=choose_clarification status=selected reason=#{selected[:reason]} support=#{selected[:evidence_ids].size}" }
            { status: :selected, id: selected[:id].dup }
          end

          def open_decision?(row, limits)
            return false unless current_decision?(row)
            return false unless %w[explicit inferred].include?(row[:source]) && %w[need opportunity preference interest].include?(row[:kind])
            unless row.values_at(:confidence, :relevance).all? { |score| Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: score) && score.positive? }
              return false
            end

            decision_support?(row, limits)
          end

          def current_decision?(row)
            return false unless row[:agent_id] == @owner[:agent_id] && row[:identity] == @owner[:identity] && row[:scope] == @owner[:generation]
            return false if row.key?(:generation) && row[:generation] != @owner[:generation]

            digest?(row[:id]) && row[:unresolved] == true && row.values_at(*Legion::Extensions::Agentic::Self::Initiative::EXCLUDED, :stale, :dismissed,
                                                                           :declined, :sensitive).none?
          end

          def decision_support?(row, limits)
            ids = row[:evidence_ids]
            return false unless independent_evidence?(ids, limits)
            return false if row.key?(:evidence_count) && row[:evidence_count] != ids.size

            case row[:reason]
            when 'reference_choice'
              row[:supported] == true && %w[need opportunity].include?(row[:kind]) &&
                ids.size >= (row[:source] == 'explicit' ? limits[:min_explicit_support] : limits[:min_inferred_support])
            when 'needs_confirmation', 'conflicting_values'
              # One human report can warrant a question before a tentative
              # reading has enough independent support to act on it.
              row[:supported] == false && ids.size >= limits[:min_explicit_support]
            else false
            end
          end

          def clarification_priority(row, uncertainty, limits)
            drive = Legion::Extensions::Agentic::Affect::Helpers::InitiativeDrive.call(
              reports: [], uncertainty: uncertainty, inferred: row[:source] == 'inferred'
            )
            priority = row[:relevance] * row[:confidence] * (1.0 + (drive[:clarification_bonus] * limits[:clarification_weight]))
            [row[:supported] ? 1 : 0, priority]
          end

          def select_work(candidates, scores, limits)
            return abstain(:no_eligible_need) if scores.empty?

            # A cold tie preserves the caller's relevance order. Owner IDs and
            # free text have no role in the comparison.
            best = scores.reject { |row| row[:declined] || row[:awaiting_feedback] }.max_by { |row| row[:score] }
            return abstain(:awaiting_feedback, scores) if !best && scores.any? { |row| row[:awaiting_feedback] }
            return abstain(:declined, scores) unless best

            need = candidates.find { |candidate| candidate[:id] == best[:need_id] }
            best = break_method_tie(need, best, scores, limits)
            selection(need, best, scores)
          end

          # Only break a tie within this need. A direct preference, a grade
          # for this exact focus, or missing comparisons preserve the order.
          def break_method_tie(need, best, scores, limits)
            return best unless limits[:clarifications_enabled] && limits[:clarification_weight].positive?
            return best if need[:preferred_approach] || best[:benefit][:same_topic].positive?
            return best unless best[:pattern][:status] == :measured
            return best if Legion::Extensions::Agentic::Self.settings[:personality][:partner_weights][:partner_consistency].zero?

            clarifiers = need.fetch(:clarifying_options, [])
            return best if clarifiers.empty? || clarifiers.include?(best[:approach])

            tied = scores.select do |candidate|
              clarifiers.include?(candidate[:approach]) && comparable?(best, candidate)
            end
            preferred = tied.max_by { |candidate| candidate[:pattern][:consistency] }
            log.debug { "action=compare_methods comparable=#{tied.size} changed=#{!preferred.nil?}" }
            preferred || best
          end

          def comparable?(best, candidate)
            return false if candidate[:declined] || candidate[:awaiting_feedback]

            fields = %i[need_id score benefit technical]
            return false unless best.values_at(*fields) == candidate.values_at(*fields)

            pattern = candidate[:pattern]
            return false unless pattern[:status] == :measured && pattern[:latest_helpful]
            return false unless pattern[:helpful] > pattern[:observations] - pattern[:helpful]

            pattern[:consistency] > best[:pattern][:consistency]
          end

          def untried_needs(needs, questions, domain, attempts, limits)
            tried = attempts.map { |trial| trial[:need_id] }
            groups = (needs.select { |need| eligible?(need, domain, limits) } + questions).group_by { |need| need[:id] }
            groups.filter_map do |id, entries|
              entries.first if !tried.include?(id) && entries.uniq.one?
            end
          end

          def owner?(id)
            id.is_a?(String) && id.bytesize.between?(1, 512) && id.valid_encoding? &&
              (id.encoding == Encoding::UTF_8 || id.ascii_only?) && !id.strip.empty? &&
              !%w[default anonymous unknown].include?(id.strip.downcase)
          end

          def digest?(id)
            id.is_a?(String) && id.bytesize == 64 && id.ascii_only? && Legion::Extensions::Agentic::Self::Initiative::DIGEST.match?(id)
          end

          def token?(name)
            name.is_a?(String) && name.bytesize.between?(1, 64) && name.ascii_only? &&
              (Legion::Extensions::Agentic::Self::Initiative::LABEL.match?(name) || Legion::Extensions::Agentic::Self::Initiative::DIGEST.match?(name))
          end

          def bounded?(items, limit)
            items.is_a?(Array) && items.size <= limit
          end

          def scoped?(row)
            row.is_a?(Hash) && row[:scope] == @scope && digest?(row[:id]) && row.values_at(*Legion::Extensions::Agentic::Self::Initiative::EXCLUDED).none? &&
              @owner.all? { |key, value| !row.key?(key) || row[key] == value }
          end

          def eligible?(need, domain, limits)
            return false unless scoped?(need) && need[:status] == 'proposed'
            return false unless %w[need opportunity].include?(need[:kind]) && supported?(need, limits)
            return false if domain && need[:domain] != domain
            return false unless token?(need[:domain]) && token?(need[:focus])

            options = need[:options]
            clarifiers = need.fetch(:clarifying_options, [])
            valid_options?(options, clarifiers, limits)
          end

          def unique_questions?(needs, questions)
            ids = (needs + questions).grep(Hash).map { |row| row[:id] }
            roots = questions.grep(Hash).filter_map { |row| row[:subject][:wonder_id] if row[:subject].is_a?(Hash) }
            questions.grep(Hash).none? { |row| ids.count(row[:id]) > 1 } && roots.uniq.size == roots.size
          end

          def eligible_question?(question, domain, limits)
            fields = Legion::Extensions::Agentic::Self::Initiative::QUESTION_FIELDS
            return false unless scoped?(question) && question.keys.size == fields.size && (fields - question.keys).empty?
            return false unless question.values_at(:kind, :source, :explicit, :evidence_ids, :status) == ['question', 'system', false, [], 'proposed']
            return false if domain && question[:domain] != domain
            return false unless token?(question[:domain]) && digest?(question[:focus])
            return false unless Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: question[:priority]) && question[:priority].positive?
            return false unless valid_options?(question[:options], question[:clarifying_options], limits)

            valid_question_subject?(question)
          end

          def valid_question_subject?(question)
            subject = question[:subject]
            fields = Legion::Extensions::Agentic::Self::Initiative::SUBJECT_FIELDS
            return false unless subject.is_a?(Hash) && subject.keys.size == fields.size && (fields - subject.keys).empty?
            return false unless subject[:kind] == 'wonder' && subject[:domain] == question[:domain]
            unless subject[:wonder_id].is_a?(String) && subject[:wonder_id].ascii_only? && Legion::Extensions::Agentic::Self::Initiative::UUID.match?(subject[:wonder_id])
              return false
            end

            return false unless valid_trace_ids?(subject[:source_trace_ids])

            question[:id] == Digest::SHA256.hexdigest(json_dump([@scope, 'wonder', subject[:wonder_id]])) &&
              question[:focus] == Digest::SHA256.hexdigest(json_dump(['wonder', subject[:wonder_id]]))
          end

          def valid_trace_ids?(traces)
            bounded?(traces, 64) && traces.uniq.size == traces.size &&
              traces.all? { |id| id.is_a?(String) && id.ascii_only? && id.bytesize.between?(1, 128) && !id.strip.empty? }
          end

          def valid_options?(options, clarifiers, limits)
            return false unless bounded?(options, limits[:max_options]) && !options.empty? && options.all? { |option| token?(option) }

            bounded?(clarifiers, limits[:max_options]) && (clarifiers - options).empty?
          end

          def supported?(need, limits)
            explicit = need[:source] == 'explicit'
            return false unless explicit || need[:source] == 'inferred'
            return false if need.key?(:explicit) && need[:explicit] != explicit

            priority = need.fetch(:priority) { need[:confidence] }
            return false unless Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: priority) && priority.positive?

            ids = need[:evidence_ids]
            return false unless independent_evidence?(ids, limits)

            ids.size >= (explicit ? limits[:min_explicit_support] : limits[:min_inferred_support])
          end

          def independent_evidence?(ids, limits)
            bounded?(ids, limits[:max_support]) && ids.all? { |id| digest?(id) } && ids.uniq.size == ids.size
          end

          def score_options(need, attempts, uncertainty, limits)
            local = attempts.select { |trial| trial[:domain] == need[:domain] }
            drive = clarification_drive(need, local, uncertainty)
            drive[:clarification_bonus] *= limits[:clarification_weight]
            by_approach = local.group_by { |trial| trial[:approach] }
            need[:options].uniq.map do |approach|
              assess(need, approach, by_approach.fetch(approach, []), drive)
            end
          end

          def clarification_drive(need, trials, uncertainty)
            reports = trials.filter_map do |trial|
              trial[:benefit]&.merge(kind: 'benefit', source: 'human') if trial[:focus] == need[:focus]
            end
            reports.sort_by! { |report| report[:order] }
            drive = Legion::Extensions::Agentic::Affect::Helpers::InitiativeDrive.call(
              reports: reports, uncertainty: uncertainty, inferred: need[:source] == 'inferred'
            )
            drive.merge(outcome_ids: reports.map { |report| report[:id] })
          end

          def assess(need, approach, trials, drive)
            reports = trials.filter_map do |trial|
              trial[:benefit]&.merge(matched: trial[:focus] == need[:focus])
            end
            reports.sort_by! { |report| report[:order] }
            checks = trials.filter_map { |trial| trial[:check] }.sort_by { |check| check[:order] }
            benefit = Legion::Extensions::Synapse::Helpers::Confidence.reported_benefit(reports: reports)
            pattern = Legion::Extensions::Agentic::Self::Personality::Helpers::TraitModel.benefit_pattern(
              outcomes: reports.last(benefit[:reports]).map { |row| row[:success] }
            )
            technical = technical_estimate(approach, checks)
            priority = need.fetch(:priority) { need[:confidence] }
            question = need.fetch(:clarifying_options, []).include?(approach)
            awaiting = question && unanswered?(trials, need[:focus])
            bonus = question ? drive[:clarification_bonus] : 0.0
            score = priority * benefit[:estimate] * technical[:competence] * (1.0 + bonus)
            score = 0.0 if benefit[:declined] || awaiting
            references = (reports + checks).map { |row| row[:id] }
            references |= drive[:outcome_ids] if bonus.positive?
            { need_id: need[:id], approach: approach, priority: priority, score: score.round(6),
              declined: benefit[:declined], awaiting_feedback: awaiting, clarification_bonus: bonus,
              benefit: benefit, technical: technical, pattern: pattern, outcome_ids: references }
          end

          def unanswered?(trials, focus)
            last = trials.reverse_each.find { |trial| trial[:focus] == focus }
            !last.nil? && last[:benefit].nil? && last.dig(:check, :success) != false
          end

          def technical_estimate(approach, checks)
            skill = Legion::Extensions::Agentic::Self::SelfModel::Helpers::Capability.new(id: approach, name: approach)
            checks.each { |row| skill.record_attempt(predicted_success: skill.competence, actual_success: row[:success]) }
            skill.to_h.slice(:competence, :attempts, :successes)
          end

          def selection(need, best, scores)
            alternatives = scores.select { |row| row[:need_id] == need[:id] }
            reason = if best[:clarification_bonus].positive?
                       :clarify_uncertainty
                     elsif alternatives.any? { |row| row[:declined] }
                       :revised_after_feedback
                     elsif alternatives.any? { |row| row[:benefit][:reports].positive? }
                       :human_benefit
                     elsif alternatives.any? { |row| row[:technical][:attempts].positive? }
                       :verified_competence
                     else
                       need[:kind] == 'question' ? :supported_question : :supported_need
                     end
            log.info do
              "action=choose_initiative status=chosen reason=#{reason} score=#{best[:score]} alternatives=#{alternatives.size} " \
                "evidence=#{need[:evidence_ids].size} reports=#{best[:benefit][:reports]} checks=#{best[:technical][:attempts]}"
            end
            result = { status: :chosen, scope: @scope, reason: reason, need_id: need[:id], domain: need[:domain], focus: need[:focus],
              approach: best[:approach], evidence_ids: need[:evidence_ids].uniq,
              outcome_ids: alternatives.flat_map { |row| row[:outcome_ids] }.uniq, scores: scores }
            result[:subject] = need[:subject] if need[:kind] == 'question'
            result
          end

          def abstain(reason, scores = [])
            log.debug { "action=initiative status=abstained reason=#{reason} options=#{scores.size}" }
            { status: :abstained, reason: reason, evidence_ids: [], outcome_ids: [], scores: scores }
          end
        end
      end
    end
  end
end
