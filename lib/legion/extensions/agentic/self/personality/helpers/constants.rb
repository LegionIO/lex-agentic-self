# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Self
        module Personality
          module Helpers
            module Constants
              # The Big Five personality dimensions (OCEAN)
              TRAITS = %i[openness conscientiousness extraversion agreeableness neuroticism].freeze

              # Starting values — neutral personality (0.5 = average on each trait)
              DEFAULT_TRAIT_VALUE = 0.5

              # Maximum trait history entries
              MAX_HISTORY = 200

              # Trait descriptors for each level
              TRAIT_DESCRIPTORS = {
                openness:          {
                  high: 'highly curious and open to new experiences',
                  mid:  'moderately exploratory',
                  low:  'preferring familiar approaches and known domains'
                },
                conscientiousness: {
                  high: 'very reliable, consistent, and detail-oriented',
                  mid:  'reasonably organized and dependable',
                  low:  'flexible but sometimes inconsistent'
                },
                extraversion:      {
                  high: 'socially engaged, frequently communicating with other agents',
                  mid:  'balanced between collaboration and independent work',
                  low:  'preferring independent work with minimal social interaction'
                },
                agreeableness:     {
                  high: 'cooperative, trusting, and conflict-averse',
                  mid:  'balanced between cooperation and independent judgment',
                  low:  'assertive and willing to challenge others'
                },
                neuroticism:       {
                  high: 'emotionally sensitive, prone to anxiety under stress',
                  mid:  'moderately resilient to emotional fluctuation',
                  low:  'emotionally stable and stress-resistant'
                }
              }.freeze

              # Signal names, traits and directions define the interpretation of stored measurements.
              SIGNAL_MAP = {
                curiosity_intensity:   %i[openness positive].freeze,
                novel_domains:         %i[openness positive].freeze,
                prediction_accuracy:   %i[conscientiousness positive].freeze,
                habit_automatic_ratio: %i[conscientiousness positive].freeze,
                error_rate:            %i[conscientiousness negative].freeze,
                mesh_message_count:    %i[extraversion positive].freeze,
                empathy_model_count:   %i[extraversion positive].freeze,
                cooperation_ratio:     %i[agreeableness positive].freeze,
                trust_extension_rate:  %i[agreeableness positive].freeze,
                conflict_frequency:    %i[agreeableness negative].freeze,
                emotional_volatility:  %i[neuroticism positive].freeze,
                anxiety_frequency:     %i[neuroticism positive].freeze,
                mood_stability:        %i[neuroticism negative].freeze
              }.freeze

              PARTNER_SIGNAL_MAP = {
                partner_engagement_frequency: %i[extraversion positive].freeze,
                partner_direct_address_ratio: %i[agreeableness positive].freeze,
                partner_content_diversity:    %i[openness positive].freeze,
                partner_consistency:          %i[conscientiousness positive].freeze
              }.freeze
            end
          end
        end
      end
    end
  end
end
