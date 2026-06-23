# syntax=docker/dockerfile:1
# check=error=true

# This Dockerfile is designed for production, not development. Use with Kamal or build'n'run by hand:
# docker build -t myapp .
# docker run -d -p 80:3000 -e RAILS_MASTER_KEY=<value from config/master.key> --name myapp myapp

# For a containerized dev environment, see Dev Containers: https://guides.rubyonrails.org/getting_started_with_devcontainer.html

# This app runs on JRuby. Java 21 matches the activerecord-jdbc-adapter (v81) requirement.
ARG JRUBY_VERSION=10.0.6.0
FROM jruby:${JRUBY_VERSION}-jre21 AS base

# Rails app lives here
WORKDIR /rails

# Install base packages. libvips powers Active Storage variants; curl is handy for health checks.
# No PostgreSQL client libraries are required — the JDBC driver (jdbc-postgres) ships the connector.
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libvips && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Set production environment
ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development"

# Throw-away build stage to reduce size of final image.
# Use the JDK image: compiling the activerecord-jdbc-adapter native extension needs javac/jar.
FROM jruby:${JRUBY_VERSION}-jdk21 AS build

WORKDIR /rails

ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development"

# Install packages needed to build gems and to fetch the Git-sourced adapter (git).
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential curl git libvips libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Install application gems
COPY vendor/* ./vendor/
COPY Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git

# Copy application code
COPY . .

# Compile the JDBC adapter's native Java extension. The Git checkout (skunkworker v81 fork)
# does not ship the precompiled adapter_java.jar that the released -java gem would, so build it.
RUN bin/build_jdbc_extension

# tailwindcss-ruby ships no JRuby (java platform) binary, so install the standalone Tailwind CLI
# and point tailwindcss-rails at it via TAILWINDCSS_INSTALL_DIR for assets:precompile.
ARG TARGETARCH
RUN set -eux; \
    case "${TARGETARCH:-amd64}" in \
      arm64) TW_ARCH=arm64 ;; \
      *)     TW_ARCH=x64 ;; \
    esac; \
    mkdir -p /usr/local/tailwindcss; \
    curl -fsSL -o /usr/local/tailwindcss/tailwindcss \
      "https://github.com/tailwindlabs/tailwindcss/releases/download/v4.3.1/tailwindcss-linux-${TW_ARCH}"; \
    chmod +x /usr/local/tailwindcss/tailwindcss
ENV TAILWINDCSS_INSTALL_DIR="/usr/local/tailwindcss"

# Precompiling assets for production without requiring secret RAILS_MASTER_KEY
RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile




# Final stage for app image
FROM base

# Run and own only the runtime files as a non-root user for security
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
USER 1000:1000

# Copy built artifacts: gems, application
COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --chown=rails:rails --from=build /rails /rails

# Entrypoint prepares the database.
ENTRYPOINT ["/rails/bin/docker-entrypoint"]

# Start the Puma server by default (Thruster has no JRuby build); this can be overwritten at runtime.
EXPOSE 3000
CMD ["./bin/rails", "server"]
