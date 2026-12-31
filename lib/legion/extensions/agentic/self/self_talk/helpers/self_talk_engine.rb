# frozen_string_literal: true

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfTalk
          module Helpers
            module DialogueState
              include Legion::Logging::Helper

              def engine
                @engine ||= Legion::Extensions::Agentic::Self::SelfTalk::Helpers::SelfTalkEngine.new
              end

              def resolve_turn_content(voice_data, dialogue_data)
                prior_turns = build_prior_turns(dialogue_data)
                if Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer.available?
                  llm_result = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer.generate_turn(
                    voice_type:  voice_data.voice_type,
                    topic:       dialogue_data.topic,
                    prior_turns: prior_turns
                  )
                  return [llm_result, :llm] if llm_result
                end
                [mechanical_turn_content(voice_data.voice_type, dialogue_data.topic), :mechanical]
              end

              def build_prior_turns(dialogue_data)
                dialogue_data.turns.map do |t|
                  speaking_voice = engine.voices[t.voice_id]
                  { voice_id: t.voice_id, voice_name: speaking_voice&.name || t.voice_id,
                    position: t.position, content: t.content }
                end
              end

              def mechanical_turn_content(voice_type, _topic)
                bank = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOICE_BANK.fetch(voice_type.to_sym, Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOICE_BANK_GENERIC)
                bank.sample
              end

              def generate_summary_for_dialogue(dialogue_id)
                dialogue_data = engine.dialogues[dialogue_id]
                return mechanical_summary(nil) unless dialogue_data

                if Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer.available?
                  turns = dialogue_data.turns.map do |t|
                    speaking_voice = engine.voices[t.voice_id]
                    {
                      voice_id:   t.voice_id,
                      voice_name: speaking_voice&.name || t.voice_id,
                      position:   t.position,
                      content:    t.content
                    }
                  end

                  llm_result = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer.summarize_dialogue(
                    topic: dialogue_data.topic,
                    turns: turns
                  )
                  return llm_result[:summary] if llm_result
                end

                mechanical_summary(dialogue_data)
              end

              def mechanical_summary(dialogue_data)
                turns = dialogue_data&.turns || []
                voices = turns.filter_map { |t| t.respond_to?(:voice_id) ? engine.voices[t.voice_id]&.name || t.voice_id : t[:voice_id] }.uniq
                positions = turns.filter_map { |t| t.respond_to?(:position) ? t.position : t[:position] }.tally
                dominant = positions.max_by { |_, count| count }&.first
                "#{turns.size} turns across #{voices.join(', ')} voices. Dominant position: #{dominant || 'none'}."
              end
            end

            class SelfTalkEngine
              include Legion::Logging::Helper

              attr_reader :voices, :dialogues

              def initialize
                @voices    = {}
                @dialogues = {}
              end

              def register_voice(name:, voice_type:, volume: Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::DEFAULT_VOLUME,
                                 bias_direction: nil, **)
                log.debug { "action=register_voice existing=#{@voices.size}" }
                return { registered: false, reason: :max_voices } if @voices.size >= Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::MAX_VOICES
                unless Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOICE_TYPES.include?(voice_type)
                  return { registered: false, reason: :unknown_type }
                end

                voice = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::InnerVoice.new(
                  name:           name,
                  voice_type:     voice_type,
                  volume:         volume,
                  bias_direction: bias_direction
                )
                @voices[voice.id] = voice
                { registered: true, voice: voice.to_h }
              end

              def start_dialogue(topic:, **)
                log.debug { "action=start_dialogue existing=#{@dialogues.size}" }
                prune_dialogues_if_needed
                dialogue = Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Dialogue.new(topic: topic)
                @dialogues[dialogue.id] = dialogue
                { started: true, dialogue: dialogue.to_h }
              end

              def add_turn(dialogue_id:, voice_id:, content:, position: :clarify, strength: 0.5, **)
                log.debug { 'action=add_dialogue_turn' }
                dialogue = @dialogues[dialogue_id]
                return { added: false, reason: :dialogue_not_found } unless dialogue

                voice = @voices[voice_id]
                return { added: false, reason: :voice_not_found } unless voice
                return { added: false, reason: :voice_inactive } unless voice.active

                turn = dialogue.add_turn!(
                  voice_id: voice_id,
                  content:  content,
                  position: position,
                  strength: strength
                )
                return { added: false, reason: :limit_reached_or_closed } unless turn

                { added: true, turn: turn.to_h }
              end

              def conclude_dialogue(dialogue_id:, summary:, **)
                dialogue = @dialogues[dialogue_id]
                return { concluded: false, reason: :not_found } unless dialogue

                result = dialogue.conclude!(summary)
                { concluded: result, dialogue_id: dialogue_id }
              end

              def deadlock_dialogue(dialogue_id:, **)
                dialogue = @dialogues[dialogue_id]
                return { deadlocked: false, reason: :not_found } unless dialogue

                result = dialogue.deadlock!
                { deadlocked: result, dialogue_id: dialogue_id }
              end

              def active_dialogues
                @dialogues.values.select(&:active?)
              end

              def concluded_dialogues
                @dialogues.values.select(&:concluded?)
              end

              def dominant_voice
                active = @voices.values.select(&:active)
                return nil if active.empty?

                active.max_by(&:volume)
              end

              def quietest_voice
                active = @voices.values.select(&:active)
                return nil if active.empty?

                active.min_by(&:volume)
              end

              def voice_balance
                return {} if @voices.empty?

                total = @voices.values.sum(&:volume)
                @voices.transform_values do |v|
                  total.positive? ? (v.volume / total).round(10) : 0.0
                end
              end

              def amplify_voice(voice_id:, amount: Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOLUME_BOOST, **)
                voice = @voices[voice_id]
                return { amplified: false, reason: :not_found } unless voice

                voice.amplify!(amount)
                { amplified: true, voice_id: voice_id, volume: voice.volume.round(10) }
              end

              def dampen_voice(voice_id:, amount: Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::VOLUME_DECAY, **)
                voice = @voices[voice_id]
                return { dampened: false, reason: :not_found } unless voice

                voice.dampen!(amount)
                { dampened: true, voice_id: voice_id, volume: voice.volume.round(10) }
              end

              def dialogue_report(dialogue_id:, **)
                dialogue = @dialogues[dialogue_id]
                return { found: false } unless dialogue

                positions = dialogue.voice_positions.transform_keys do |vid|
                  @voices[vid]&.name || vid
                end

                {
                  found:           true,
                  dialogue:        dialogue.to_h,
                  voice_positions: positions
                }
              end

              def to_h
                {
                  voice_count:           @voices.size,
                  dialogue_count:        @dialogues.size,
                  active_dialogue_count: active_dialogues.size,
                  dominant_voice:        dominant_voice&.to_h,
                  quietest_voice:        quietest_voice&.to_h,
                  voice_balance:         voice_balance
                }
              end

              def prune_dialogues_if_needed
                return unless @dialogues.size >= Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::MAX_DIALOGUES

                oldest_key = @dialogues.min_by { |_, d| d.created_at }&.first
                @dialogues.delete(oldest_key) if oldest_key
              end
            end
          end
        end
      end
    end
  end
end
