# frozen_string_literal: true

require 'legion/extensions/agentic/self/anchor/helpers/errors'

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Anchor
          module Helpers
            module AnchorState
              include Legion::Logging::Helper

              def resolve_engine(engine)
                engine || default_engine
              end

              def default_engine
                @default_engine ||= Legion::Extensions::Agentic::Self::Anchor::Helpers::AnchorEngine.new
              end
            end

            class AnchorEngine
              include Legion::Logging::Helper

              def initialize
                @anchors = {}
                @chains  = {}
              end

              def create_anchor(anchor_type:, domain:, content:,
                                reference_value: nil, grip: nil, weight: nil, **)
                log.debug { "action=create_anchor existing=#{@anchors.size}" }
                if @anchors.size >= Legion::Extensions::Agentic::Self::Anchor::Helpers::Constants::MAX_ANCHORS
                  raise Legion::Extensions::Agentic::Self::Anchor::Helpers::ValidationError, 'anchor limit reached'
                end

                a = Legion::Extensions::Agentic::Self::Anchor::Helpers::Anchor.new(anchor_type: anchor_type, domain: domain, content: content,
                                                                                   reference_value: reference_value, grip: grip, weight: weight)
                @anchors[a.id] = a
                a
              end

              def create_chain(anchor_id:, material: :steel, length: nil, flexibility: nil, **)
                log.debug { "action=create_chain existing=#{@chains.size}" }
                if @chains.size >= Legion::Extensions::Agentic::Self::Anchor::Helpers::Constants::MAX_CHAINS
                  raise Legion::Extensions::Agentic::Self::Anchor::Helpers::ValidationError, 'chain limit reached'
                end

                fetch_anchor(anchor_id)
                c = Legion::Extensions::Agentic::Self::Anchor::Helpers::Chain.new(anchor_id: anchor_id, material: material,
                                                                                  length: length, flexibility: flexibility)
                @chains[c.id] = c
                c
              end

              def apply_bias(anchor_id:, new_value:, **)
                anchor = fetch_anchor(anchor_id)
                pulled = anchor.bias_pull(new_value.to_f)
                { anchor: anchor, original: new_value.to_f, biased: pulled,
                  shift: (pulled - new_value.to_f).abs.round(10) }
              end

              def drag_anchor(anchor_id:, rate: Legion::Extensions::Agentic::Self::Anchor::Helpers::Constants::DRAG_RATE, **)
                anchor = fetch_anchor(anchor_id)
                anchor.drag!(rate: rate)
                anchor
              end

              def drift_all!
                log.debug { "action=drift_anchors count=#{@anchors.size}" }
                @anchors.each_value(&:drift!)
              end

              def wear_all_chains!
                @chains.each_value(&:wear!)
              end

              def broken_chains
                @chains.values.select(&:broken?)
              end

              def anchors_by_type
                counts = Legion::Extensions::Agentic::Self::Anchor::Helpers::Constants::ANCHOR_TYPES.to_h { |t| [t, 0] }
                @anchors.each_value { |a| counts[a.anchor_type] += 1 }
                counts
              end

              def strongest_anchors(limit: 5, **)
                @anchors.values.sort_by { |a| -a.grip }.first(limit)
              end

              def weakest_anchors(limit: 5, **)
                @anchors.values.sort_by(&:grip).first(limit)
              end

              def ironclad_anchors
                @anchors.values.select(&:ironclad?)
              end

              def drifting_anchors
                @anchors.values.select(&:drifting?)
              end

              def chains_for(anchor_id)
                @chains.values.select { |c| c.anchor_id == anchor_id }
              end

              def avg_grip
                return 0.0 if @anchors.empty?

                (@anchors.values.sum(&:grip) / @anchors.size).round(10)
              end

              def anchor_report
                {
                  total_anchors:  @anchors.size,
                  total_chains:   @chains.size,
                  by_type:        anchors_by_type,
                  ironclad_count: ironclad_anchors.size,
                  drifting_count: drifting_anchors.size,
                  broken_chains:  broken_chains.size,
                  avg_grip:       avg_grip
                }
              end

              def all_anchors
                @anchors.values
              end

              def all_chains
                @chains.values
              end

              def fetch_anchor(id)
                @anchors.fetch(id) { raise Legion::Extensions::Agentic::Self::Anchor::Helpers::ValidationError, "anchor not found: #{id}" }
              end
            end
          end
        end
      end
    end
  end
end
