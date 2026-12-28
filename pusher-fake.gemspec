# frozen_string_literal: true

Gem::Specification.new do |s|
  s.name        = "pusher-fake"
  s.version     = "7.0.0"
  s.platform    = Gem::Platform::RUBY
  s.authors     = ["Tristan Dunn"]
  s.email       = "hello@tristandunn.com"
  s.homepage    = "https://github.com/tristandunn/pusher-fake"
  s.summary     = "A fake Pusher server for development and testing."
  s.description = "A fake Pusher server for development and testing."
  s.license     = "MIT"
  s.metadata    = {
    "bug_tracker_uri"       => "https://github.com/tristandunn/pusher-fake/issues",
    "changelog_uri"         => "https://github.com/tristandunn/pusher-fake/blob/main/CHANGELOG.markdown",
    "rubygems_mfa_required" => "true"
  }

  s.files        = Dir["lib/**/*"].to_a
  s.executables << "pusher-fake"
  s.require_path = "lib"

  s.required_ruby_version = ">= 3.4"

  s.add_dependency "json",             ">= 2.9.1"
  s.add_dependency "net-http",         ">= 0.6.0"
  s.add_dependency "openssl",          ">= 3.3.0"
  s.add_dependency "optparse",         ">= 0.6.0"
  s.add_dependency "puma",             ">= 8"
  s.add_dependency "pusher",           ">= 2"
  s.add_dependency "rack",             ">= 3"
  s.add_dependency "websocket-driver", ">= 0.9"
end
