# frozen_string_literal: true

require 'legion/extensions/agentic/self/anosognosia/helpers/anosognosia_engine'

require 'legion/logging'

module Legion
  module Extensions
    module Agentic
      module Self
        module Anosognosia
          module Runners
            module Anosognosia
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def register_deficit(domain:, deficit_type:, severity:, acknowledged: false, **)
                deficit = engine.register_deficit(
                  domain:       domain,
                  deficit_type: deficit_type,
                  severity:     severity,
                  acknowledged: acknowledged
                )
                log.debug { "action=register_deficit acknowledged=#{deficit.acknowledged} severity=#{deficit.severity_label}" }
                {
                  success:         true,
                  registered:      true,
                  deficit_id:      deficit.id,
                  domain:          domain,
                  deficit_type:    deficit_type,
                  severity:        deficit.severity,
                  severity_label:  deficit.severity_label,
                  acknowledged:    deficit.acknowledged,
                  awareness_score: engine.awareness_score.round(10)
                }
              end

              def acknowledge_deficit(deficit_id:, **)
                log.debug { "[anosognosia] acknowledge_deficit: id=#{deficit_id}" }
                result = engine.acknowledge_deficit(deficit_id: deficit_id)
                result.merge(success: result[:found])
              end

              def reveal_blind_spot(deficit_id:, **)
                log.info "[anosognosia] reveal_blind_spot: id=#{deficit_id}"
                result = engine.reveal_blind_spot(deficit_id: deficit_id)
                result.merge(success: result[:found])
              end

              def awareness_score(**)
                score = engine.awareness_score
                log.debug { "[anosognosia] awareness_score: score=#{score.round(2)}" }
                {
                  awareness_score: score.round(10),
                  awareness_gap:   engine.awareness_gap,
                  awareness_label: awareness_label_for(score)
                }
              end

              def awareness_gap(**)
                gap = engine.awareness_gap
                log.debug { "[anosognosia] awareness_gap: gap=#{gap.round(2)}" }
                { awareness_gap: gap, awareness_score: engine.awareness_score.round(10) }
              end

              def blind_spots(**)
                spots = engine.blind_spots
                log.debug { "[anosognosia] blind_spots: count=#{spots.size}" }
                { blind_spots: spots.map(&:to_h), count: spots.size }
              end

              def calibration_report(**)
                log.info '[anosognosia] calibration_report requested'
                engine.calibration_report
              end

              def decay_awareness(amount: nil, **)
                amt   = amount || Legion::Extensions::Agentic::Self::Anosognosia::Helpers::Constants::AWARENESS_DECAY
                score = engine.decay_awareness(amount: amt)
                log.debug { "action=decay_awareness amount=#{amt} score=#{score.round(4)}" }
                { success: true, awareness_score: score.round(10), awareness_gap: engine.awareness_gap, decayed_by: amt }
              end

              def anosognosia_status(**)
                log.debug { "action=anosognosia_status deficits=#{engine.deficits.size}" }
                { total_deficits: engine.deficits.size, awareness_score: engine.awareness_score.round(10),
                  blind_spot_count: engine.blind_spots.size }
              end

              include Legion::Extensions::Agentic::Self::Anosognosia::Helpers::DeficitState
            end
          end
        end
      end
    end
  end
end
