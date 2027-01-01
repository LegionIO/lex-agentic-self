# frozen_string_literal: true

require 'legion/logging'

require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/extensions/agentic/self/self_model/helpers/capability'
require 'legion/extensions/agentic/self/self_model/helpers/knowledge_domain'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfModel
          module Helpers
            module CapabilityState
              include Legion::Logging::Helper

              def model
                @model ||= Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel.new
              end
            end

            class SelfModel
              extend Legion::Logging::Helper
              include Legion::Logging::Helper

              METHOD_LABEL = /\A[a-z][a-z0-9_.-]{0,63}\z/
              VALID_OUTCOMES = [true, false].freeze

              # The caller supplies a chronological, deduplicated history for one owner.
              # Labels are data only. Never intern them or interpret them as runner names.
              def self.method_competence(outcomes:, **)
                return {} unless outcomes.is_a?(Array)

                limits = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: limits)
                model = new
                methods = {}
                outcomes.last(limits[:max_history]).each do |row|
                  next unless row.is_a?(Hash) && Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel::VALID_OUTCOMES.include?(row[:success])

                  label = row[:method]
                  unless label.is_a?(String) && label.ascii_only? && Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel::METHOD_LABEL.match?(label)
                    next
                  end

                  next if methods.size >= limits[:max_methods] && !methods.key?(label)

                  capability = methods[label] || model.add_capability(name: label, competence: limits[:initial])
                  next unless capability

                  methods[label] = capability
                  model.record_outcome(capability_id: capability.id, predicted: capability.competence, actual: row[:success])
                  yield row if block_given?
                end
                scores = methods.transform_values { |capability| capability.to_h.slice(:competence, :attempts, :successes) }
                log.debug do
                  "action=method_competence history=#{outcomes.size} methods=#{scores.size} attempts=#{model.history.size} " \
                    "successes=#{scores.values.sum { |score| score[:successes] }}"
                end
                scores
              end

              attr_reader :capabilities, :knowledge_domains, :predictions, :history

              def initialize(**)
                @capabilities      = {}
                @knowledge_domains = {}
                @predictions       = []
                @history           = []
                @cap_counter       = 0
                @dom_counter       = 0
              end

              def add_capability(name:, domain: :general, competence: Legion::Extensions::Agentic::Self.settings[:competence][:initial], **)
                limits = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: limits)
                return nil if @capabilities.size >= limits[:max_methods]

                log.debug { "action=add_capability existing=#{@capabilities.size}" }
                @cap_counter += 1
                cap_id = :"cap_#{@cap_counter}"
                cap = Legion::Extensions::Agentic::Self::SelfModel::Helpers::Capability.new(id: cap_id, name: name, domain: domain, competence: competence)
                @capabilities[cap_id] = cap
                cap
              end

              def add_knowledge_domain(name:, depth: Legion::Extensions::Agentic::Self.settings[:competence][:initial_depth],
                                       breadth: Legion::Extensions::Agentic::Self.settings[:competence][:initial_breadth], **)
                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                return nil if @knowledge_domains.size >= rules[:max_knowledge_domains]

                log.debug { "action=add_knowledge_domain existing=#{@knowledge_domains.size}" }
                @dom_counter += 1
                dom_id = :"dom_#{@dom_counter}"
                dom = Legion::Extensions::Agentic::Self::SelfModel::Helpers::KnowledgeDomain.new(id: dom_id, name: name, depth: depth, breadth: breadth)
                @knowledge_domains[dom_id] = dom
                dom
              end

              def predict_success(capability_id:, **)
                cap = @capabilities[capability_id]
                return nil unless cap

                limits = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: limits)
                limit = limits[:max_history]
                prediction = { capability_id: capability_id, predicted_probability: cap.competence.round(4),
                               at: Time.now.utc }
                @predictions << prediction
                @predictions.shift(@predictions.size - limit) if @predictions.size > limit
                prediction
              end

              def record_outcome(capability_id:, predicted:, actual:, **)
                cap = @capabilities[capability_id]
                return nil unless cap

                limit = Legion::Extensions::Agentic::Self.settings[:competence][:max_history]
                log.debug { "action=record_capability_outcome retained=#{@history.size}" }
                cap.record_attempt(predicted_success: predicted, actual_success: actual)
                event = { type: :outcome, capability_id: capability_id, predicted: predicted,
                          actual: actual, at: Time.now.utc }
                @history << event
                @history.shift(@history.size - limit) if @history.size > limit
                event
              end

              def introspect
                {
                  overall_confidence: overall_confidence.round(4),
                  strengths:          strengths.map(&:to_h),
                  weaknesses:         weaknesses.map(&:to_h),
                  blind_spots:        blind_spots.map(&:to_h),
                  knowledge_gaps:     knowledge_gaps.map(&:to_h),
                  calibration:        calibration_report
                }
              end

              def strengths
                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                @capabilities.values.select { |c| c.competence > rules[:confidence_thresholds][:high] }
              end

              def weaknesses
                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                @capabilities.values.select { |c| c.competence < rules[:confidence_thresholds][:low] }
              end

              def blind_spots
                @capabilities.values.select(&:overconfident?)
              end

              def calibration_report
                caps = @capabilities.values
                return { label: :uncalibrated, mean_error: 0.0, calibrated_count: 0, total: 0 } if caps.empty?

                errors = caps.map { |c| c.calibration_error.abs }
                mean_error = errors.sum / errors.size.to_f
                calibrated_count = caps.count(&:calibrated?)

                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                labels = Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::CALIBRATION_LABELS
                label = labels.find { |name| name == :uncalibrated || mean_error <= rules[:calibration_thresholds][name] }

                { label: label, mean_error: mean_error.round(4), calibrated_count: calibrated_count,
                  total: caps.size }
              end

              def knowledge_gaps
                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                @knowledge_domains.values.select { |d| d.depth < rules[:knowledge_gap_threshold] }
              end

              def can_do?(capability_name)
                cap = @capabilities.values.find { |c| c.name == capability_name }
                return false unless cap

                cap.competence >= Legion::Extensions::Agentic::Self.settings[:competence][:competent_at]
              end

              def knows_about?(domain_name)
                dom = @knowledge_domains.values.find { |d| d.name == domain_name }
                return false unless dom

                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                dom.confidence >= rules[:knowledge_thresholds][:familiar]
              end

              def overall_confidence
                return Legion::Extensions::Agentic::Self.settings[:competence][:initial] if @capabilities.empty?

                total = @capabilities.values.sum(&:competence)
                total / @capabilities.size.to_f
              end

              def to_h
                {
                  capability_count:       @capabilities.size,
                  knowledge_domain_count: @knowledge_domains.size,
                  overall_confidence:     overall_confidence.round(4),
                  strength_count:         strengths.size,
                  weakness_count:         weaknesses.size,
                  blind_spot_count:       blind_spots.size,
                  knowledge_gap_count:    knowledge_gaps.size,
                  prediction_count:       @predictions.size,
                  history_size:           @history.size
                }
              end
            end
          end
        end
      end
    end
  end
end
