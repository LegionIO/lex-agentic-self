# frozen_string_literal: true

require 'legion/extensions/agentic/self/anchor/helpers/anchor_engine'

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Anchor
          module Runners
            module CognitiveAnchor
              include Legion::Logging::Helper

              extend self

              def create_anchor(anchor_type:, domain:, content:,
                                reference_value: nil, grip: nil, weight: nil, engine: nil, **)
                eng = resolve_engine(engine)
                a   = eng.create_anchor(anchor_type: anchor_type, domain: domain, content: content,
                                        reference_value: reference_value, grip: grip, weight: weight)
                log.debug { 'action=create_anchor status=created' }
                { success: true, anchor: a.to_h }
              rescue Legion::Extensions::Agentic::Self::Anchor::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :create_anchor)
                { success: false, error: e.message }
              end

              def create_chain(anchor_id:, material: :steel, length: nil,
                               flexibility: nil, engine: nil, **)
                eng = resolve_engine(engine)
                c   = eng.create_chain(anchor_id: anchor_id, material: material,
                                       length: length, flexibility: flexibility)
                log.debug { 'action=create_chain status=created' }
                { success: true, chain: c.to_h }
              rescue Legion::Extensions::Agentic::Self::Anchor::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :create_chain)
                { success: false, error: e.message }
              end

              def apply_bias(anchor_id:, new_value:, engine: nil, **)
                eng    = resolve_engine(engine)
                result = eng.apply_bias(anchor_id: anchor_id, new_value: new_value)
                log.debug { "action=apply_bias shift=#{result[:shift]}" }
                { success: true, anchor: result[:anchor].to_h,
                  original: result[:original], biased: result[:biased], shift: result[:shift] }
              rescue Legion::Extensions::Agentic::Self::Anchor::Helpers::ValidationError => e
                handle_exception(e, level: :warn, operation: :apply_bias)
                { success: false, error: e.message }
              end

              def list_anchors(engine: nil, anchor_type: nil, **)
                eng     = resolve_engine(engine)
                results = eng.all_anchors
                results = results.select { |a| a.anchor_type == anchor_type.to_sym } if anchor_type
                log.debug { "action=list_anchors count=#{results.size}" }
                { success: true, anchors: results.map(&:to_h), count: results.size }
              end

              def anchor_status(engine: nil, **)
                eng = resolve_engine(engine)
                log.debug { 'action=anchor_status status=requested' }
                { success: true, report: eng.anchor_report }
              end

              include Legion::Extensions::Helpers::Lex if defined?(Legion::Extensions::Helpers::Lex)

              include Legion::Extensions::Agentic::Self::Anchor::Helpers::AnchorState
            end
          end
        end
      end
    end
  end
end
