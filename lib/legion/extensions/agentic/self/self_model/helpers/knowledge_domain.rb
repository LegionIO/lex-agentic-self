# frozen_string_literal: true

require 'legion/extensions/agentic/self/helpers/validation'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfModel
          module Helpers
            class KnowledgeDomain
              attr_reader :id, :name, :depth, :breadth, :confidence, :last_accessed

              def initialize(id:, name:, depth: Legion::Extensions::Agentic::Self.settings[:competence][:initial_depth],
                             breadth: Legion::Extensions::Agentic::Self.settings[:competence][:initial_breadth], **)
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: Legion::Extensions::Agentic::Self.settings[:competence])
                @id            = id
                @name          = name
                @depth         = depth.to_f.clamp(0.0, 1.0)
                @breadth       = breadth.to_f.clamp(0.0, 1.0)
                @last_accessed = nil
                @confidence    = average_score
              end

              def deepen(amount:, **)
                @depth      = (@depth + amount.to_f).clamp(0.0, 1.0)
                @confidence = average_score
              end

              def broaden(amount:, **)
                @breadth    = (@breadth + amount.to_f).clamp(0.0, 1.0)
                @confidence = average_score
              end

              def access!
                @last_accessed = Time.now.utc
              end

              def state(**)
                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                levels = Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::KNOWLEDGE_STATES
                levels.reverse_each.find { |level| level == :ignorant || @confidence >= rules[:knowledge_thresholds][level] }
              end

              def knowledge_label
                rules = Legion::Extensions::Agentic::Self.settings[:competence]
                Legion::Extensions::Agentic::Self::Helpers::Validation.competence!(values: rules)
                levels = Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::CONFIDENCE_LABELS
                levels.reverse_each.find { |level| level == :very_low || @confidence >= rules[:confidence_thresholds][level] }
              end

              def to_h
                {
                  id:              @id,
                  name:            @name,
                  depth:           @depth.round(4),
                  breadth:         @breadth.round(4),
                  confidence:      @confidence.round(4),
                  state:           state,
                  knowledge_label: knowledge_label,
                  last_accessed:   @last_accessed
                }
              end

              private

              def average_score
                (@depth + @breadth) / 2.0
              end
            end
          end
        end
      end
    end
  end
end
