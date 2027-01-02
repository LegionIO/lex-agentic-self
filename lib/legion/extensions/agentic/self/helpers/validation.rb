# frozen_string_literal: true

require 'legion/extensions/agentic/self/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module Helpers
          # Validate supplied measurements, limits and replies before changing state.
          # No defaults are merged here and the supplied values remain untouched.
          module Validation
            class << self
              # A partial provider reply can already contain every expected label.
              def completed_assistant_text?(response:, **)
                return false unless response.is_a?(Legion::LLM::Inference::Response) && completed_tool_results?(response.tools)
                return false unless response.stop.is_a?(Hash) && %i[end_turn stop_sequence].include?(response.stop[:reason])
                return false unless response.message.is_a?(Hash) && response.message[:role] == :assistant

                text = response.message[:content]
                text.is_a?(String) && text.valid_encoding? && (text.encoding == Encoding::UTF_8 || text.ascii_only?) && !text.strip.empty?
              end

              # Core owns tool execution. Only completed server tool records may
              # accompany the final answer; pending client calls remain unfinished.
              def completed_tool_results?(tools)
                tools.is_a?(Array) && tools.all? do |tool|
                  tool.is_a?(Legion::Extensions::Llm::Canonical::ToolCall) &&
                    %i[special registry extension mcp].include?(tool.source) &&
                    %i[success error].include?(tool.status) && !tool.result.nil?
                end
              end

              def initiative!(values:, **)
                raise ArgumentError, 'agentic.self.initiative must be a hash' unless values.is_a?(Hash)

                bounds = Legion::Extensions::Agentic::Self::INITIATIVE_BOUNDS
                bounded!(values, bounds, :max_needs, :max_history, :max_options, :max_support)
                %i[min_explicit_support min_inferred_support].each do |key|
                  integer!(values, key, bounds[key]..values[:max_support])
                end
                fractions!(values, :clarification_weight)
                raise ArgumentError, 'clarifications_enabled must be boolean' unless [true, false].include?(values[:clarifications_enabled])

                nil
              end

              def competence!(values:, **)
                raise ArgumentError, 'agentic.self.competence must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_history, 1..Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::MAX_HISTORY)
                integer!(values, :max_methods, 1..Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::MAX_CAPABILITIES)
                integer!(values, :max_knowledge_domains, 0..)
                fractions!(values, :initial_depth, :initial_breadth, :knowledge_gap_threshold)
                thresholds!(values, :knowledge_thresholds, :aware, :familiar, :expert)
                thresholds!(values, :confidence_thresholds, :low, :moderate, :high, :very_high)
                thresholds!(values, :calibration_thresholds, :excellent, :good, :fair, :poor)
                fractions!(values, :floor, :initial, :ceiling, :calibration_alpha, :calibration_tolerance, :overconfidence,
                           :developing_at, :competent_at, :expert_at)
                numeric!(values, :underconfidence, -1.0..0.0)
                ordered!(values, :floor, :initial, :ceiling)
                ordered!(values, :developing_at, :competent_at, :expert_at)
                raise ArgumentError, 'calibration_alpha must be positive' unless values[:calibration_alpha].positive?

                nil
              end

              def identity!(values:, **)
                raise ArgumentError, 'agentic.self.identity must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_history, 1..Legion::Extensions::Agentic::Self::IDENTITY_HISTORY_LIMIT)
                integer!(values, :trend_window, 2..Legion::Extensions::Agentic::Self::IDENTITY_HISTORY_LIMIT)
                fractions!(values, :initial_mean, :initial_variance, :empty_entropy)
                fractions!(values, :observation_alpha, :minimum_sigma, :low_entropy, :high_entropy, :trend_delta)
                numeric!(values, :deviation_scale, 0.0..)
                %i[observation_alpha minimum_sigma deviation_scale].each do |key|
                  raise ArgumentError, "#{key} must be positive" unless values[key].positive?
                end
                ordered!(values, :low_entropy, :high_entropy)
                milestones!(values, :developing_at, :established_at, :mature_at)
                nil
              end

              def metacognition!(values:, **)
                raise ArgumentError, 'agentic.self.metacognition must be a hash' unless values.is_a?(Hash)

                %i[max_snapshots history_limit health_trend_limit active_drive_limit].each { |key| integer!(values, key, 0..) }
                numeric!(values, :snapshot_ttl, 0.0..)
                fractions!(values, :initial_health_score)
                thresholds!(values, :health_thresholds, :degraded, :fair, :good, :excellent)
                nil
              end

              def tick_metrics!(values:, **)
                raise ArgumentError, 'agentic.self.tick_metrics must be a hash' unless values.is_a?(Hash)

                %i[novelty_scale mesh_scale empathy_scale conflict_scale partner_message_minimum].each { |key| integer!(values, key, 1..) }
                nil
              end

              def personality!(values:, **)
                raise ArgumentError, 'agentic.self.personality must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_history, 1..Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::MAX_HISTORY)
                integer!(values, :formation_threshold, 1..)
                integer!(values, :trend_window, 2..Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::MAX_HISTORY)
                integer!(values, :min_samples, 2..values[:trend_window])
                thresholds!(values, :compatibility_thresholds, :divergent, :neutral, :compatible, :highly_compatible)
                fractions!(values, :default_trait_value, :trait_alpha, :partner_signal_threshold, :low_threshold, :high_threshold, :trend_delta)
                ordered!(values, :low_threshold, :high_threshold)
                numeric!(values, :stability_scale, 0.0..)
                weights!(values, :signal_weights, Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::SIGNAL_MAP.keys)
                weights!(values, :partner_weights, Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::PARTNER_SIGNAL_MAP.keys)
                nil
              end

              def reflection!(values:, **)
                raise ArgumentError, 'agentic.self.reflection must be a hash' unless values.is_a?(Hash)
                raise ArgumentError, 'reflection enhance must be boolean' unless [true, false].include?(values[:enhance])

                bounded!(values, Legion::Extensions::Agentic::Self::DREAM_BOUNDS, :dream_item_limit, :dream_item_bytes)
                fractions!(values, :initial_category_score)
                integer!(values, :recent_limit, 0..)
                thresholds!(values, :drop_thresholds, :notable, :significant, :critical)
                weights!(values, :severity_weights, Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::SEVERITIES)
                window_limit = Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::METRIC_WINDOW_SIZE
                integer!(values, :max_reflections, 1..Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::MAX_REFLECTIONS)
                integer!(values, :metric_window_size, 1..window_limit)
                integer!(values, :mode_oscillation, 1..)
                integer!(values, :trend_samples, 1..window_limit)
                integer!(values, :min_trust_samples, 2..window_limit)
                fractions!(values, :prediction_confidence_low, :prediction_drop, :curiosity_resolution_low, :curiosity_resolution_high,
                           :emotion_instability, :emotion_flatness, :trust_drop, :memory_decay_high, :budget_utilization, :curiosity_penalty)
                ordered!(values, :curiosity_resolution_low, :curiosity_resolution_high)
                raise ArgumentError, 'emotion thresholds overlap' unless values[:emotion_instability] < 1.0 - values[:emotion_flatness]

                weights!(values, :health_weights, Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::CATEGORIES - [:mode_patterns])
                nil
              end

              def relationship_arc!(values:, **)
                raise ArgumentError, 'agentic.self.relationship_arc must be a hash' unless values.is_a?(Hash)

                integer!(values, :max_milestones, 1..Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::MAX_MILESTONES)
                milestones!(values, :developing_at, :established_at, :deepening_at)
                stages!(values[:chapter_stages])
                fields = %i[attachment_strength reciprocity_balance communication_consistency]
                weights!(values, :health_weights, fields)
                fractions_map!(values, :health_baselines, fields)
                nil
              end

              def stages!(stages)
                chapters = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::CHAPTERS.drop(1)
                order = Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::BOND_STAGE_ORDER
                raise ArgumentError, 'invalid chapter_stages' unless stages.is_a?(Hash) && (stages.keys - chapters).empty?

                ranks = chapters.map { |name| order.index { |stage| stage.to_s == stages[name].to_s } }
                raise ArgumentError, 'invalid bond stage order' unless ranks.none?(&:nil?) && ranks.each_cons(2).all? { |left, right| left <= right }
              end

              def bounded!(values, bounds, *keys)
                keys.each { |key| integer!(values, key, 1..bounds[key]) }
              end

              def milestones!(values, *keys)
                keys.each { |key| integer!(values, key, 1..) }
                ordered!(values, *keys)
              end

              def integer!(values, key, range)
                value = values[key]
                return if value.is_a?(Integer) && value.to_f.finite? && range.cover?(value)

                raise ArgumentError, "#{key} must be an integer in #{range}"
              end

              def numeric!(values, key, range)
                value = values[key]
                return if (value.is_a?(Float) || value.is_a?(Integer)) && value.to_f.finite? && range.cover?(value)

                raise ArgumentError, "#{key} must be a finite number in #{range}"
              end

              def fractions!(values, *keys)
                keys.each { |key| numeric!(values, key, 0.0..1.0) }
              end

              def ordered!(values, *keys)
                return if values.values_at(*keys).each_cons(2).all? { |left, right| left < right }

                raise ArgumentError, "#{keys.join(', ')} must be strictly increasing"
              end

              def fractions_map!(values, key, expected)
                entries = values[key]
                raise ArgumentError, "invalid #{key}" unless entries.is_a?(Hash) && (entries.keys - expected).empty?

                fractions!(entries, *expected)
              end

              def thresholds!(values, key, *labels)
                fractions_map!(values, key, labels)
                ordered!(values[key], *labels)
              end

              def weights!(values, key, expected)
                fractions_map!(values, key, expected)
                raise ArgumentError, "#{key} requires a positive weight" unless values[key].values.any?(&:positive?)
              end
            end
          end
        end
      end
    end
  end
end
