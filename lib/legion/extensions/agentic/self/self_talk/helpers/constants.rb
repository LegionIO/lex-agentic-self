# frozen_string_literal: true

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfTalk
          module Helpers
            module Constants
              MAX_VOICES           = 10
              MAX_DIALOGUES        = 200
              MAX_TURNS_PER_DIALOGUE = 50
              DEFAULT_VOLUME       = 0.5
              VOLUME_BOOST         = 0.1
              VOLUME_DECAY         = 0.05

              VOICE_TYPES = %i[
                critic
                encourager
                analyst
                devils_advocate
                pragmatist
                visionary
                caretaker
                rebel
              ].freeze

              DIALOGUE_STATUSES = %i[open concluded deadlocked abandoned].freeze

              DOMINANCE_LABELS = {
                (0.8..1.0)  => :commanding,
                (0.6...0.8) => :assertive,
                (0.4...0.6) => :balanced,
                (0.2...0.4) => :quiet,
                (0.0...0.2) => :silent
              }.freeze

              CONSENSUS_LABELS = {
                (0.8..1.0)  => :unanimous,
                (0.6...0.8) => :agreement,
                (0.4...0.6) => :mixed,
                (0.2...0.4) => :disagreement,
                (0.0...0.2) => :conflict
              }.freeze

              VOICE_BANK = {
                critic:     [
                  { content: 'What could go wrong with this approach?', position: :challenge },
                  { content: 'Are we overlooking any risks here?', position: :challenge },
                  { content: 'This needs more careful consideration.', position: :caution }
                ],
                advocate:   [
                  { content: 'This aligns with our core values.', position: :support },
                  { content: 'The potential benefits outweigh the risks.', position: :support },
                  { content: 'We should move forward with this.', position: :affirm }
                ],
                explorer:   [
                  { content: 'What alternatives have we not considered?', position: :explore },
                  { content: 'There may be an unconventional approach here.', position: :explore },
                  { content: 'Let us examine this from another angle.', position: :clarify }
                ],
                pragmatist: [
                  { content: 'What is the simplest path forward?', position: :simplify },
                  { content: 'Focus on what is actionable now.', position: :prioritize },
                  { content: 'We need concrete next steps.', position: :clarify }
                ]
              }.freeze

              VOICE_BANK_GENERIC = [
                { content: 'Let us think this through carefully.', position: :clarify },
                { content: 'More reflection is needed on this topic.', position: :clarify },
                { content: 'What do we know for certain here?', position: :clarify }
              ].freeze

              extend self

              def dominance_label(volume)
                Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::DOMINANCE_LABELS.each { |range, label| return label if range.cover?(volume) }
                :silent
              end

              def consensus_label(score)
                Legion::Extensions::Agentic::Self::SelfTalk::Helpers::Constants::CONSENSUS_LABELS.each { |range, label| return label if range.cover?(score) }
                :conflict
              end
            end
          end
        end
      end
    end
  end
end
