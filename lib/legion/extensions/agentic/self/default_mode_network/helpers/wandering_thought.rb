# frozen_string_literal: true

require 'securerandom'

module Legion
  module Extensions
    module Agentic
      module Self
        module DefaultModeNetwork
          module Helpers
            class WanderingThought
              include Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::Constants

              attr_reader :id, :seed, :association_chain, :domain, :thought_type, :created_at
              attr_accessor :salience

              def initialize(seed:, association_chain:, domain:, thought_type:,
                             salience: Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::Constants::DEFAULT_SALIENCE, **)
                @id               = SecureRandom.uuid
                @seed             = seed
                @association_chain = Array(association_chain)
                @domain           = domain
                @thought_type     = thought_type.to_sym
                @salience         = salience.to_f.clamp(0.0, 1.0)
                @created_at       = Time.now.utc
              end

              def boost_salience(amount = Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::Constants::SALIENCE_ALPHA)
                @salience = [@salience + amount.to_f, 1.0].min
              end

              def decay
                @salience = [@salience - Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::Constants::THOUGHT_DECAY, Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::Constants::THOUGHT_SALIENCE_FLOOR].max
              end

              def faded?
                @salience <= Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::Constants::THOUGHT_SALIENCE_FLOOR
              end

              def label
                Legion::Extensions::Agentic::Self::DefaultModeNetwork::Helpers::Constants::SALIENCE_LABELS.each do |range, lbl|
                  return lbl if range.cover?(@salience)
                end
                :fleeting
              end

              def to_h
                {
                  id:                @id,
                  seed:              @seed,
                  association_chain: @association_chain,
                  domain:            @domain,
                  thought_type:      @thought_type,
                  salience:          @salience.round(4),
                  label:             label,
                  created_at:        @created_at
                }
              end
            end
          end
        end
      end
    end
  end
end
