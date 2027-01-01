# frozen_string_literal: true

require 'legion/extensions/agentic/self/agency/helpers/efficacy_model'

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Agency
          module Runners
            module Agency
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)
              include Legion::Extensions::Agentic::Self::Agency::Helpers::EfficacyState

              def record_mastery(domain:, outcome_type:, magnitude: 1.0, attribution: :full_agency, **)
                event = Legion::Extensions::Agentic::Self::Agency::Helpers::OutcomeEvent.new(
                  domain: domain, outcome_type: outcome_type, source: :mastery,
                  magnitude: magnitude, attribution: attribution
                )
                efficacy_model.record_outcome(event)
                log.debug do
                  "[agency] mastery #{outcome_type} in #{domain} " \
                    "efficacy=#{efficacy_model.efficacy_for(domain).round(4)}"
                end
                { success: true, event: event.to_h, efficacy: efficacy_model.efficacy_for(domain).round(4) }
              end

              def record_vicarious(domain:, outcome_type:, magnitude: 1.0, **)
                event = Legion::Extensions::Agentic::Self::Agency::Helpers::OutcomeEvent.new(
                  domain: domain, outcome_type: outcome_type, source: :vicarious,
                  magnitude: magnitude, attribution: :partial_agency
                )
                efficacy_model.record_outcome(event)
                log.debug { "[agency] vicarious #{outcome_type} in #{domain}" }
                { success: true, event: event.to_h, efficacy: efficacy_model.efficacy_for(domain).round(4) }
              end

              def record_persuasion(domain:, positive: true, magnitude: 0.5, **)
                outcome = positive ? :success : :failure
                event = Legion::Extensions::Agentic::Self::Agency::Helpers::OutcomeEvent.new(
                  domain: domain, outcome_type: outcome, source: :persuasion,
                  magnitude: magnitude, attribution: :partial_agency
                )
                efficacy_model.record_outcome(event)
                log.debug { "[agency] persuasion #{positive ? 'positive' : 'negative'} in #{domain}" }
                { success: true, event: event.to_h, efficacy: efficacy_model.efficacy_for(domain).round(4) }
              end

              def record_physiological(domain:, state: :energized, **)
                outcome = %i[energized calm focused].include?(state) ? :success : :failure
                magnitude = %i[energized calm focused].include?(state) ? 0.6 : 0.4
                event = Legion::Extensions::Agentic::Self::Agency::Helpers::OutcomeEvent.new(
                  domain: domain, outcome_type: outcome, source: :physiological,
                  magnitude: magnitude, attribution: :low_agency
                )
                efficacy_model.record_outcome(event)
                log.debug { "[agency] physiological #{state} in #{domain}" }
                { success: true, event: event.to_h, efficacy: efficacy_model.efficacy_for(domain).round(4) }
              end

              def update_agency(**)
                efficacy_model.decay_all
                log.debug do
                  "[agency] tick: domains=#{efficacy_model.domain_count} " \
                    "overall=#{efficacy_model.overall_efficacy.round(4)}"
                end
                { success: true, stats: efficacy_model.to_h }
              end

              def check_efficacy(domain:, **)
                log.debug { "action=check_efficacy history=#{efficacy_model.domain_history(domain).size}" }
                {
                  success:       true,
                  domain:        domain,
                  efficacy:      efficacy_model.efficacy_for(domain).round(4),
                  label:         efficacy_model.efficacy_label(domain),
                  success_rate:  efficacy_model.success_rate(domain).round(4),
                  history_count: efficacy_model.domain_history(domain).size
                }
              end

              def should_attempt?(domain:, threshold: 0.3, **)
                efficacy = efficacy_model.efficacy_for(domain)
                log.debug { "action=should_attempt? threshold=#{threshold} eligible=#{efficacy >= threshold}" }
                {
                  success:        true,
                  domain:         domain,
                  efficacy:       efficacy.round(4),
                  threshold:      threshold,
                  should_attempt: efficacy >= threshold,
                  label:          efficacy_model.efficacy_label(domain)
                }
              end

              def strongest_domains(count: 5, **)
                domains = efficacy_model.strongest_domains(count)
                log.debug { "action=strongest_domains count=#{domains.size}" }
                {
                  success: true,
                  domains: domains.transform_values { |v| v.round(4) },
                  count:   domains.size
                }
              end

              def weakest_domains(count: 5, **)
                domains = efficacy_model.weakest_domains(count)
                log.debug { "action=weakest_domains count=#{domains.size}" }
                {
                  success: true,
                  domains: domains.transform_values { |v| v.round(4) },
                  count:   domains.size
                }
              end

              def agency_stats(**)
                log.debug { "action=agency_stats domains=#{efficacy_model.domain_count}" }
                { success: true, stats: efficacy_model.to_h }
              end
            end
          end
        end
      end
    end
  end
end
