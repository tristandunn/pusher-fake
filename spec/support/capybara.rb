# frozen_string_literal: true

require "capybara/rspec"

Capybara.app = PusherFake::Testing::Application.new
Capybara.server = :puma, { Silent: true }
Capybara.default_driver = :selenium_chrome_headless_pinned

Capybara.register_driver :selenium_chrome_headless_pinned do |app|
  if Gem.loaded_specs["capybara"].version > Gem::Version.new("3.40.0")
    raise "Check if the workaround in #{__FILE__} is still needed. (teamcapybara/capybara#2865)"
  end

  driver = Capybara.drivers[:selenium_chrome_headless].call(app)

  # Chrome 158 rejects the wildcard origin Capybara 3.40.0 passes when
  # resetting sessions.
  driver.options[:options].browser_version = "157"

  # The pinned Chrome is downloaded so a sandbox cannot be started.
  if ENV["CI"]
    driver.options[:options].add_argument("--no-sandbox")
  end

  driver
end
