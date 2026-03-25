# Legacy Ecommerce — Dockerization

This repo contains a legacy Ruby/Sinatra e-commerce application that was originally written around 2019–2022 by developers who no longer work at the company. The codebase has hardcoded paths, comments referencing people named Marek and Tomek, and a README that says "not tested on Ubuntu 22.04". The goal of this project was to containerize it without rewriting the application logic — just making it run reliably in Docker across dev and prod environments.

The `main` branch has the original legacy code as it was. The `dockerization` branch has everything I built on top of it.

---

## Stack

The application consists of 8 services:

- **webapp** — Sinatra app served by Puma, handles HTTP requests
- **order-service** — RabbitMQ worker, processes payments for new orders
- **email-service** — RabbitMQ worker, sends transactional emails
- **payment-service** — RabbitMQ worker, handles inventory updates
- **postgres** — PostgreSQL 14, main database
- **redis** — Redis 7, used for sessions and cart state
- **rabbitmq** — RabbitMQ 3 with management plugin, message broker
- **proxy** — Nginx, reverse proxy in front of the webapp

---

## Project structure

```
.
├── app/                          # Application code
│   ├── Dockerfile                # Production image
│   ├── Dockerfile.dev            # Development image (rerun, dev gems)
│   ├── app.rb                    # Main Sinatra application
│   ├── config.ru                 # Rack entrypoint
│   ├── Gemfile / Gemfile.lock
│   ├── db/
│   │   ├── schema.sql            # Database schema
│   │   └── seeds.sql             # Seed data with test users and products
│   ├── models/                   # Data models (User, Product, Order, Cart)
│   ├── services/                 # PaymentGateway, EmailService, InventoryService
│   ├── workers/                  # RabbitMQ workers (order, email, payment/inventory)
│   ├── views/                    # ERB templates
│   ├── public/                   # Static assets (CSS, JS)
│   ├── scripts/
│   │   └── start_app.sh          # Webapp entrypoint script
│   ├── logs/                     # Log files (gitignored, .gitkeep tracks dir)
│   ├── tmp/                      # Temp files (gitignored)
│   └── pids/                     # PID files (gitignored)
├── proxy/
│   ├── Dockerfile                # Nginx image
│   └── nginx.conf                # Reverse proxy config
├── scripts/
│   └── build_and_push.sh         # Builds and pushes images to Docker Hub
├── tests/
│   ├── tests_dev.txt             # Dev environment smoke test output
│   └── tests_prod.txt            # Prod environment smoke test output
├── docker-compose.yml            # Base service definitions
├── docker-compose.dev.yml        # Dev overrides
├── docker-compose.prod.yml       # Prod overrides
├── .env.dev                      # Dev environment variables (not committed)
├── .env.prod                     # Prod environment variables (not committed)
├── .env.prod.example             # Prod env template (committed, no secrets)
└── README.md
```

---

## Running locally (dev)

```bash
docker compose -f docker-compose.yml -f docker-compose.dev.yml --env-file .env.dev up -d
```

If images aren't built yet, Docker will build them automatically from `Dockerfile.dev`. The app will be available at `http://localhost` (via Nginx proxy) or `http://localhost:4567` (direct).

Dev environment features:
- Bind mount `./app:/app` so code changes reflect immediately
- `rerun` watches `**/*.rb` and hot-reloads workers and the webapp
- MailCatcher at `http://localhost:1080` catches outgoing emails
- RabbitMQ management UI at `http://localhost:15672` (guest/guest)
- PostgreSQL exposed on `localhost:5432`
- Redis exposed on `localhost:6379`

Test credentials (from seeds):
- Admin: `admin@test.com` / `admin123`
- Customer: `jan.kowalski@test.com` / `user123`

To stop and clean up:

```bash
docker compose -f docker-compose.yml -f docker-compose.dev.yml --env-file .env.dev down -v
```

---

## Running in production

Production uses pre-built images from Docker Hub. You don't need the source code to run it — just the compose files and a `.env.prod` file.

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml --env-file .env.prod up -d
```

To stop:

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml --env-file .env.prod down -v
```

---

## Building and pushing production images

```bash
./scripts/build_and_push.sh 1.4.2
```

This builds `kacperprzybyla/ecommerce-webapp:1.4.2` from `app/Dockerfile` and `kacperprzybyla/ecommerce-proxy:1.4.2` from `proxy/Dockerfile`, tags both as `latest`, and pushes to Docker Hub.

---

## Architectural decisions

**Two Dockerfiles per service, not one**

The webapp and workers share the same codebase, so there's one `Dockerfile` for production and one `Dockerfile.dev` for development. The dev image installs all gems including `rerun` and `pry-byebug`. The prod image uses `bundle install --without development test` to keep the image lean. The build script always uses the production `Dockerfile` without needing `-f`.

**Compose override pattern**

`docker-compose.yml` defines the base services — image names, networks, healthchecks, dependencies. `docker-compose.dev.yml` and `docker-compose.prod.yml` override what's specific to each environment — bind mounts, ports, resource limits, restart policies, env files. This keeps the base file clean and avoids duplication.

**All configuration in environment variables**

The original code had hardcoded paths and a comment saying "YAML config doesn't work on Marek's server". All of that was moved to environment variables loaded from `.env.dev` or `.env.prod`. The `config/` directory was removed entirely since it had no purpose once everything was in env vars.

**Healthchecks with proper conditions**

RabbitMQ healthcheck uses `rabbitmq-diagnostics check_port_listener 5672` instead of a generic ping. This checks that the AMQP port is actually accepting connections, not just that the process is running. Workers depend on `service_healthy` so they don't start before the broker is ready.

**Workers with restart: on-failure in dev**

Workers connect to RabbitMQ on startup. If RabbitMQ isn't ready yet despite the healthcheck, the worker fails and Docker restarts it. `restart: on-failure` handles this gracefully in dev. In prod, `restart: unless-stopped` keeps workers running through any unexpected crashes.

**Multi-stage build**

Both Dockerfiles use a two-stage build. The builder stage installs build tools (`build-essential`, `libpq-dev`) and compiles gems. The final stage copies only the compiled bundle, so the production image doesn't contain gcc, make, or any build toolchain.

**Non-root user**

The production image creates a dedicated `appuser` (UID 1001) and drops privileges before running the app. This is a basic security measure — the process running inside the container doesn't have root access to the container filesystem.

**BUNDLE_FORCE_RUBY_PLATFORM=1**

Some gems like `pg` have precompiled binaries for specific platforms. The precompiled `pg` binary that was locked in `Gemfile.lock` had been removed from rubygems, causing bundle install to fail with a cryptic "can no longer be found in that source" error. Setting `BUNDLE_FORCE_RUBY_PLATFORM=1` forces bundler to compile all native extensions from source instead of downloading prebuilt binaries, which is more reliable across different environments.

**MailCatcher for dev email testing**

The email worker connects to an SMTP server configured via `SMTP_HOST` and `SMTP_PORT`. In dev, this points to a MailCatcher container which accepts all emails without actually sending them. The web UI at `localhost:1080` shows everything the app sends. In prod, these vars point to a real SMTP server.

**$stdout.sync = true in workers**

Ruby buffers stdout by default when it's not connected to a TTY. In development, `tty: true` in the compose file forces a pseudo-TTY which disables buffering. In production, there's no TTY, so worker logs were silently buffered and never appeared in `docker logs`. Adding `$stdout.sync = true` at the top of each worker disables buffering regardless of TTY state. This is a code change, but it's an infrastructure concern — the application logic is unchanged.

---

## Problems encountered

**Bundler version mismatch**

`Dockerfile` originally had `gem install bundler -v 2.3.7` but `Gemfile.lock` was generated with bundler 2.4.19. Bundler 2.3.x had a known issue where it couldn't resolve gems from rubygems.org after they changed their API. The fix was to match the bundler version in the Dockerfile to what's in `BUNDLED WITH` in `Gemfile.lock`.

**Precompiled native extension for wrong platform**

`Gemfile.lock` had `pg (1.6.3-x86_64-linux)` — a precompiled binary that was removed from rubygems. Bundle install failed even though the gem existed. Fixed by adding `force_ruby_platform: true` to the `pg` entry in `Gemfile` and setting `BUNDLE_FORCE_RUBY_PLATFORM=1` in the Dockerfile, which forces compilation from source.

**pry-byebug incompatible with Ruby 2.7**

`pry-byebug 3.12.0` depends on `byebug ~> 13.0`, and `byebug 13.0` requires Ruby >= 3.2.0. The app runs on Ruby 2.7. Fixed by pinning `pry-byebug` to `~> 3.10.0` in the Gemfile.

**Docker build cache serving stale gems**

After fixing gem issues, Docker kept using cached layers with the broken gems. `docker compose build --no-cache` wasn't enough — the cache lived at the Docker daemon level. Fixed with `docker builder prune -a` before rebuilding.

**exec as first element in worker command array**

Worker commands in `docker-compose.dev.yml` started with `"exec"` in the array form. `exec` is a shell builtin, not a standalone executable in `$PATH`. Removed `exec` from the beginning of the array.

**Nginx events block in wrong config file**

`nginx.conf` had an `events {}` block which belongs in the main nginx config, not in a file placed in `/etc/nginx/conf.d/`. Files in `conf.d/` are included inside the `http {}` block and can only contain `server {}` blocks. Moved `events {}` to the proper location.

**Permission mismatch on bind-mounted directories**

After removing `:ro`, the directories on the host were owned by UID 1000 (the developer's user) while the container ran as `appuser` (UID 1001). Fixed with `chmod 777` on the relevant directories on the host, and added `.gitkeep` files so git tracks the empty directories without tracking log files.

**Race condition on RabbitMQ startup**

Workers started before RabbitMQ was ready to accept AMQP connections. The healthcheck was only checking that the RabbitMQ process was alive, not that port 5672 was open. Fixed by changing the healthcheck to `rabbitmq-diagnostics check_port_listener 5672` and adding `restart: on-failure` to workers so they retry if they fail to connect.

**Bash syntax error in start_app.sh**

`[ "$ENVIRONMENT" = "development"]` — missing space before `]`. This caused the if condition to always fail, so Puma started without the port and bind flags from environment variables.

**Puma ignoring Sinatra's port configuration**

When Puma is launched externally via `config.ru`, it ignores the port set with `set :port` inside the Sinatra app. It was starting on port 9292 instead of 4567. Fixed by passing `--bind tcp://$SINATRA_BIND:$SINATRA_PORT` directly to Puma in `start_app.sh`.

**Missing exec before Puma in start_app.sh**

Without `exec`, bash stays as PID 1 and spawns Puma as a child process. This means signals like SIGTERM sent by Docker don't reach Puma. Fixed by adding `exec` before the `bundle exec puma` call so Puma becomes PID 1 directly.

**Workers not logging in production**

In development, `tty: true` in the compose file gives workers a pseudo-TTY, which makes Ruby use unbuffered stdout. In production there's no TTY, so Ruby buffers stdout by default. Worker logs appeared in `docker logs` only after the buffer filled up or the process exited. Fixed by adding `$stdout.sync = true` and `$stderr.sync = true` at the top of each worker file, before the logger is initialized.

**Missing tmp/pids directory in production image**

The Dockerfile created `/app/logs`, `/app/tmp`, and `/app/pids` — but workers write PID files to `/app/tmp/pids/` (a subdirectory of tmp). That path didn't exist in the image so workers crashed on startup with `No such file or directory`. Fixed by changing the mkdir command to `mkdir -p /app/logs /app/tmp/pids /app/pids`.

---

## What's intentionally not fixed

- The payment gateway uses a mock response (`MOCK_TXN_*`) because `PAYMENT_BASE_URL` is a placeholder. In a real deployment this would point to an actual payment provider.
- SMTP in production points to a placeholder domain. Real deployment needs valid SMTP credentials.
- `RACK_SESSION_SECRET` is the same in dev and prod. In a real deployment this should be a randomly generated secret unique to production.
- The app has several `TODO` comments and debug `puts` statements left by the original developers. These are in the application code and outside the scope of this dockerization.