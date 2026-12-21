# frozen_string_literal: true

require 'legion/extensions/agentic/self/version'
require 'legion/extensions/agentic/self/settings'
require 'legion/extensions/agentic/self/fingerprint'
require 'legion/extensions/agentic/self/narrative_arc'
require 'legion/extensions/agentic/self/anchor'
require 'legion/extensions/agentic/self/architecture'
require 'legion/extensions/agentic/self/narrative_identity'
require 'legion/extensions/agentic/self/narrative_self'
require 'legion/extensions/agentic/self/metacognition'
require 'legion/extensions/agentic/self/metacognitive_monitoring'
require 'legion/extensions/agentic/self/self_model'
require 'legion/extensions/agentic/self/self_talk'
require 'legion/extensions/agentic/self/identity'
require 'legion/extensions/agentic/self/personality'
require 'legion/extensions/agentic/self/agency'
require 'legion/extensions/agentic/self/reflection'
require 'legion/extensions/agentic/self/anosognosia'
require 'legion/extensions/agentic/self/default_mode_network'
require 'legion/extensions/agentic/self/relationship_arc'
require 'legion/extensions/agentic/self/session'

module Legion
  module Extensions
    module Agentic
      module Self
        extend Legion::Extensions::Core if Legion::Extensions.const_defined? :Core, false

        def self.transport_required? = false
        def self.skills_required? = false
        def self.remote_invocable? = false
        def self.mcp_tools? = false
        def self.mcp_tools_deferred? = false
        def self.sticky_tools? = false

        extend Legion::Logging::Helper

        # The old memory bridge has no owner arguments. Keep its standalone
        # clients separate so it can never enumerate or overwrite a private session.
        @reflection_lock = Mutex.new
        @personality = Legion::Extensions::Agentic::Self::Personality::Client.new(
          personality_store: Legion::Extensions::Agentic::Self::Personality::Helpers::PersonalityStore.standalone
        )
        @reflection = Legion::Extensions::Agentic::Self::Reflection::Client.new

        def self.personality_snapshot(**)
          @personality.personality_store.synchronize { @personality.personality_profile.merge(@personality.personality_store.model.snapshot) }
        end

        def self.reflection_snapshot(**)
          @reflection_lock.synchronize { @reflection.reflection_store.snapshot[:entries].reverse }
        end

        def self.restore_personality(data:, **)
          return false unless data.is_a?(Hash) && !data.empty?

          @personality.personality_store.synchronize { @personality.personality_store.model.restore(snapshot: data) }
          true
        rescue Legion::Extensions::Agentic::Self::InvalidSnapshot => e
          error = Legion::Extensions::Agentic::Self::InvalidSnapshot.new('Invalid standalone personality snapshot')
          frames = e.backtrace_locations || caller_locations(0, 8)
          error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
          handle_exception(error, level: :warn, operation: :restore_personality)
          false
        end

        def self.restore_reflections(data:, **)
          return false unless data.is_a?(Array)

          state = { entries: data.reverse, total_generated: data.size, category_scores: {}, metric_history: [] }
          @reflection_lock.synchronize { @reflection.reflection_store.restore(snapshot: state) }
          true
        rescue Legion::Extensions::Agentic::Self::InvalidSnapshot => e
          error = Legion::Extensions::Agentic::Self::InvalidSnapshot.new('Invalid standalone reflections snapshot')
          frames = e.backtrace_locations || caller_locations(0, 8)
          error.set_backtrace(frames.first(8).map { |frame| "#{File.basename(frame.path)}:#{frame.lineno}:in '#{frame.base_label}'" })
          handle_exception(error, level: :warn, operation: :restore_reflections)
          false
        end
      end
    end
  end
end
