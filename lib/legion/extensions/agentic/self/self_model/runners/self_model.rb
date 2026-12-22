# frozen_string_literal: true

require 'legion/logging/helper'

require 'legion/extensions/agentic/self/self_model/helpers/self_model'

module Legion
  module Extensions
    module Agentic
      module Self
        module SelfModel
          module Runners
            module SelfModel
              include Legion::Logging::Helper
              include Legion::Extensions::Helpers::Lex if Legion::Extensions.const_defined?(:Helpers, false) &&
                                                          Legion::Extensions::Helpers.const_defined?(:Lex, false)

              def add_self_capability(name:, domain: :general, competence: Legion::Extensions::Agentic::Self.settings[:competence][:initial], **)
                cap = model.add_capability(name: name, domain: domain, competence: competence)
                unless cap
                  log.debug { 'action=add_self_capability status=skipped reason=limit_reached' }
                  return { success: false, reason: :limit_reached }
                end

                log.debug { "action=add_self_capability state=#{cap.state} competence=#{cap.competence.round(4)}" }
                { success: true, capability_id: cap.id, competence: cap.competence.round(4), state: cap.state }
              end

              def add_self_knowledge(name:, depth: Legion::Extensions::Agentic::Self.settings[:competence][:initial_depth],
                                     breadth: Legion::Extensions::Agentic::Self.settings[:competence][:initial_breadth], **)
                dom = model.add_knowledge_domain(name: name, depth: depth, breadth: breadth)
                unless dom
                  log.debug { 'action=add_self_knowledge status=skipped reason=limit_reached' }
                  return { success: false, reason: :limit_reached }
                end

                log.debug { "action=add_self_knowledge state=#{dom.state}" }
                { success: true, domain_id: dom.id, depth: dom.depth.round(4), breadth: dom.breadth.round(4),
                  state: dom.state }
              end

              def predict_own_success(capability_id:, **)
                prediction = model.predict_success(capability_id: capability_id)
                unless prediction
                  log.debug { 'action=predict_own_success status=skipped reason=not_found' }
                  return { success: false, reason: :not_found }
                end

                log.debug { 'action=predict_own_success status=predicted' }
                { success: true }.merge(prediction)
              end

              def record_self_outcome(capability_id:, predicted:, actual:, **)
                event = model.record_outcome(capability_id: capability_id, predicted: predicted, actual: actual)
                unless event
                  log.debug { 'action=record_self_outcome status=skipped reason=not_found' }
                  return { success: false, reason: :not_found }
                end

                cap = model.capabilities[capability_id]
                log.debug { "action=record_self_outcome competence=#{cap.competence.round(4)} calibration_error=#{cap.calibration_error.round(4)}" }
                { success: true, capability_id: capability_id, competence: cap.competence.round(4),
                  calibration_error: cap.calibration_error.round(4) }
              end

              def self_introspection(**)
                log.debug { "action=self_introspection capabilities=#{model.capabilities.size}" }
                { success: true }.merge(model.introspect)
              end

              def self_strengths(**)
                strengths = model.strengths.map(&:to_h)
                log.debug { "action=self_strengths count=#{strengths.size}" }
                { success: true, strengths: strengths, count: strengths.size }
              end

              def self_weaknesses(**)
                weaknesses = model.weaknesses.map(&:to_h)
                log.debug { "action=self_weaknesses count=#{weaknesses.size}" }
                { success: true, weaknesses: weaknesses, count: weaknesses.size }
              end

              def self_blind_spots(**)
                blind_spots = model.blind_spots.map(&:to_h)
                log.debug { "action=self_blind_spots count=#{blind_spots.size}" }
                { success: true, blind_spots: blind_spots, count: blind_spots.size }
              end

              def self_calibration_report(**)
                log.debug { "action=self_calibration_report capabilities=#{model.capabilities.size}" }
                { success: true }.merge(model.calibration_report)
              end

              def self_model_stats(**)
                log.debug { "action=self_model_stats capabilities=#{model.capabilities.size}" }
                { success: true }.merge(model.to_h)
              end

              private

              def model
                @model ||= Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel.new
              end
            end
          end
        end
      end
    end
  end
end
