# frozen_string_literal: true

require 'legion/logging'
require 'legion/data/settings'
require 'legion/data/helper'
require 'legion/extensions/agentic/self/helpers/validation'
require 'legion/extensions/agentic/self/metacognition/helpers/constants'
require 'legion/extensions/agentic/self/metacognition/helpers/registry_store'

module Legion
  module Extensions
    module Agentic
      module Self
        module Metacognition
          module Runners
            module Registry
              include Legion::Logging::Helper
              include Legion::Data::Helper

              extend self

              def register_extension(name:, module_name:, category: 'cognition', **)
                entry = build_entry(name: name, module_name: module_name, category: category, **)

                if data_connected?
                  Legion::Data::Model::ExtensionRegistry.create(entry.merge(created_at: Time.now.utc, updated_at: Time.now.utc))
                else
                  store.register(entry)
                end

                log.info "[metacognition:registry] registered #{name} (#{category})"
                { success: true, name: name, category: category }
              end

              def deregister_extension(name:, **)
                if data_connected?
                  Legion::Data::Model::ExtensionRegistry.where(name: name).delete
                else
                  store.deregister(name)
                end
                log.debug { 'action=deregister_extension status=completed' }
                { success: true, name: name }
              end

              def list_extensions(status: nil, category: nil, **)
                extensions = if data_connected?
                               filters = { status: status&.to_s, category: category&.to_s }.compact
                               Legion::Data::Model::ExtensionRegistry.where(filters).all.map(&:values)
                             else
                               store.list(status: status, category: category)
                             end
                log.debug { "action=list_extensions count=#{extensions.size}" }
                { success: true, extensions: extensions, count: extensions.size }
              end

              def extension_status(name:, **)
                ext = if data_connected?
                        Legion::Data::Model::ExtensionRegistry.first(name: name)&.values
                      else
                        store.get(name)
                      end
                unless ext
                  log.debug { 'action=extension_status status=skipped reason=not_found' }
                  return { success: false, error: :not_found }
                end

                log.debug { 'action=extension_status found=true' }
                { success: true, extension: ext }
              end

              def update_extension(name:, attrs: {}, **)
                result = if data_connected?
                           entry = Legion::Data::Model::ExtensionRegistry.first(name: name)
                           entry&.update(attrs.merge(updated_at: Time.now.utc))&.values
                         else
                           store.update(name, attrs)
                         end
                unless result
                  log.debug { 'action=update_extension status=skipped reason=not_found' }
                  return { success: false, error: :not_found }
                end

                log.debug { "action=update_extension status=updated fields=#{attrs.size}" }
                { success: true, extension: result }
              end

              def category_distribution(**)
                dist = if data_connected?
                         Legion::Data::Model::ExtensionRegistry.group_and_count(:category).to_hash(:category, :count)
                       else
                         store.category_distribution
                       end

                total = dist.values.sum
                percentages = dist.transform_values { |v| total.positive? ? (v.to_f / total * 100).round(1) : 0.0 }

                log.debug { "action=category_distribution categories=#{dist.size} total=#{total}" }
                { success: true, distribution: dist, percentages: percentages, total: total }
              end

              def degraded_extensions(threshold: Legion::Extensions::Agentic::Self.settings[:metacognition][:health_thresholds][:fair], **)
                extensions = if data_connected?
                               Legion::Data::Model::ExtensionRegistry.where { health_score < threshold }.all.map(&:values)
                             else
                               store.by_health(threshold: threshold)
                             end
                log.debug { "action=degraded_extensions count=#{extensions.size} threshold=#{threshold}" }
                { success: true, extensions: extensions, count: extensions.size }
              end

              def seed_from_constants(**)
                capabilities = Legion::Extensions::Agentic::Self::Metacognition::Helpers::Constants::EXTENSION_CAPABILITIES
                seeded = 0

                capabilities.each do |mod_name, category|
                  snake = mod_name.to_s.gsub(/([A-Z])/, '_\1').sub(/^_/, '').downcase
                  lex_name = "lex-#{snake.tr('_', '-')}"
                  next if extension_status(name: lex_name)[:success]

                  register_extension(
                    name:        lex_name,
                    module_name: mod_name.to_s,
                    category:    category.to_s
                  )
                  seeded += 1
                end

                log.debug { "action=seed_from_constants registered=#{seeded}" }
                { success: true, seeded: seeded, total: capabilities.size }
              end

              private

              def build_entry(name:, module_name:, category:, **opts)
                limits = Legion::Extensions::Agentic::Self.settings[:metacognition]
                Legion::Extensions::Agentic::Self::Helpers::Validation.metacognition!(values: limits)
                {
                  name:                 name,
                  module_name:          module_name,
                  category:             category.to_s,
                  description:          opts[:description],
                  cognitive_concept:    opts[:cognitive_concept],
                  metaphor_description: opts[:metaphor_description],
                  build_batch:          opts[:build_batch],
                  build_date:           Time.now.utc,
                  status:               'active',
                  health_score:         limits[:initial_health_score],
                  spec_count:           opts.fetch(:spec_count, 0),
                  spec_pass_count:      opts.fetch(:spec_pass_count, 0)
                }
              end

              def store
                @store ||= Legion::Extensions::Agentic::Self::Metacognition::Helpers::RegistryStore.new
              end
            end
          end
        end
      end
    end
  end
end
