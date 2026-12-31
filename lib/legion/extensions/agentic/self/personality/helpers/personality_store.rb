# frozen_string_literal: true

require 'legion/logging'

require 'monitor'
require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/extensions/agentic/self/personality/helpers/trait_model'
require 'legion/extensions/agentic/self/tick_metrics'

module Legion
  module Extensions
    module Agentic
      module Self
        module Personality
          module Helpers
            module ProfileState
              include Legion::Logging::Helper

              def personality_store
                Legion::Extensions::Agentic::Self::Personality::Helpers::PersonalityStore.standalone
              end

              def interpret_compatibility(score)
                return :unknown unless score.is_a?(Numeric)

                limits = Legion::Extensions::Agentic::Self.settings[:personality]
                Legion::Extensions::Agentic::Self::Helpers::Validation.personality!(values: limits)
                thresholds = limits[:compatibility_thresholds]
                if score >= thresholds[:highly_compatible]
                  :highly_compatible
                elsif score >= thresholds[:compatible]
                  :compatible
                elsif score >= thresholds[:neutral]
                  :neutral
                elsif score >= thresholds[:divergent]
                  :divergent
                else
                  :incompatible
                end
              end
            end

            class PersonalityStore
              include MonitorMixin
              include Legion::Logging::Helper

              attr_reader :model

              class << self
                attr_reader :standalone
              end

              def initialize(identity: nil, **)
                super()
                @identity = identity
                @model = Legion::Extensions::Agentic::Self::Personality::Helpers::TraitModel.new
              end

              # Unscoped runners and the memory snapshot share a node store.
              # Each authenticated session constructs an independent instance.
              @standalone = new

              def update(tick_results:, **)
                return false unless tick_results.is_a?(Hash)

                scales = Legion::Extensions::Agentic::Self.settings[:tick_metrics]
                Legion::Extensions::Agentic::Self::Helpers::Validation.tick_metrics!(values: scales)
                metrics = Legion::Extensions::Agentic::Self::TickMetrics.extract(tick_results: tick_results)
                changed = synchronize do
                  updated = @model.update(**extract_signals(metrics, scales))
                  partner_signals = extract_partner_signals(tick_results, scales)
                  partner_updated = @model.apply_partner_signals(**partner_signals) unless partner_signals.empty?
                  !updated.nil? || !partner_updated.nil?
                end
                log.debug { "action=update_personality measured=#{metrics.size} changed=#{changed}" }
                changed
              end

              def full_description
                return 'Personality not yet formed — insufficient observations.' unless @model.formed?

                parts = Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::TRAITS.filter_map do |trait|
                  @model.describe(trait)
                end
                "#{parts.join('. ')}."
              end

              def compatibility_score(other_profile)
                return nil unless other_profile.is_a?(Hash)

                baseline = Legion::Extensions::Agentic::Self.settings[:personality][:default_trait_value]
                synchronize do
                  diffs = Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::TRAITS.map do |trait|
                    mine = @model.trait(trait)
                    theirs = other_profile.fetch(trait, baseline)
                    (mine - theirs).abs
                  end
                  avg_diff = diffs.sum / diffs.size.to_f
                  (1.0 - avg_diff).round(3)
                end
              end

              def extract_partner_signals(tick_results, scales)
                counts = partner_records(tick_results)
                return {} if counts.empty?

                {
                  partner_engagement_frequency: partner_engagement_frequency(counts, scales[:partner_message_minimum]),
                  partner_direct_address_ratio: avg_partner_field(counts, :direct_address_ratio),
                  partner_content_diversity:    avg_partner_diversity(counts),
                  partner_consistency:          avg_partner_field(counts, :consistency)
                }.compact
              end

              def partner_records(tick_results)
                social = tick_results[:social] || tick_results[:social_cognition] || {}
                return [] unless Legion::Extensions::Agentic::Self::TickMetrics.usable?(phase: social)

                reputation = social[:reputation_updates] || social[:partners] || {}
                case reputation
                when Array
                  reputation.select { |row| partner_record?(row) }
                when Hash
                  reputation.filter_map { |key, row| row if partner_record?(row, key: key) }
                else
                  []
                end
              end

              def partner_record?(row, key: nil, **)
                return false unless row.is_a?(Hash)
                return true unless @identity
                return false if key && key.to_s != @identity

                (row[:agent_id] || key).to_s == @identity
              end

              def partner_engagement_frequency(counts, minimum)
                messages = counts.filter_map { |row| row[:message_count] }.grep(Integer).reject(&:negative?)
                messages.count { |count| count >= minimum } / messages.size.to_f unless messages.empty?
              end

              def avg_partner_field(counts, key)
                vals = counts.filter_map { |row| row[key] }.select { |v| Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: v) }
                vals.sum / vals.size.to_f if vals.any?
              end

              def avg_partner_diversity(counts)
                avg_partner_field(counts, :topic_diversity) || avg_partner_field(counts, :content_diversity)
              end

              def extract_signals(tick_results, scales)
                signals = {}

                signals[:curiosity_intensity] = extract_curiosity(tick_results)
                signals[:novel_domains] = extract_novelty(tick_results, scales[:novelty_scale])
                signals[:prediction_accuracy] = extract_prediction(tick_results)
                signals[:error_rate] = extract_error_rate(tick_results)
                signals[:mesh_message_count] = extract_mesh(tick_results, scales[:mesh_scale])
                signals[:empathy_model_count] = extract_empathy(tick_results, scales[:empathy_scale])
                signals[:cooperation_ratio] = extract_cooperation(tick_results)
                signals[:conflict_frequency] = extract_conflict(tick_results, scales[:conflict_scale])
                signals[:emotional_volatility] = extract_volatility(tick_results)
                signals[:mood_stability] = extract_mood_stability(tick_results)

                signals.compact
              end

              def extract_curiosity(tick_results)
                tick_results.dig(:working_memory_integration, :curiosity_intensity) ||
                  tick_results.dig(:working_memory_integration, :intensity) ||
                  tick_results.dig(:curiosity, :intensity)
              end

              def extract_novelty(tick_results, scale)
                count = tick_results.dig(:working_memory_integration, :active_count) ||
                        tick_results.dig(:working_memory_integration, :wonder_count) ||
                        tick_results.dig(:curiosity, :wonder_count)
                return nil unless count.is_a?(Numeric)

                count.fdiv(scale).clamp(0.0, 1.0)
              end

              def extract_prediction(tick_results)
                tick_results.dig(:prediction_engine, :accuracy) ||
                  tick_results.dig(:prediction, :accuracy)
              end

              def extract_error_rate(tick_results)
                accuracy = extract_prediction(tick_results)
                return nil unless accuracy.is_a?(Numeric)

                1.0 - accuracy
              end

              def extract_mesh(tick_results, scale)
                count = tick_results.dig(:mesh_interface, :message_count) ||
                        tick_results.dig(:mesh, :message_count)
                return nil unless count.is_a?(Numeric)

                count.fdiv(scale).clamp(0.0, 1.0)
              end

              def extract_empathy(tick_results, scale)
                count = tick_results.dig(:empathy, :model_count)
                return nil unless count.is_a?(Numeric)

                count.fdiv(scale).clamp(0.0, 1.0)
              end

              def extract_cooperation(tick_results)
                tick_results.dig(:empathy, :cooperation_ratio)
              end

              def extract_conflict(tick_results, scale)
                count = tick_results.dig(:conflict, :active_count)
                return nil unless count.is_a?(Numeric)

                count.fdiv(scale).clamp(0.0, 1.0)
              end

              def extract_volatility(tick_results)
                tick_results.dig(:emotional_evaluation, :volatility) ||
                  tick_results.dig(:emotion, :volatility)
              end

              def extract_mood_stability(tick_results)
                tick_results.dig(:mood, :stability) || tick_results.dig(:emotional_evaluation, :stability)
              end
            end
          end
        end
      end
    end
  end
end
