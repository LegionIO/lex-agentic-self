# frozen_string_literal: true

source 'https://rubygems.org'

gemspec

# Pull request checks use the same sibling gems at pinned revisions.
companions = File.expand_path('.ci-dependencies', __dir__)

%w[legion-data legion-llm legion-mcp extensions-ai/lex-llm].each do |sibling|
  name = File.basename(sibling)
  path = File.directory?(companions) ? File.join(companions, name) : File.expand_path("../../#{sibling}", __dir__)
  gem name, path: path, require: false if File.directory?(path) && File.file?(File.join(path, "#{name}.gemspec"))
end

gem 'rubocop-legion'
gem 'sequel'
# Compile against the preview ABI instead of loading the precompiled SQLite extension.
gem 'sqlite3', force_ruby_platform: RUBY_VERSION.start_with?('4.1.') && RUBY_PATCHLEVEL.negative?

%w[lex-agentic-affect lex-agentic-learning lex-coldstart lex-synapse].each do |name|
  path = File.directory?(companions) ? File.join(companions, name) : File.expand_path("../#{name}", __dir__)
  gem name, path: path, require: false if File.directory?(path) && File.file?(File.join(path, "#{name}.gemspec"))
end
