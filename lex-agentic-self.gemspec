# frozen_string_literal: true

require File.expand_path('lib/legion/extensions/agentic/self/version', __dir__)

Gem::Specification.new do |spec|
  spec.name          = 'lex-agentic-self'
  spec.version       = Legion::Extensions::Agentic::Self::VERSION
  spec.authors       = ['Esity']
  spec.email         = ['matthewdiverson@gmail.com']

  spec.summary       = 'LEX Agentic Self'
  spec.description   = 'LEX agentic self domain: identity, metacognition, self-model'
  spec.homepage      = 'https://github.com/LegionIO/lex-agentic-self'
  spec.license       = 'MIT'
  spec.required_ruby_version = '>= 3.4'

  spec.metadata['homepage_uri']      = spec.homepage
  spec.metadata['source_code_uri']   = spec.homepage
  spec.metadata['changelog_uri']     = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir.chdir(__dir__) do
    Dir.glob('{lib,spec}/**/*.rb') + %w[lex-agentic-self.gemspec Gemfile LICENSE README.md CHANGELOG.md]
  end
  spec.require_paths = ['lib']

  spec.add_dependency 'legion-cache', '>= 1.3.11'
  spec.add_dependency 'legion-crypt', '>= 1.4.9'
  spec.add_dependency 'legion-data', '>= 1.11.12'
  spec.add_dependency 'legion-json', '>= 1.2.1'
  spec.add_dependency 'legion-llm', '>= 0.16.61'
  spec.add_dependency 'legion-logging', '>= 1.5.0'
  spec.add_dependency 'legion-settings', '>= 1.4.5'
  spec.add_dependency 'legion-transport', '>= 1.3.9'
  spec.add_dependency 'lex-agentic-affect', '>= 0.1.15'
  spec.add_dependency 'lex-agentic-learning', '>= 0.1.15'
  spec.add_dependency 'lex-coldstart', '>= 0.1.8'
  spec.add_dependency 'lex-synapse', '>= 0.4.41'

  spec.add_dependency 'faraday', '~> 2.0'
  spec.add_development_dependency 'rspec', '~> 3.13'
  spec.add_development_dependency 'rubocop'
  spec.add_development_dependency 'rubocop-legion'
  spec.add_development_dependency 'rubocop-rspec'
end
