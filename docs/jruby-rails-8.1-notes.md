# Running this Rails 8.1 app on JRuby

Notes on the JRuby-specific decisions, gotchas, and workarounds in this app. Most
diverge from a stock MRI Rails 8.1 app because a gem ships no JRuby (`java`
platform) build, or because the JVM behaves differently from CRuby at runtime.

- **Ruby engine:** JRuby `10.0.6.0` (see `.ruby-version`)
- **JVM:** Java 21 (matches the JDBC adapter's requirement; the Docker images use `jre21`/`jdk21`)
- **Database:** PostgreSQL via the ActiveRecord **JDBC** adapter (no native `pg` gem)

Set `JAVA_HOME` for any rake/rails/bundle invocation. On macOS:

```bash
export JAVA_HOME="$(/usr/libexec/java_home)"
```

---

## 1. PostgreSQL via the JDBC adapter

We use the **skunkworker fork** of `activerecord-jdbc-adapter`, `v81` branch, for
Rails 8.1 support — sourced as a Git dependency in the `Gemfile`:

```ruby
git "https://github.com/skunkworker/activerecord-jdbc-adapter.git",
    branch: "v81",
    glob: "{,activerecord-jdbcpostgresql-adapter/}*.gemspec" do
  gem "activerecord-jdbc-adapter", require: "arjdbc"
  gem "activerecord-jdbcpostgresql-adapter", require: false
end
```

The JDBC driver itself (`jdbc-postgres`) resolves from RubyGems and bundles the
connector, so **no system PostgreSQL client libraries are needed**.

### Build the native extension before first use

A Git checkout (unlike the released `-java` gem) does **not** ship the
precompiled `adapter_java.jar`. Build it once with:

```bash
bin/build_jdbc_extension
```

- Idempotent — a no-op if the jar already exists.
- Requires a JDK (`javac` + `jar`) on `PATH`; it runs `rake jar` inside the gem.
- `bin/setup` runs this automatically when `RUBY_ENGINE == "jruby"`.
- In Docker it runs in the JDK build stage (the runtime stage uses the JRE only).

---

## 2. Gems gated to MRI / not available on JRuby

Several gems ship no `java`-platform build, or pull in native deps that don't
build on JRuby. They are platform-restricted in the `Gemfile`:

| Gem | Restriction | Reason |
|-----|-------------|--------|
| `kamal` | `platforms: %i[mri windows]`, `require: false` | Pulls in native SSH gems (`bcrypt_pbkdf`, `ed25519`) that don't build on JRuby. It's a standalone deploy CLI — run it from an MRI Ruby. |
| `thruster` | `platforms: %i[mri windows]`, `require: false` | Ships native binaries with no `java`-platform build. Production runs bare Puma instead. |
| `debug` | `platforms: %i[mri windows]` | Native debugger; not used on JRuby. |
| `tzinfo-data` | `platforms: %i[windows jruby]` | Bundled **for** JRuby (and Windows), which lack system zoneinfo. |

---

## 3. Tailwind CSS — standalone CLI

`tailwindcss-ruby` ships no JRuby (`java` platform) binary. Use the **standalone
Tailwind CLI** and point `tailwindcss-rails` at it via an env var:

```bash
export TAILWINDCSS_INSTALL_DIR=/path/to/dir/containing/tailwindcss
```

In Docker we download the matching `tailwindcss-linux-{x64,arm64}` release into
`/usr/local/tailwindcss` and set `TAILWINDCSS_INSTALL_DIR` before
`assets:precompile`.

---

## 4. Running tests — use `bin/test`, not `bin/rails test`

On JRuby, `bin/rails test` and `rake test` fail in their in-process "prepare"
step: the Rails test runner re-loads `config/application` within the same
process, and that second `Bundler.require` trips a Zeitwerk implicit-namespace
autoload in `solid_queue` (`solid_queue/processes`) that JRuby does not resolve.

`bin/test` sidesteps this by loading Minitest directly in a single boot:

```bash
bin/test                      # all tests except system tests
bin/test test/models/...      # specific files
```

---

## 5. Dev-mode performance — use the evented file watcher

**Symptom:** every page in development took 600ms–1.6s, even though the DB
(~2ms) and view rendering (~10ms) were fast. The time did **not** show up in the
Rails `Completed in …` log line.

**Cause:** the default polling file watcher, `ActiveSupport::FileUpdateChecker`,
`stat()`s the entire asset tree on every `updated?` call — which costs **~470ms
on JRuby** (JVM file-stat is far slower than CRuby's). Worse, Propshaft's asset
**cache sweeper** runs that check **twice per request**: once in the
`Propshaft::Server` middleware (invisible to the Rails log) and again in a
controller `before_action`. The code reloader uses the same watcher.

**Fix:** switch to the evented watcher (`O(1)` in-memory flag updated by a
background thread), backed by the `listen` gem.

```ruby
# Gemfile
group :development do
  gem "listen"
end
```

```ruby
# config/environments/development.rb
config.file_watcher = ActiveSupport::EventedFileUpdateChecker
```

> Both changes are required. The gem alone does nothing — Rails defaults
> `config.file_watcher` to the polling checker unless you set it explicitly.

`listen` works on JRuby/macOS via `rb-fsevent` (and `rb-inotify` on Linux).

**Measured impact:**

| | Polling (default) | Evented (`listen`) |
|---|---|---|
| Propshaft cache sweeper (`execute_if_updated`) | ~470 ms | ~0.01 ms |
| Real Puma `GET /posts` | 600–1000 ms | ~35–44 ms |

---

## 6. PgBouncer / connection pooling

For the production-like local stack (`docker-compose.yml`,
`bin/pgbouncer_resilience`), the app talks to **PgBouncer in transaction-pooling
mode**, not Postgres directly. In that mode a server connection is returned to
the pool at the end of every transaction, so **server-side prepared statements
must be disabled**:

```bash
export DB_PREPARED_STATEMENTS=false
```

`config/database.yml` reads this (`prepared_statements: <%= ENV.fetch("DB_PREPARED_STATEMENTS", "true") != "false" %>`).
PgBouncer's `pgbouncer.ini` also sets `ignore_startup_parameters` for a few
parameters the pgjdbc driver / Rails send that PgBouncer doesn't track
(`extra_float_digits`, `options`, `IntervalStyle`, `search_path`).

This is **not** required for normal local development against a direct Postgres
connection (the default `prepared_statements: true` is fine there).

---

## 7. JRuby JIT tuning (`JRUBY_OPTS`)

JRuby starts in interpreted mode and JIT-compiles methods only after they cross a
call-count threshold; **invokedynamic** (the JVM's dynamic-call optimization) is
**off by default**. The defaults favor fast startup over steady-state throughput
— the opposite of what a long-running web server wants.

Inspect the active flags via the version banner — `-indy -jit` means both are
off, `+indy +jit` means both are on:

```bash
ruby -v   # …on 21.0.11 -indy -jit [arm64-darwin]
```

Aggressive JIT settings (exact JRuby property names from `ruby --properties`):

| Flag | Default | Aggressive | Effect |
|------|---------|------------|--------|
| `compile.invokedynamic` | `false` | `true` | Inline/optimize Ruby call sites via the JVM. Biggest steady-state win. |
| `invokedynamic.all` | `false` | `true` | Use invokedynamic for *everything* (ivars, constants, literals, handles). |
| `compile.fastest` | `false` | `true` | Enable all "mostly harmless" compiler optimizations. |
| `jit.threshold` | `50` | `0` | Compile every method on its first call (no interpret-first). |
| `jit.max` | `10000` | `-1` | No cap on number of methods compiled. |
| `jit.maxsize` | `3000` | `-1` | No cap on the bytecode size of a compilable method. |

Plus two JVM flags passed through with `-J` (aggressive invokedynamic emits a lot
of compiled code, and we want steady timings):

| Flag | Effect |
|------|--------|
| `-J-XX:ReservedCodeCacheSize=512m` | Headroom so a full JIT code cache doesn't silently stop compilation. |
| `-J-XX:+AlwaysPreTouch` | Fault in the heap at startup so GC page-touching doesn't add jitter to measured requests. |

```bash
export JRUBY_OPTS="-Xcompile.invokedynamic=true -Xinvokedynamic.all=true -Xcompile.fastest=true \
  -Xjit.threshold=0 -Xjit.max=-1 -Xjit.maxsize=-1 \
  -J-XX:ReservedCodeCacheSize=512m -J-XX:+AlwaysPreTouch"
```

> `invokedynamic.all` and `compile.fastest` mainly help longer, method-diverse
> workloads — the JVM needs many iterations to inline hot invokedynamic sites. On
> a short single-route benchmark they fall within run-to-run noise; run a few
> thousand requests (`bin/benchmark_requests 5000`) to see them separate.

> ⚠️ **`--dev` / `--debug` disable the JIT.** JRuby's `--dev` macro (often set in
> a shared `JRUBY_OPTS` via rbenv) turns the JIT *off* for fast startup. If your
> banner shows `-indy -jit` despite the flags above, an inherited `--dev` is
> overriding them — strip it. `bin/benchmark_requests` does this automatically.

**Trade-off:** aggressive JIT makes startup noticeably slower (everything is
compiled up front) but improves steady-state latency. It's worth it for a
long-running server and for benchmarking; it is *not* worth it for one-shot CLI
commands (`bin/rails console`, generators, `bin/test`) — leave those on the
defaults. For **production** (a persistent Puma), `-Xcompile.invokedynamic=true`
is the high-value, low-risk flag; `jit.threshold=0` mainly helps benchmarks where
you want peak performance immediately after warmup.

---

## 8. Benchmarking back-to-back requests

`bin/benchmark_requests` boots a real Puma server **with aggressive JIT**, warms
it up (the JIT needs traffic before it pays off), then fires N sequential
requests and reports the latency distribution. The warmup is reported separately
from the measured phase so the JIT payoff is visible.

```bash
bin/benchmark_requests [N] [PATH]
#   N      measured requests after warmup   (default 500)
#   PATH   request path                     (default /posts)

# Env knobs:
#   PORT=3025          host port for the benchmark server
#   WARMUP=100         requests fired (and discarded) before measuring
#   BENCH_JRUBY_OPTS   exact JRUBY_OPTS to use, bypassing the aggressive defaults
#   KEEP_SERVER=1      leave the server running on exit
```

The script preserves inherited JVM/heap flags (e.g. `-J-Xmx2g`) but strips
`--dev`/`--debug` and appends the aggressive JIT flags from §7, so the banner it
prints should read `+indy +jit`.

Example (Apple Silicon, `/posts`, after the evented-watcher fix from §5):

```
[bench] ... +indy +jit [arm64-darwin]
[bench] cold request: 34.7ms
[bench] ==================== RESULTS ====================
  requests   : 200
  wall clock : 9.24s   (21.7 req/s sequential)
  min        :    18.6 ms
  median     :    22.5 ms
  p95        :    29.5 ms
  p99        :    38.5 ms
  max        :    40.7 ms
```

For reference, the same run with the JIT disabled (`--dev`) measured ~30 ms
median / ~66 ms p99 — so aggressive JIT trims steady-state latency by ~25–40%.
(Both are a world away from the ~600–1000 ms pages caused by the polling file
watcher in §5 — fix that first; it dwarfs the JIT difference.)

---

## 9. Docker / production

- Base/runtime image: `jruby:10.0.6.0-jre21`; build stage: `jruby:10.0.6.0-jdk21`
  (the JDK is needed to compile the JDBC adapter's native extension).
- No PostgreSQL client packages installed — the JDBC driver bundles the connector.
- `bin/build_jdbc_extension` runs in the build stage; standalone Tailwind CLI is
  installed and `TAILWINDCSS_INSTALL_DIR` is set before `assets:precompile`.
- The default command is bare Puma (`bin/rails server`) since Thruster has no
  JRuby build.

---

## Quick reference

```bash
export JAVA_HOME="$(/usr/libexec/java_home)"   # macOS

bin/setup                      # bundle + build JDBC jar + db:prepare + start dev server
bin/build_jdbc_extension       # (re)build adapter_java.jar — required after a clean bundle
bin/test                       # run the suite (NOT bin/rails test)
bin/benchmark_requests         # back-to-back request benchmark w/ aggressive JIT
bin/pgbouncer_resilience       # production-like PgBouncer stack + resilience sim

# Aggressive JIT for a long-running server / benchmarking (see §7):
export JRUBY_OPTS="-Xcompile.invokedynamic=true -Xinvokedynamic.all=true -Xcompile.fastest=true \
  -Xjit.threshold=0 -Xjit.max=-1 -Xjit.maxsize=-1 \
  -J-XX:ReservedCodeCacheSize=512m -J-XX:+AlwaysPreTouch"
```
