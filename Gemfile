# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

# Pull request checks use the same sibling gems at pinned revisions.
companions = File.expand_path('.ci-dependencies', __dir__)

gem 'rubocop-legion'
gem 'sequel'
gem 'sqlite3'

%w[lex-agentic-affect lex-agentic-learning lex-coldstart lex-synapse].each do |name|
  path = File.directory?(companions) ? File.join(companions, name) : "../#{name}"
  gem name, path: path, require: false if File.directory?(File.expand_path(path, __dir__))
end
