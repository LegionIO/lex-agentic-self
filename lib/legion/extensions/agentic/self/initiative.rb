# frozen_string_literal: true

require 'legion/extensions/agentic/self/helpers/validation'
require 'digest/sha2'
require 'legion/json'
require 'legion/extensions/agentic/self/version'
require 'legion/extensions/agentic/self/self_model'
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
        def self.choose_initiative(agent_id:, identity:, generation:, needs:, history: [], domain: nil, imprint: nil, **)
          Legion::Extensions::Agentic::Self::Initiative.new(
            agent_id: agent_id, identity: identity, generation: generation
          ).choose(needs: needs, history: history, domain: domain, imprint: imprint)
        end

        class Initiative
          DIGEST = /\A[0-9a-f]{64}\z/
          LABEL = /\A[a-z][a-z0-9_.-]{0,63}\z/
          EXCLUDED = %i[revoked resolved temporary replayed incognito withdrawn quoted generated internal].freeze

          def initialize(agent_id:, identity:, generation:, **)
            return unless owner?(agent_id) && digest?(identity) && digest?(generation)

            @owner = { agent_id: agent_id, identity: identity, generation: generation }
            @scope = Digest::SHA256.hexdigest(Legion::JSON.dump(@owner.values))
          end

          def choose(needs:, history:, domain: nil, imprint: nil, **)
            return abstain(:invalid_scope) unless @scope && (domain.nil? || token?(domain))

            limits = Legion::Extensions::Agentic::Self.settings[:initiative]
            Legion::Extensions::Agentic::Self::Helpers::Validation.initiative!(values: limits)
            return abstain(:invalid_input) unless bounded?(needs, limits[:max_needs]) && bounded?(history, limits[:max_history])

            attempts = Legion::Extensions::Agentic::Learning::OutcomeListener::Helpers::InitiativeAttempts.replay(
              scope: @scope, history: history, agent_id: @owner[:agent_id], identity: @owner[:identity], generation: @owner[:generation]
            )
            uncertainty = Legion::Extensions::Coldstart::Helpers::Imprint.initiative_uncertainty(imprint: imprint)
            candidates = untried_needs(needs, domain, attempts, limits)
            scores = candidates.flat_map { |need| score_options(need, attempts, uncertainty, limits) }
            select_work(candidates, scores)
          end

          private

          def select_work(candidates, scores)
            return abstain(:no_eligible_need) if scores.empty?

            # A cold tie preserves the caller's relevance order. Owner IDs and
            # free text have no role in the comparison.
            best = scores.reject { |row| row[:declined] || row[:awaiting_feedback] }.max_by { |row| row[:score] }
            return abstain(:awaiting_feedback, scores) if !best && scores.any? { |row| row[:awaiting_feedback] }
            return abstain(:declined, scores) unless best

            need = candidates.find { |candidate| candidate[:id] == best[:need_id] }
            selection(need, best, scores)
          end

          def untried_needs(needs, domain, attempts, limits)
            tried = attempts.map { |trial| trial[:need_id] }
            groups = needs.select { |need| eligible?(need, domain, limits) }.group_by { |need| need[:id] }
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
            id.is_a?(String) && id.bytesize == 64 && id.ascii_only? && DIGEST.match?(id)
          end

          def token?(name)
            name.is_a?(String) && name.bytesize.between?(1, 64) && name.ascii_only? &&
              (LABEL.match?(name) || DIGEST.match?(name))
          end

          def bounded?(items, limit)
            items.is_a?(Array) && items.size <= limit
          end

          def scoped?(row)
            row.is_a?(Hash) && row[:scope] == @scope && digest?(row[:id]) && row.values_at(*EXCLUDED).none? &&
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
            return false unless bounded?(ids, limits[:max_support]) && ids.all? { |id| digest?(id) }

            ids.size >= (explicit ? limits[:min_explicit_support] : limits[:min_inferred_support]) && ids.uniq.size == ids.size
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
              benefit: benefit, technical: technical, outcome_ids: references }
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
                       :supported_need
                     end
            { status: :chosen, scope: @scope, reason: reason, need_id: need[:id], domain: need[:domain], focus: need[:focus],
              approach: best[:approach], evidence_ids: need[:evidence_ids].uniq,
              outcome_ids: alternatives.flat_map { |row| row[:outcome_ids] }.uniq, scores: scores }
          end

          def abstain(reason, scores = [])
            { status: :abstained, reason: reason, evidence_ids: [], outcome_ids: [], scores: scores }
          end
        end
      end
    end
  end
end
