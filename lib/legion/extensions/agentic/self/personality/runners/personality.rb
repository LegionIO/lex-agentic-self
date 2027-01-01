# frozen_string_literal: true

require 'legion/logging'

require 'legion/extensions/agentic/self/personality/helpers/personality_store'

module Legion
  module Extensions
    module Agentic
      module Self
        module Personality
          module Runners
            module Personality
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              extend self

              def update_personality(tick_results: {}, **)
                changed = personality_store.update(tick_results: tick_results)
                model = personality_store.model

                log.debug { "action=update_personality observations=#{model.observation_count} formed=#{model.formed?}" }
                {
                  success:           true,
                  updated:           true,
                  changed:           changed,
                  observation_count: model.observation_count,
                  formed:            model.formed?,
                  profile:           model.profile,
                  dominant_trait:    model.dominant_trait
                }
              end

              def personality_profile(**)
                model = personality_store.model
                log.debug { "action=personality_profile observations=#{model.observation_count} formed=#{model.formed?}" }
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
                log.debug { "action=describe_personality formed=#{personality_store.model.formed?}" }
                {
                  description: personality_store.full_description,
                  formed:      personality_store.model.formed?
                }
              end

              def trait_detail(trait:, **)
                model = personality_store.model
                value = model.trait(trait)
                unless value
                  log.debug { 'action=trait_detail status=skipped reason=unknown_trait' }
                  return { trait: trait.to_sym, error: :unknown_trait }
                end

                log.debug { 'action=trait_detail status=found' }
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
                log.debug { "action=personality_compatibility measured=#{score.is_a?(Numeric)}" }
                {
                  compatibility:  score,
                  interpretation: interpret_compatibility(score)
                }
              end

              def personality_stats(**)
                model = personality_store.model
                log.debug { "action=personality_stats history=#{model.history.size} observations=#{model.observation_count}" }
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

              include Legion::Extensions::Agentic::Self::Personality::Helpers::ProfileState
            end
          end
        end
      end
    end
  end
end
