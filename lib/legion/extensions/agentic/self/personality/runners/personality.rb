# frozen_string_literal: true

require 'legion/extensions/agentic/self/personality/helpers/personality_store'

module Legion
  module Extensions
    module Agentic
      module Self
        module Personality
          module Runners
            module Personality
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              extend self

              def update_personality(tick_results: {}, **)
                personality_store.update(tick_results: tick_results)
                model = personality_store.model

                {
                  updated:           true,
                  observation_count: model.observation_count,
                  formed:            model.formed?,
                  profile:           model.profile,
                  dominant_trait:    model.dominant_trait
                }
              end

              def personality_profile(**)
                model = personality_store.model
                {
                  traits:       model.profile,
                  formed:       model.formed?,
                  stability:    model.stability,
                  dominant:     model.dominant_trait,
                  observations: model.observation_count,
                  history_size: model.history.size
                }
              end

              def describe_personality(**)
                {
                  description: personality_store.full_description,
                  formed:      personality_store.model.formed?
                }
              end

              def trait_detail(trait:, **)
                model = personality_store.model
                value = model.trait(trait)
                return { trait: trait.to_sym, error: :unknown_trait } unless value

                {
                  trait:       trait.to_sym,
                  value:       value.round(3),
                  level:       model.trait_level(trait),
                  description: model.describe(trait),
                  trend:       model.trend(trait)
                }
              end

              def personality_compatibility(other_profile:, **)
                score = personality_store.compatibility_score(other_profile)
                {
                  compatibility:  score,
                  interpretation: interpret_compatibility(score)
                }
              end

              def personality_stats(**)
                model = personality_store.model
                {
                  observation_count: model.observation_count,
                  formed:            model.formed?,
                  stability:         model.stability,
                  dominant_trait:    model.dominant_trait,
                  profile:           model.profile,
                  history_size:      model.history.size,
                  trait_trends:      Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::TRAITS.to_h { |t| [t, model.trend(t)] }
                }
              end

              private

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
          end
        end
      end
    end
  end
end
