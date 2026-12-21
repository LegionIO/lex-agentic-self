# frozen_string_literal: true

require 'legion/logging'
require 'legion/extensions/agentic/self/version'
require 'timeout'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfTalk
          module Helpers
            module LlmEnhancer
              SYSTEM_PROMPT = <<~PROMPT
                You are an internal cognitive voice in an autonomous AI agent's inner dialogue system.
                When asked to speak as a specific voice type, adopt that perspective fully:
                - critic: skeptical, identifies flaws and risks
                - encourager: supportive, finds reasons for optimism
                - analyst: data-driven, logical, weighs evidence
                - devils_advocate: challenges assumptions, plays the contrarian
                - pragmatist: focuses on what's actionable and achievable
                - visionary: thinks big picture, sees future possibilities
                - caretaker: concerned about wellbeing and sustainability
                - rebel: questions authority, pushes for unconventional approaches
                Be concise (1-3 sentences). Stay in character. Take a clear position.
              PROMPT

              extend Legion::Logging::Helper

              module_function

              # The LLM runtime is supplied by the host. Standalone clients
              # can still use the local dialogue engine without a provider.
              def available?
                Legion.const_defined?(:LLM, false) && Legion::LLM.started?
              rescue IOError, SystemCallError, Timeout::Error => e
                handle_exception(e, level: :warn, operation: :self_talk_available)
                false
              end

              def generate_turn(voice_type:, topic:, prior_turns:, **)
                return unless available?

                prompt = build_generate_turn_prompt(voice_type: voice_type, topic: topic, prior_turns: prior_turns)
                text = request(prompt: prompt, operation: :generate_turn)
                parse_generate_turn_response(text) if text
              end

              def summarize_dialogue(topic:, turns:, **)
                return unless available?

                prompt = build_summarize_dialogue_prompt(topic: topic, turns: turns)
                text = request(prompt: prompt, operation: :summarize_dialogue)
                parse_summarize_dialogue_response(text) if text
              end

              def request(prompt:, operation:)
                client = "lex-agentic-self/#{Legion::Extensions::Agentic::Self::VERSION}"
                caller = {
                  extension: 'lex-agentic-self', mode: :self_talk, phase: 'self_talk',
                  class: name, client: client, user_agent: client,
                  requested_by: { type: :service, identity: 'gaia:mind', credential: :internal }
                }
                response = Legion::LLM.chat(
                  message: prompt, system: SYSTEM_PROMPT, caller: caller, debate: false,
                  tools: [], tool_choice: { mode: :none }
                )
                text = response&.message&.dig(:content)
                text.strip if text.is_a?(String) && !text.strip.empty?
              rescue IOError, SystemCallError, Timeout::Error, Legion::LLM::LLMError => e
                handle_exception(e, level: :warn, operation: operation)
                nil
              end
              private_class_method :request

              def build_generate_turn_prompt(voice_type:, topic:, prior_turns:)
                prior_lines = prior_turns.map do |t|
                  "[#{t[:voice_name] || t[:voice_id]}] (#{t[:position]}): #{t[:content]}"
                end.join("\n")

                prior_section = prior_lines.empty? ? '(no prior turns)' : prior_lines

                <<~PROMPT
                  Topic: #{topic}
                  You are speaking as: #{voice_type}

                  Previous turns in this dialogue:
                  #{prior_section}

                  Respond in character. Format EXACTLY as:
                  POSITION: support | oppose | question | clarify
                  CONTENT: <your 1-3 sentence response>
                PROMPT
              end
              private_class_method :build_generate_turn_prompt

              def parse_generate_turn_response(text)
                position_match = text.match(/POSITION:\s*(support|oppose|question|clarify)/i)
                content_match  = text.match(/CONTENT:\s*(.+)/im)

                return nil unless position_match && content_match

                position = position_match.captures.first.strip.downcase.to_sym
                content  = content_match.captures.first.strip

                { content: content, position: position }
              end
              private_class_method :parse_generate_turn_response

              def build_summarize_dialogue_prompt(topic:, turns:)
                turn_lines = turns.map do |t|
                  "[#{t[:voice_name] || t[:voice_id]}] (#{t[:position]}): #{t[:content]}"
                end.join("\n")

                <<~PROMPT
                  Topic: #{topic}

                  Dialogue turns:
                  #{turn_lines}

                  Synthesize this dialogue into a conclusion. Format EXACTLY as:
                  RECOMMENDATION: support | oppose | abstain
                  SUMMARY: <2-3 sentence synthesis of the key points and conclusion>
                PROMPT
              end
              private_class_method :build_summarize_dialogue_prompt

              def parse_summarize_dialogue_response(text)
                recommendation_match = text.match(/RECOMMENDATION:\s*(support|oppose|abstain)/i)
                summary_match        = text.match(/SUMMARY:\s*(.+)/im)

                return nil unless recommendation_match && summary_match

                recommendation = recommendation_match.captures.first.strip.downcase.to_sym
                summary        = summary_match.captures.first.strip

                { summary: summary, recommendation: recommendation }
              end
              private_class_method :parse_summarize_dialogue_response
            end
          end
        end
      end
    end
  end
end
