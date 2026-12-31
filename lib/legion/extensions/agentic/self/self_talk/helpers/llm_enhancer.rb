# frozen_string_literal: true

require 'legion/llm'
require 'legion/logging'
require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/extensions/agentic/self/version'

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
              extend Legion::LLM::Helper

              extend self

              def available?(**)
                connected = Legion::LLM.started?
                log.debug { 'action=inference status=skipped reason=not_connected' } unless connected
                connected
              end

              def generate_turn(voice_type:, topic:, prior_turns:, **)
                return unless available?

                prompt = build_generate_turn_prompt(voice_type: voice_type, topic: topic, prior_turns: prior_turns)
                log.unknown 'action=gaia_llm_call source=lex-agentic-self operation=generate_turn api=chat ' \
                            "input_bytes=#{prompt.bytesize} " \
                            "system_bytes=#{Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer::SYSTEM_PROMPT.bytesize} " \
                            "prior_turns=#{prior_turns.size}"
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond)
                # rubocop:disable-next Legion/HelperMigration/DirectLlm -- Published 0.16.41 helper cannot preserve these request controls.
                response = Legion::LLM.chat(message: prompt, **request_options(operation: :generate_turn))
                elapsed = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond) - started
                unless Legion::Extensions::Agentic::Self::Helpers::Validation.completed_assistant_text?(response: response)
                  log.warn { "action=generate_turn status=rejected reason=no_completed_text elapsed_ms=#{elapsed}" }
                  return
                end

                text = response.message[:content].strip
                result = parse_generate_turn_response(text)
                log.debug { "action=generate_turn accepted=#{!result.nil?} response_bytes=#{text.bytesize} elapsed_ms=#{elapsed}" }
                result
              rescue StandardError => e
                handle_exception(e, level: :warn, handled: false, operation: :generate_turn)
                raise
              end

              def summarize_dialogue(topic:, turns:, **)
                return unless available?

                prompt = build_summarize_dialogue_prompt(topic: topic, turns: turns)
                log.unknown 'action=gaia_llm_call source=lex-agentic-self operation=summarize_dialogue api=chat ' \
                            "input_bytes=#{prompt.bytesize} " \
                            "system_bytes=#{Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer::SYSTEM_PROMPT.bytesize} " \
                            "turns=#{turns.size}"
                started = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond)
                # rubocop:disable-next Legion/HelperMigration/DirectLlm -- Published 0.16.41 helper cannot preserve these request controls.
                response = Legion::LLM.chat(message: prompt, **request_options(operation: :summarize_dialogue))
                elapsed = ::Process.clock_gettime(::Process::CLOCK_MONOTONIC, :millisecond) - started
                unless Legion::Extensions::Agentic::Self::Helpers::Validation.completed_assistant_text?(response: response)
                  log.warn { "action=summarize_dialogue status=rejected reason=no_completed_text elapsed_ms=#{elapsed}" }
                  return
                end

                text = response.message[:content].strip
                result = parse_summarize_dialogue_response(text)
                log.debug { "action=summarize_dialogue accepted=#{!result.nil?} response_bytes=#{text.bytesize} elapsed_ms=#{elapsed}" }
                result
              rescue StandardError => e
                handle_exception(e, level: :warn, handled: false, operation: :summarize_dialogue)
                raise
              end

              def request_options(operation:, **)
                client = "lex-agentic-self/#{Legion::Extensions::Agentic::Self::VERSION}"
                caller = {
                  extension: 'lex-agentic-self', mode: :self_talk, phase: 'self_talk', operation: operation,
                  class: name, client: client, user_agent: client,
                  requested_by: { type: :service, identity: 'gaia:mind', credential: :internal }
                }
                { system: Legion::Extensions::Agentic::Self::SelfTalk::Helpers::LlmEnhancer::SYSTEM_PROMPT, caller: caller, debate: false, tools: [], tool_choice: { mode: :none } }
              end

              def build_generate_turn_prompt(voice_type:, topic:, prior_turns:, **)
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

              def parse_generate_turn_response(text)
                position_match = text.match(/POSITION:\s*(support|oppose|question|clarify)/i)
                content_match  = text.match(/CONTENT:\s*(.+)/im)

                return nil unless position_match && content_match

                position = position_match.captures.first.strip.downcase.to_sym
                content  = content_match.captures.first.strip

                { content: content, position: position }
              end

              def build_summarize_dialogue_prompt(topic:, turns:, **)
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

              def parse_summarize_dialogue_response(text)
                recommendation_match = text.match(/RECOMMENDATION:\s*(support|oppose|abstain)/i)
                summary_match        = text.match(/SUMMARY:\s*(.+)/im)

                return nil unless recommendation_match && summary_match

                recommendation = recommendation_match.captures.first.strip.downcase.to_sym
                summary        = summary_match.captures.first.strip

                { summary: summary, recommendation: recommendation }
              end
            end
          end
        end
      end
    end
  end
end
