# Library API: design

## Intent

A recruitment task for a Ruby on Rails developer role (brief: "Recruitment Task: Ruby on Rails Developer", Momentum). Library staff use a JSON API to track books and their borrowings; readers get email reminders before and on the due date. The reviewer judges design decisions, code quality and tests, and must be able to run it with `docker compose up`.

## Goals

- Add, delete (soft) and list books; each book in the list shows whether it is available or borrowed.
- Show one book with its full borrowing history: borrow date, return date, reader's data.
- Borrow and return a book. A loan lasts 30 days.
- Email reminders: 3 days before the due date and on the due date. Emails are logged and have mailer previews; nothing is sent for real.
- Add and list readers, so the API is usable end to end (our addition).
- `docker compose up` gives a working, seeded app on PostgreSQL.
- Short README: key decisions, additions and why, limitations, ideas.

## Non-goals

Authentication and authorization, real email delivery, pagination, search, editing books or readers, deleting readers, a web UI.

## Anti-goals

- Anything that makes the reviewer do manual steps after `docker compose up`.
- Over-engineering: service layers, serializer gems or patterns the task does not need.
- Duplicate or wrong reminders (e.g. a reminder for a returned book).

## Constraints

Ruby 4.0, Rails 8.1, PostgreSQL, Sidekiq on Redis, Docker Compose. Rules from `AGENTS.md`: tests first, hermetic tests, Rails defaults, no secrets in the repo.

## Approaches

How readers get into the system:

| Approach | Trade-off |
|---|---|
| Seed data only | Least code; staff cannot add a reader, so the API is not usable on its own. |
| `POST /readers` and `GET /readers` (picked) | About 30 more lines; the API works end to end. |

Picked by the user: reader endpoints.

How reminders are scheduled:

| Approach | Trade-off |
|---|---|
| Schedule two delayed jobs per borrowing at borrow time | Jobs must be cancelled or checked on return; lost if the queue is reset. |
| Daily recurring job that sweeps active borrowings (picked) | One idempotent job; returned books drop out naturally; catches up after downtime. |

Our call: the daily sweep.

What deleting a book does:

| Approach | Trade-off |
|---|---|
| Hard delete with its borrowings | Simplest; history is lost. |
| Soft delete, history kept (picked) | One column and a scope; history stays for future statistics. |

Picked by the user: soft delete, hand-rolled (`deleted_at` and a scope), no gem. Serial numbers stay unique across all books, deleted ones included, so a serial number always identifies one physical book in the history.

Background jobs:

| Approach | Trade-off |
|---|---|
| Solid Queue (Rails 8 default) | No extra service; runs on PostgreSQL. |
| Sidekiq with sidekiq-cron (picked) | Industry standard, Redis-backed; needs a Redis and a worker container; recurring jobs come from sidekiq-cron because Sidekiq OSS has none. |

Picked by the user: Sidekiq.

## Design

### Data

- `books`: `serial_number` (string, exactly six digits), `title`, `author`, all `NOT NULL`, plus nullable `deleted_at`. Stored as a string so leading zeros survive; a check constraint enforces `^\d{6}$`. A plain unique index on `serial_number` covers all books, deleted ones included: a deleted book's serial number cannot be reused.
- `readers`: `card_number` (string, six digits, unique, check constraint), `name`, `email` (unique, case-insensitive: unique index on `lower(email)`, normalized with `normalizes`).
- `borrowings`: `book_id`, `reader_id` (foreign keys), `borrowed_at` (datetime), `due_on` (date, `borrowed_at` date + 30 days), `returned_at` (nullable), `due_soon_reminder_sent_at`, `due_today_reminder_sent_at` (nullable). A partial unique index on `book_id WHERE returned_at IS NULL` guarantees at most one active borrowing per book.
- Model validations mirror every constraint so the API returns 422 with messages, not 500.

### Endpoints

Books are addressed by serial number, readers by card number.

| Method and path | Purpose | Success |
|---|---|---|
| `GET /books` | All books, each with `status` (`available`/`borrowed`) and `current_borrowing` (reader, `borrowed_at`, `due_on`, `overdue`) or `null` | 200 |
| `POST /books` | Add a book: `serial_number`, `title`, `author` | 201 |
| `GET /books/:serial_number` | Book plus `borrowings`, newest first, each with `borrowed_at`, `due_on`, `returned_at`, reader | 200 |
| `DELETE /books/:serial_number` | Soft delete: sets `deleted_at`, keeps the book and its borrowings | 204 |
| `POST /books/:serial_number/borrowing` | Borrow: body `card_number` | 201 |
| `DELETE /books/:serial_number/borrowing` | Return the book | 200 |
| `GET /readers` | All readers | 200 |
| `POST /readers` | Add a reader: `card_number`, `name`, `email` | 201 |

Deleted books are invisible to the API: lists and lookups use a `Book.kept` scope (explicit, no `default_scope`), so a deleted serial number returns 404 on lookup, and adding a book with that serial number returns 422 (taken).

Errors, one JSON shape each: 404 `{ "error": "..." }` for unknown book or reader; 422 `{ "errors": { "field": ["..."] } }` for invalid input; 409 `{ "error": "..." }` for state conflicts: borrowing a borrowed book, returning an available one, deleting a borrowed book.

Responses are rendered with Jbuilder views. Timestamps are ISO 8601, UTC.

### Reminders

- `ReturnReminderJob` runs daily at 08:00 UTC via sidekiq-cron (`config/schedule.yml`, loaded in the Sidekiq server initializer). Active Job uses the `:sidekiq` adapter outside tests; tests use the `:test` adapter and need no Redis.
- Due soon: active borrowings with `today < due_on <= today + 3` and no `due_soon_reminder_sent_at`. Due today: active borrowings with `due_on == today` and no `due_today_reminder_sent_at`. The `<=` lets a missed day catch up; the timestamps make reruns safe.
- `BorrowingMailer#due_soon` and `#due_today`, delivered with `deliver_later`. Plain text and HTML templates with title, author, due date. Mailer previews for both.
- Delivery method `:test` outside tests too, so mail is only logged (full payload in the log at debug level) and visible in previews.

### Docker

- `compose.yaml`: `db` (postgres, named volume, healthcheck), `redis` (healthcheck), `web` and `worker`, both built from one development `Dockerfile` and depending on healthy `db` and `redis`.
- `web` runs `bin/rails db:prepare` (creates, migrates, seeds on first run) and then Puma on port 3000. `worker` runs `bundle exec sidekiq`.
- Runs in the development environment so mailer previews at `/rails/mailers` work and no secrets are needed. The README states this as a limitation.
- Seeds: a few books and readers, one active borrowing, one returned.

### Tests

Minitest with fixtures. Model tests for validations and constraints, request tests for every endpoint and error path, mailer tests, job tests with `travel_to` for the reminder windows and idempotency. `bin/ci` runs RuboCop, Brakeman, bundler-audit and the tests. Final check: `docker compose up` on a clean checkout, then exercise every endpoint with curl and open the mailer previews.

### Repository changes

- Rails app generated with `rails new . --api -d postgresql --skip-solid`.
- `AGENTS.md` updated: PostgreSQL, API mode, Jbuilder, Sidekiq, request tests instead of system tests, Docker commands.
- `README.md` rewritten for the reviewer.

## Left to the builder

Exact JSON field order, seed contents, mailer copy, Ruby style details beyond RuboCop.
