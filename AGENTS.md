# AGENTS.md

How to work in this repository. The reasons behind these rules: `docs/principles.md`.

## Project

A JSON API for library staff: books (soft-deleted, addressed by six-digit serial number), readers (six-digit card number), borrowing and returning with a 30-day loan, and daily email reminders before and on the due date. A recruitment task; the reviewer runs it with `docker compose up`.

## Stack

Ruby 4.0, Rails 8.1 in API mode, PostgreSQL, Jbuilder, Sidekiq with sidekiq-cron on Redis, Docker Compose, Minitest with request tests, RuboCop (rails-omakase), Brakeman, bundler-audit. No Hotwire, Tailwind or Capybara. Prefer Rails defaults and boring, popular, mainstream technology.

## Commands

```
docker compose up             # the whole app: db, redis, web, worker
docker compose up -d db redis # services only, for local development
bin/setup        # install gems, prepare the database, start the app
bin/rails server # local API server
bundle exec sidekiq # local worker
bin/rails test   # model, request, mailer and job tests
bin/rubocop      # lint
bin/brakeman     # security scan
bin/ci           # every check CI runs
```

## Structure

Standard Rails layout. Tests mirror `app/` under `test/`. Design notes and plans live in `docs/`.

## Implementation basics

- English everywhere: code, comments, identifiers, docs, commit messages, README.
- Every file ends with a newline.
- Do not change user-facing copy unless asked.
- A comment about one variable or setting goes on its line, to the right, in a few words: `MAX = 120 # 4x the default, for system tests`. Comments above a line are for a group or a block.
- Numbers in YAML and env files are unquoted; quote only values YAML would misread, such as `true`, `yes` or `0123`.
- `README.md` is the newcomer's guide: the idea, installation, a repository map. No runbooks; a command's details live in its `--help`.
- Never edit generated files by hand (`db/schema.rb`, `Gemfile.lock`). Change the source and regenerate.
- Shared files name no path in one person's home directory.
- No secrets in the repository. Use Rails credentials or env variables; commit only `.env.example`, which names the variables. Never commit `config/master.key`.
- When planning is requested, deliver a plan within minutes; present what you know and ask targeted questions rather than exploring indefinitely.

## Rails conventions

- Use generators (`bin/rails g model|controller|migration`) and keep their output idiomatic.
- RESTful resources and the seven standard actions; a new noun beats a custom action.
- Thin controllers, strong parameters via `params.expect`. Business logic in models; extract a plain Ruby object only when a model grows a separate responsibility.
- Data integrity in the database: `null: false`, foreign keys, unique indexes, mirrored by validations.
- Migrations are reversible. Avoid N+1 queries: `includes`, `strict_loading` where it helps.
- JSON rendered with Jbuilder views; no serializer gems.
- Background work goes to Active Job on Sidekiq; recurring jobs in `config/schedule.yml`.

## Testing

- Untested is unfinished: model, request, mailer and job tests.
- Tests come first: write the failing test, then the code.
- Tests assert behavior: no assertion-free tests, no snapshot-only tests of logic.
- Tests are hermetic and deterministic: no real network or third-party APIs (WebMock), fixed time (`travel_to`) and randomness, fixtures for data. A flaky test is fixed immediately.
- Green tests are not the finish line: run the app and use the change for real before claiming done.

## Strategy

1. Write a plan with success criteria for each phase to be checked off. Include project scaffolding and rigorous unit testing.
2. Execute the plan, ensuring all criteria are met.
3. Exercise the API with curl against `docker compose up`, fixing defects.
4. Only complete when the MVP is finished and tested, `bin/ci` is green, and the server is running and ready for the user.

## Coding standards

1. Use the latest versions of gems and idiomatic Rails approaches as of today.
2. Keep it simple: NEVER over-engineer, ALWAYS simplify, NO unnecessary defensive programming. No extra features.
3. Be concise. Keep README minimal. IMPORTANT: no emojis ever.
4. Encode, don't exhort: when the same correction is needed twice, turn it into a RuboCop rule, test, database constraint or check. A line here is the fallback.
5. Context is a budget: small files, focused classes, short root docs.
