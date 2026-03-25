FROM ruby:2.7-slim AS builder

RUN apt-get update && apt-get install -y build-essential libpq-dev

RUN gem install bundler -v 2.4.19

WORKDIR /app

ENV BUNDLE_FORCE_RUBY_PLATFORM=1

COPY Gemfile* .

RUN bundle install --without development test


FROM ruby:2.7-slim

LABEL org.opencontainers.image.title="Main Web App" \
      org.opencontainers.image.version="1.4.2" \
      org.opencontainers.image.description="All app code - for main web app and for workers."

RUN apt-get update && apt-get install -y libpq5 postgresql-client

RUN groupadd -r appuser && \
    useradd -r -g appuser -u 1001 appuser

WORKDIR /app

ENV BUNDLE_FORCE_RUBY_PLATFORM=1

COPY --from=builder /usr/local/bundle /usr/local/bundle

RUN mkdir -p /app/logs /app/tmp/pids /app/pids && \
    chown -R appuser:appuser /app/logs /app/tmp /app/pids

COPY . .

RUN chmod +x ./scripts/start_app.sh

RUN chown -R appuser:appuser /app

USER appuser

EXPOSE 4567

CMD ["./scripts/start_app.sh"]