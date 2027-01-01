# frozen_string_literal: true

require 'legion/extensions/agentic/self/self_talk/helpers/self_talk_engine'

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfTalk
          module Runners
            module SelfTalk
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def register_voice(name:, voice_type:, volume: Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::DEFAULT_VOLUME,
                                 bias_direction: nil, **)
                result = engine.register_voice(
                  name:           name,
                  voice_type:     voice_type,
                  volume:         volume,
                  bias_direction: bias_direction
                )
                log.info { "action=register_voice type=#{voice_type} registered=#{result[:registered]}" }
                result.merge(success: result[:registered])
              end

              def start_dialogue(topic:, **)
                result = engine.start_dialogue(topic: topic)
                log.info { "action=start_dialogue id=#{result[:dialogue][:id]}" }
                result.merge(success: result[:started])
              end

              def add_turn(dialogue_id:, voice_id:, content:, position: :clarify, strength: 0.5, **)
                result = engine.add_turn(
                  dialogue_id: dialogue_id,
                  voice_id:    voice_id,
                  content:     content,
                  position:    position,
                  strength:    strength
                )
                log.debug { "[self_talk] add_turn: dialogue=#{dialogue_id} voice=#{voice_id} added=#{result[:added]}" }
                result.merge(success: result[:added])
              end

              def conclude_dialogue(dialogue_id:, summary: nil, **)
                dialogue = engine.dialogues[dialogue_id]
                return { success: false, concluded: false, reason: :not_found } unless dialogue
                return { success: false, concluded: false, dialogue_id: dialogue_id } unless dialogue.active?

                resolved_summary = summary || generate_summary_for_dialogue(dialogue_id)
                result = engine.conclude_dialogue(dialogue_id: dialogue_id, summary: resolved_summary)
                log.info "[self_talk] conclude_dialogue: id=#{dialogue_id} concluded=#{result[:concluded]}"
                result.merge(success: result[:concluded])
              end

              def generate_voice_turn(dialogue_id:, voice_id:, **)
                dialogue_data = engine.dialogues[dialogue_id]
                voice_data    = engine.voices[voice_id]
                return { success: false, generated: false, reason: dialogue_data ? :voice_not_found : :dialogue_not_found } unless dialogue_data && voice_data
                return { success: false, generated: false, reason: :voice_inactive } unless voice_data.active
                unless dialogue_data.active? && dialogue_data.turn_count < Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::MAX_TURNS_PER_DIALOGUE
                  return { success: false, generated: false, reason: :limit_reached_or_closed }
                end

                content, source = resolve_turn_content(voice_data, dialogue_data)
                turn_result = add_turn(
                  dialogue_id: dialogue_id,
                  voice_id:    voice_id,
                  content:     content[:content],
                  position:    content[:position]
                )
                log.debug { "[self_talk] generate_voice_turn: dialogue=#{dialogue_id} voice=#{voice_id} source=#{source}" }
                return { success: false, generated: false, source: source, reason: turn_result[:reason] } unless turn_result[:added]

                { success: true, generated: true, source: source, turn: turn_result[:turn] }
              end

              def deadlock_dialogue(dialogue_id:, **)
                result = engine.deadlock_dialogue(dialogue_id: dialogue_id)
                log.warn "[self_talk] deadlock_dialogue: id=#{dialogue_id} deadlocked=#{result[:deadlocked]}"
                result.merge(success: result[:deadlocked])
              end

              def amplify_voice(voice_id:, amount: Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOLUME_BOOST, **)
                result = engine.amplify_voice(voice_id: voice_id, amount: amount)
                log.debug { "[self_talk] amplify_voice: id=#{voice_id} volume=#{result[:volume]}" }
                result.merge(success: result[:amplified])
              end

              def dampen_voice(voice_id:, amount: Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOLUME_DECAY, **)
                result = engine.dampen_voice(voice_id: voice_id, amount: amount)
                log.debug { "[self_talk] dampen_voice: id=#{voice_id} volume=#{result[:volume]}" }
                result.merge(success: result[:dampened])
              end

              def dialogue_report(dialogue_id:, **)
                result = engine.dialogue_report(dialogue_id: dialogue_id)
                log.debug { "[self_talk] dialogue_report: id=#{dialogue_id} found=#{result[:found]}" }
                result
              end

              def self_talk_status(**)
                summary = engine.to_h
                log.debug { "[self_talk] status: voices=#{summary[:voice_count]} dialogues=#{summary[:dialogue_count]}" }
                summary
              end

              def decay_voices(**)
                decayed = 0
                voice_list = engine.voices.values.select(&:active).map do |voice|
                  voice.dampen!(Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOLUME_DECAY)
                  decayed += 1
                  { id: voice.id, name: voice.name, volume: voice.volume }
                end
                log.debug { "[self-talk] voice decay: decayed=#{decayed} voices" }
                { success: true, decayed: decayed, voices: voice_list }
              end

              VOICE_BANK = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOICE_BANK
              VOICE_BANK_GENERIC = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOICE_BANK_GENERIC

              include Legion::Extensions::Agentic::Self::SelfTalk::Helpers::DialogueState
            end
          end
        end
      end
    end
  end
end
