# frozen_string_literal: true

require 'legion/settings'
require 'legion/settings/helper'
require 'legion/extensions/agentic/self/personality/helpers/constants'
require 'legion/extensions/agentic/self/reflection/helpers/constants'
require 'legion/extensions/agentic/self/relationship_arc/helpers/constants'
require 'legion/extensions/agentic/self/self_model/helpers/constants'

module Legion
  module Extensions
    module Agentic
      module Self
        # Standalone and nested clients use this same native helper. Their own
        # namespaces can be deeper than the owning gem's settings path.
        extend Legion::Settings::Helper

        # Fixed evidence and snapshot bounds. Operators can tighten these.
        INITIATIVE_BOUNDS = {
          max_needs: 32, max_history: 128, max_options: 16, max_support: 64,
          min_explicit_support: 1, min_inferred_support: 2
        }.freeze
        DREAM_BOUNDS = { dream_item_limit: 4, dream_item_bytes: 768 }.freeze
        IDENTITY_HISTORY_LIMIT = 200

        # Reference coefficients keep the measurement scale stable across profiles.
        SIGNAL_BASELINE = {
          curiosity_intensity: 0.3, novel_domains: 0.4, prediction_accuracy: 0.3, habit_automatic_ratio: 0.3,
          error_rate: 0.4, mesh_message_count: 0.4, empathy_model_count: 0.3, cooperation_ratio: 0.4,
          trust_extension_rate: 0.3, conflict_frequency: 0.3, emotional_volatility: 0.4, anxiety_frequency: 0.3,
          mood_stability: 0.3
        }.freeze
        PARTNER_BASELINE = {
          partner_engagement_frequency: 0.2, partner_direct_address_ratio: 0.2,
          partner_content_diversity: 0.2, partner_consistency: 0.2
        }.freeze

        # Snapshot capacities, phase fields and signal directions are fixed.
        # The live limits can reduce new work without changing the stored format.
        def self.default_settings(**)
          {
            default_mode_network: { idle_interval: 30 }, narrative_identity: { decay_interval: 600 }, self_talk: { volume_decay_interval: 300 },
            initiative:       { **Legion::Extensions::Agentic::Self::INITIATIVE_BOUNDS, clarification_weight: 1.0, clarifications_enabled: true },
            competence:       {
              max_history: Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::MAX_HISTORY,
              max_methods: Legion::Extensions::Agentic::Self::SelfModel::Helpers::Constants::MAX_CAPABILITIES,
              initial: 0.5, floor: 0.05, ceiling: 0.99, calibration_alpha: 0.1,
              calibration_tolerance: 0.15, overconfidence: 0.3, underconfidence: -0.3,
              developing_at: 0.2, competent_at: 0.5, expert_at: 0.8,
              max_knowledge_domains: 50, initial_depth: 0.0, initial_breadth: 0.0, knowledge_gap_threshold: 0.3,
              knowledge_thresholds: { aware: 0.2, familiar: 0.5, expert: 0.8 },
              confidence_thresholds: { low: 0.3, moderate: 0.5, high: 0.7, very_high: 0.9 },
              calibration_thresholds: { excellent: 0.05, good: 0.10, fair: 0.20, poor: 0.35 }
            },
            identity:         {
              entra: {
                token_scope: 'https://graph.microsoft.com/.default', rotation_enabled: false, orphan_check_enabled: false,
                rotation_buffer_days: 30, standalone_role: 'governance-observer',
                orphan_check_interval: 14_400, credential_refresh_interval: 21_600, token_refresh_buffer: 300, token_ttl: 3600
              },
              initial_mean: 0.5, initial_variance: 0.1, empty_entropy: 0.5,
              observation_alpha: 0.1, minimum_sigma: 0.1, deviation_scale: 3.0, low_entropy: 0.2, high_entropy: 0.7,
              max_history: Legion::Extensions::Agentic::Self::IDENTITY_HISTORY_LIMIT, trend_window: 10, trend_delta: 0.1,
              developing_at: 10, established_at: 100, mature_at: 1000
            },
            metacognition:    {
              max_snapshots: 50, snapshot_ttl: 30, history_limit: 10, health_trend_limit: 20, active_drive_limit: 3,
              initial_health_score: 1.0, health_thresholds: { degraded: 0.2, fair: 0.4, good: 0.6, excellent: 0.8 }
            },
            tick_metrics:     { novelty_scale: 10, mesh_scale: 20, empathy_scale: 10, conflict_scale: 5, partner_message_minimum: 1 },
            personality:      {
              default_trait_value: 0.5,
              compatibility_thresholds: { divergent: 0.3, neutral: 0.5, compatible: 0.7, highly_compatible: 0.85 },
              trait_alpha: 0.02, formation_threshold: 100, partner_signal_threshold: 0.3,
              low_threshold: 0.35, high_threshold: 0.65, trend_window: 10, min_samples: 5, trend_delta: 0.02, stability_scale: 10,
              max_history: Legion::Extensions::Agentic::Self::Personality::Helpers::Constants::MAX_HISTORY,
              signal_weights: Legion::Extensions::Agentic::Self::SIGNAL_BASELINE.dup, partner_weights: Legion::Extensions::Agentic::Self::PARTNER_BASELINE.dup
            },
            reflection:       reflection_defaults,
            relationship_arc: {
              max_milestones: Legion::Extensions::Agentic::Self::RelationshipArc::Helpers::Constants::MAX_MILESTONES,
              health_weights: { attachment_strength: 0.4, reciprocity_balance: 0.3, communication_consistency: 0.3 },
              health_baselines: { attachment_strength: 0.0, reciprocity_balance: 0.5, communication_consistency: 0.5 },
              chapter_stages: { developing: :forming, established: :established, deepening: :deep },
              developing_at: 3, established_at: 10, deepening_at: 25
            }
          }
        end

        def self.reflection_defaults(**)
          {
            **Legion::Extensions::Agentic::Self::DREAM_BOUNDS,
            enhance: true, initial_category_score: 1.0, recent_limit: 10,
            severity_weights: { trivial: 0.1, notable: 0.4, significant: 0.7, critical: 1.0 },
            drop_thresholds: { notable: 0.1, significant: 0.25, critical: 0.4 },
            max_reflections: Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::MAX_REFLECTIONS,
            metric_window_size: Legion::Extensions::Agentic::Self::Reflection::Helpers::Constants::METRIC_WINDOW_SIZE,
            health_weights: {
              prediction_calibration: 0.25, curiosity_effectiveness: 0.15, emotional_stability: 0.15,
              trust_drift: 0.15, memory_health: 0.15, cognitive_load: 0.15
            },
            prediction_confidence_low: 0.4, prediction_drop: 0.2, curiosity_resolution_low: 0.2, curiosity_resolution_high: 0.8,
            emotion_instability: 0.3, emotion_flatness: 0.05, trust_drop: 0.15, memory_decay_high: 0.8,
            budget_utilization: 0.9, mode_oscillation: 5, curiosity_penalty: 0.3, trend_samples: 5, min_trust_samples: 3
          }
        end
      end
    end
  end
end

# Session and initiative may be required before a host discovers the extension.
Legion::Settings.get.load_module_settings(extensions: { agentic: { self: Legion::Extensions::Agentic::Self.default_settings } })
