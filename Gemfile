source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.3"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use Tailwind CSS [https://github.com/rails/tailwindcss-rails]
gem "tailwindcss-rails"
# Use the ActiveRecord JDBC adapter (JRuby) for PostgreSQL.
# Sourced from the skunkworker fork's v81 branch (Rails 8.1 support) instead of the
# mainline gem. The glob pulls the base gem (root) and the postgres adapter (subdir),
# while jdbc-postgres (the JDBC driver) resolves from RubyGems.
git "https://github.com/skunkworker/activerecord-jdbc-adapter.git",
    branch: "v81",
    glob: "{,activerecord-jdbcpostgresql-adapter/}*.gemspec" do
  gem "activerecord-jdbc-adapter", require: "arjdbc"
  gem "activerecord-jdbcpostgresql-adapter", require: false
end
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
# Kamal pulls in native SSH gems (bcrypt_pbkdf, ed25519) that don't build on JRuby;
# it's a standalone deploy CLI, so run it from an MRI Ruby instead.
gem "kamal", require: false, platforms: %i[ mri windows ]

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
# Thruster ships native binaries with no JRuby (java platform) build, so limit it to MRI.
gem "thruster", require: false, platforms: %i[ mri windows ]

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem "image_processing", "~> 1.2"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"

  # Evented file watching so Rails' code reloader and Propshaft's asset cache
  # sweeper use ActiveSupport::EventedFileUpdateChecker (O(1) flag check) instead
  # of the polling FileUpdateChecker, whose per-request stat() of the whole asset
  # tree costs ~470ms on JRuby. See config/environments/development.rb.
  gem "listen"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "selenium-webdriver"
end
