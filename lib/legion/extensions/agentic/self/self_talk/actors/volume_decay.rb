# frozen_string_literal: true

require 'legion/extensions/actors/every'
require 'legion/extensions/agentic/self/settings'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfTalk
          module Actor
            class VolumeDecay < Legion::Extensions::Actors::Every
              def remote_invocable? = false

              def runner_class
                Legion::Extensions::Agentic::Self::SelfTalk::Runners::SelfTalk
              end

              def runner_function
                log.debug { 'action=select_job function=decay_voices' }
                'decay_voices'
              end

              def time
                policy = Legion::Extensions::Agentic::Self.settings[:self_talk]
                interval = policy[:volume_decay_interval] if policy.is_a?(Hash)
                raise ArgumentError, 'self_talk.volume_decay_interval must be a positive integer' unless interval.is_a?(Integer) && interval.positive?

                interval
              end

              def run_now?
                false
              end

              def use_runner?
                false
              end

              def check_subtask?
                false
              end

              def generate_task?
                false
              end
            end
          end
        end
      end
    end
  end
end
