# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Agency
          module Helpers
            module EfficacyState
              include Legion::Logging::Helper

              def efficacy_model
                @efficacy_model ||= begin
                  log.debug { 'action=initialize_efficacy_model' }
                  Legion::Extensions::Agentic::Self::Agency::Helpers::EfficacyModel.new
                end
              end
            end

            class EfficacyModel
              include Legion::Logging::Helper

              attr_reader :domains, :history

              def initialize
                @domains = {}
                @history = []
              end

              def efficacy_for(domain)
                @domains[domain] ||= Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::DEFAULT_EFFICACY
                @domains[domain]
              end

              def efficacy_label(domain)
                value = efficacy_for(domain)
                Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_LABELS.each do |range, label|
                  return label if range.cover?(value)
                end
                :uncertain
              end

              def record_outcome(event)
                log.debug { "action=record_outcome retained=#{@history.size}" }
                @history << event
                update_efficacy(event)
                trim_history
                event
              end

              def decay_all
                log.debug { "action=decay_efficacy domains=#{@domains.size}" }
                @domains.each_key do |domain|
                  current = @domains[domain]
                  diff = Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::DEFAULT_EFFICACY - current
                  @domains[domain] = (current + (diff * Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::DECAY_RATE)).clamp(
                    Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_FLOOR, Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_CEILING
                  )
                end
                trim_domains
              end

              def domain_history(domain)
                @history.select { |e| e.domain == domain }
              end

              def success_rate(domain)
                events = domain_history(domain)
                return 0.0 if events.empty?

                successes = events.count(&:success?)
                successes.to_f / events.size
              end

              def strongest_domains(count = 5)
                @domains.sort_by { |_, v| -v }.first(count).to_h
              end

              def weakest_domains(count = 5)
                @domains.sort_by { |_, v| v }.first(count).to_h
              end

              def overall_efficacy
                return Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::DEFAULT_EFFICACY if @domains.empty?

                @domains.values.sum / @domains.size
              end

              def domain_count
                @domains.size
              end

              def to_h
                {
                  domain_count:     @domains.size,
                  overall_efficacy: overall_efficacy.round(4),
                  history_size:     @history.size,
                  domains:          @domains.transform_values { |v| v.round(4) }
                }
              end

              def update_efficacy(event)
                domain = event.domain
                current = efficacy_for(domain)
                delta = compute_delta(event)

                new_value = current + (Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_ALPHA * delta)
                @domains[domain] = new_value.clamp(Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_FLOOR, Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_CEILING)
              end

              def compute_delta(event)
                base = event.attributed_magnitude
                multiplier = source_multiplier(event.source)

                if event.success?
                  base * multiplier * Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::MASTERY_BOOST / Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_ALPHA
                else
                  -base * multiplier * Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::FAILURE_PENALTY / Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::EFFICACY_ALPHA
                end
              end

              def source_multiplier(source)
                case source
                when :mastery       then 1.0
                when :vicarious     then Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::VICARIOUS_MULTIPLIER
                when :persuasion    then Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::PERSUASION_MULTIPLIER
                when :physiological then Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::PHYSIOLOGICAL_MULTIPLIER
                else 0.5
                end
              end

              def trim_history
                return unless @history.size > Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::MAX_TOTAL_HISTORY

                @history.shift(@history.size - Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::MAX_TOTAL_HISTORY)
              end

              def trim_domains
                return unless @domains.size > Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::MAX_DOMAINS

                sorted = @domains.sort_by { |_, v| (v - Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::DEFAULT_EFFICACY).abs }
                excess = @domains.size - Legion::Extensions::Agentic::Self::Agency::Helpers::Constants::MAX_DOMAINS
                sorted.first(excess).map(&:first).each { |domain| @domains.delete(domain) }
              end
            end
          end
        end
      end
    end
  end
end
