ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

# Load environment variables from .env early in boot for all commands (server, console, rake).
begin
  require "dotenv/load"
rescue LoadError
  # dotenv-rails not installed in this environment; skip.
end

require "bundler/setup" # Set up gems listed in the Gemfile.
require "bootsnap/setup" # Speed up boot time by caching expensive operations.
