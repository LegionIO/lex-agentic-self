# frozen_string_literal: true

require 'legion/json/helper'

require 'legion/logging'

require 'legion/extensions/agentic/self/helpers/validation'
require 'digest/sha2'
require 'legion/json'
require 'legion/extensions/agentic/self/version'
require 'legion/extensions/agentic/self/snapshot_fields'
require 'legion/extensions/agentic/self/identity/helpers/dimensions'
require 'legion/extensions/agentic/self/identity/helpers/fingerprint'
require 'legion/extensions/agentic/self/personality'
require 'legion/extensions/agentic/self/reflection'
require 'legion/extensions/agentic/self/self_model'
require 'legion/extensions/agentic/self/initiative'
require 'legion/extensions/agentic/self/tick_metrics'

module Legion
  module Extensions
    module Agentic
      module Self
        def self.session(agent_id:, identity:, **)
          Legion::Extensions::Agentic::Self::Session.new(agent_id: agent_id, identity: identity)
        end

        def self.method_competence(outcomes:, **, &)
          Legion::Extensions::Agentic::Self::SelfModel::Helpers::SelfModel.method_competence(outcomes: outcomes, &)
        end

        # Owned by the caller for one agent and authenticated partner. Storage,
        # replay protection and lifecycle barriers belong to the host.
        class Session
          include Legion::JSON::Helper
          include Legion::Logging::Helper

          SCHEMA_VERSION = 1

          def initialize(agent_id:, identity:, **)
            scope = [agent_id, identity]
            valid = scope.all? { |id| id.is_a?(String) && id.valid_encoding? && !id.strip.empty? }
            raise ArgumentError, 'agent and partner IDs are required' unless valid

            @scope = Digest::SHA256.hexdigest(json_dump(scope)).freeze
            @identity = identity.dup.freeze
            @lock = Mutex.new
            @fingerprint = new_fingerprint
            @personality = new_personality
            @reflection = Legion::Extensions::Agentic::Self::Reflection::Client.new
          end

          def observe_tick(tick_results:, observations: {}, **)
            measurements = dimensions(observations)
            # Validate identity limits before the personality model can change.
            Legion::Extensions::Agentic::Self::Helpers::Validation.identity!(values: Legion::Extensions::Agentic::Self.settings[:identity])
            outcome = @lock.synchronize do
              changed = @personality.personality_store.update(tick_results: tick_results)
              @fingerprint.observe_all(observations: measurements)
              identity = { observation_count: @fingerprint.observation_count, maturity: @fingerprint.maturity,
                           dimensions_observed: measurements.keys }
              { updated: changed || measurements.any?, identity: identity, personality: @personality.personality_profile }
            end
            log.debug do
              "action=observe_tick updated=#{outcome[:updated]} dimensions=#{measurements.size} observations=#{outcome[:identity][:observation_count]}"
            end
            outcome
          end

          # Call before observe_tick. Report drift only against an observed baseline.
          def check_entropy(observations: {}, **)
            measurements = dimensions(observations)
            if measurements.empty?
              log.debug { 'action=check_entropy status=skipped reason=no_observations' }
              return { status: :skipped, meaningful: false, reason: :no_observations }
            end

            result = @lock.synchronize do
              measurements.select! { |key, _| @fingerprint.model[key][:observations].positive? }
              next { status: :deferred, meaningful: false, reason: :no_baseline } if measurements.empty?

              entropy = @fingerprint.current_entropy(observations: measurements)
              classification = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions.classify_entropy(entropy: entropy)
              { status: :completed, meaningful: true, entropy: entropy, trend: @fingerprint.entropy_trend,
                classification: classification, in_range: classification == :normal,
                dimensions_observed: measurements.keys, observation_count: @fingerprint.observation_count }
            end
            log.debug { "action=check_entropy status=#{result[:status]} outcome=#{result[:reason] || result[:classification]} dimensions=#{measurements.size}" }
            result
          end

          def reflect(tick_results:, enhance: Legion::Extensions::Agentic::Self.settings[:reflection][:enhance], **)
            metrics = Legion::Extensions::Agentic::Self::TickMetrics.extract(tick_results: tick_results)
            if metrics.empty?
              log.debug { 'action=reflect status=skipped reason=no_measurements' }
              return { status: :skipped, meaningful: false, reason: :no_measurements }
            end

            # Capture the session-owned client without holding the session lock across canonical LLM I/O.
            reflection = @lock.synchronize { @reflection }
            result = reflection.reflect(tick_results: metrics, enhance: enhance)
            log.debug { "action=reflect status=completed measured=#{metrics.size} reflections=#{result[:reflections_generated]}" }
            result
          end

          def personality_profile(**)
            @lock.synchronize { @personality.personality_profile }
          end

          def identity_status(**)
            @lock.synchronize { @fingerprint.to_h }
          end

          def cognitive_health(**)
            @lock.synchronize { @reflection.cognitive_health }
          end

          def snapshot(**)
            @lock.synchronize do
              { schema_version: Legion::Extensions::Agentic::Self::Session::SCHEMA_VERSION, scope: @scope.dup,
                personality: @personality.personality_store.model.snapshot,
                identity: @fingerprint.snapshot, reflection: @reflection.reflection_store.snapshot }
            end
          end

          # Validate a complete replacement before publishing any restored component.
          def restore(snapshot:, **)
            unless snapshot.is_a?(Hash) &&
                   Legion::Extensions::Agentic::Self::Session::SCHEMA_VERSION.eql?(snapshot[:schema_version]) && snapshot[:scope] == @scope
              raise Legion::Extensions::Agentic::Self::InvalidSnapshot, 'self snapshot scope or schema mismatch'
            end

            fingerprint = new_fingerprint
            personality = new_personality
            reflection = Legion::Extensions::Agentic::Self::Reflection::Client.new
            fingerprint.restore(snapshot: snapshot[:identity])
            personality.personality_store.model.restore(snapshot: snapshot[:personality])
            reflection.reflection_store.restore(snapshot: snapshot[:reflection])
            @lock.synchronize do
              @fingerprint = fingerprint
              @personality = personality
              @reflection = reflection
            end
            log.debug { "action=restore status=completed schema=#{Legion::Extensions::Agentic::Self::Session::SCHEMA_VERSION}" }
            true
          end

          def new_fingerprint
            Legion::Extensions::Agentic::Self::Identity::Helpers::Fingerprint.new(
              local_persistence: false, seed_from_observation: true
            )
          end

          def new_personality
            store = Legion::Extensions::Agentic::Self::Personality::Helpers::PersonalityStore.new(identity: @identity)
            Legion::Extensions::Agentic::Self::Personality::Client.new(personality_store: store)
          end

          def dimensions(observations)
            return {} unless observations.is_a?(Hash)

            names = Legion::Extensions::Agentic::Self::Identity::Helpers::Dimensions::IDENTITY_DIMENSIONS
            observations.slice(*names).select { |_, value| Legion::Extensions::Agentic::Self::SnapshotFields.unit?(value: value) }
          end
        end
      end
    end
  end
end
