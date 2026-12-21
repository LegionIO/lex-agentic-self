# frozen_string_literal: true

require 'legion/extensions/agentic/self/helpers/validation'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfModel
          module Helpers
            class Capability
              attr_reader :id, :name, :domain, :competence, :attempts, :successes, :state, :calibration_error

              def initialize(id:, name:, domain: :general, competence: Legion::Extensions::Agentic::Self.settings[:competence][:initial], **)
                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                @id                = id
                @name              = name
                @domain            = domain
                @competence        = competence.to_f.clamp(rules[:floor], rules[:ceiling])
                @attempts          = 0
                @successes         = 0
                @calibration_error = 0.0
                @state             = compute_state(rules)
              end

              def record_attempt(predicted_success:, actual_success:, **)
                prediction = prediction_probability(predicted_success)
                raise ArgumentError, 'expected a boolean outcome' unless [true, false].include?(actual_success)

                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                @attempts += 1
                @successes += 1 if actual_success

                outcome = actual_success ? 1.0 : 0.0
                error = prediction - outcome
                alpha = rules[:calibration_alpha]
                @calibration_error += alpha * (error - @calibration_error)

                @competence += alpha * (outcome - @competence)
                @competence = @competence.clamp(rules[:floor], rules[:ceiling])
                @state = compute_state(rules)
              end

              def competence_label
                Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::CONFIDENCE_LABELS.each do |range, lbl|
                  return lbl if range.cover?(@competence)
                end
                :very_low
              end

              def calibrated?
                @calibration_error.abs < Legion::Extensions::Agentic::Self.settings[:competence][:calibration_tolerance]
              end

              def overconfident?
                @calibration_error > Legion::Extensions::Agentic::Self.settings[:competence][:overconfidence]
              end

              def underconfident?
                @calibration_error < Legion::Extensions::Agentic::Self.settings[:competence][:underconfidence]
              end

              def to_h
                {
                  id:                @id,
                  name:              @name,
                  domain:            @domain,
                  competence:        @competence.round(4),
                  competence_label:  competence_label,
                  state:             @state,
                  attempts:          @attempts,
                  successes:         @successes,
                  calibration_error: @calibration_error.round(4),
                  calibrated:        calibrated?,
                  overconfident:     overconfident?,
                  underconfident:    underconfident?
                }
              end

              private

              def prediction_probability(value)
                return 1.0 if value == true
                return 0.0 if value == false
                return value.to_f if (value.is_a?(Integer) || (value.is_a?(Float) && value.finite?)) && value.between?(0, 1)

                raise ArgumentError, 'expected a boolean prediction or probability in [0, 1]'
              end

              def compute_state(rules)
                if @competence < rules[:developing_at]
                  :unknown
                elsif @competence < rules[:competent_at]
                  :developing
                elsif @competence < rules[:expert_at]
                  :competent
                else
                  :expert
                end
              end
            end
          end
        end
      end
    end
  end
end
