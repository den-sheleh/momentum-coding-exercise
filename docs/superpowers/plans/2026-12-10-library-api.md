# Library API Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Rails JSON API for library staff to manage books, readers and borrowings, with daily email reminders, runnable with `docker compose up`.

**Architecture:** Rails 8.1 API-only app on PostgreSQL. Three models (Book with soft delete, Reader, Borrowing) with integrity enforced in the database; thin controllers rendering Jbuilder views; a daily sidekiq-cron job sends reminder mail that is only logged. Docker Compose runs `db`, `redis`, `web` (Puma) and `worker` (Sidekiq) in the development environment.

**Tech Stack:** Ruby 4.0.10 (mise), Rails 8.1.4.x, PostgreSQL (latest major image), Jbuilder, Sidekiq 8.1 with sidekiq-cron 2.4 on Redis 8, Minitest, RuboCop rails-omakase, Brakeman, bundler-audit, Docker Compose.

**Spec:** `docs/superpowers/specs/2026-12-10-library-api-design.md`

## Global Constraints

- Ruby and Rails commands run through mise until the shell activates it: prefix with `mise exec --` (e.g. `mise exec -- bin/rails test`).
- Serial numbers and card numbers: strings matching `\A\d{6}\z`, enforced by validation and a database check constraint.
- Loan period: 30 days; `due_on = borrowed_at.to_date + 30`.
- Reminders: due soon when `today < due_on <= today + 3`; due today when `due_on == today`; each sent at most once per borrowing.
- Error JSON: 404 `{ "error": "..." }`, 409 `{ "error": "..." }`, 422 `{ "errors": { "field": ["..."] } }`, 400 `{ "error": "..." }` for missing parameters.
- Deleted books are excluded via the explicit `Book.kept` scope; no `default_scope`. Serial numbers are unique across all books, deleted ones included.
- Active Job adapter: `:sidekiq` in development and production, `:test` in tests; no test needs Redis.
- Timestamps in JSON are ISO 8601 UTC; dates are `YYYY-MM-DD`. `config.time_zone` stays UTC.
- Rules from `AGENTS.md`: English, tests first, hermetic tests, no secrets, no emojis, every file ends with a newline.

## Review Focus

- Two staff members borrow the same book at the same moment: the partial unique index raises `ActiveRecord::RecordNotUnique`; the API must answer 409, not 500 (Task 4, `test_borrow_translates_unique_violation_to_conflict`).
- Email duplicates differing only in case or surrounding spaces (`" Ann@Example.com "` vs `ann@example.com`): 422, not a second reader (Task 2).
- Serial numbers sent as JSON numbers (`12345`, `123456`) or with five/seven digits: six-digit integers are accepted as `"123456"`, anything else gets 422 (Task 3).
- A deleted book's serial number: lookups, borrow and return give 404; adding a new book with the same serial gives 422 `serial_number` taken (Task 3, Task 5).
- A request body without the expected keys (e.g. `POST /books/123456/borrowing` with `{}`): 400 JSON error, not an HTML error page (Task 2, Task 5).

---

### Task 1: Scaffold the Rails API app on PostgreSQL

**Files:**
- Create: the Rails app via generator, `compose.yaml` (db service only for now), `.ruby-version`
- Modify: `config/database.yml`, `config/application.rb`, `config/environments/development.rb`, `Gemfile`, `AGENTS.md`, `.gitignore`
- Create: `config/initializers/sidekiq.rb`

**Interfaces:**
- Produces: a booting app; `bin/ci` green; PostgreSQL at `localhost:5432` and Redis at `localhost:6379` via `docker compose up -d db redis`; Active Job on Sidekiq outside tests.

- [ ] **Step 1: Commit the existing docs** on `trunk` (`AGENTS.md`, `CLAUDE.md`, `docs/`) as the initial commit: `docs: add agent rules, principles, design and plan`.
- [ ] **Step 2: Install Rails and generate the app**

```bash
mise exec -- gem install rails -v '~> 8.1.4'
mise exec -- rails new . --api --database=postgresql --skip-kamal --skip-thruster --skip-solid --skip-action-cable --skip-active-storage --skip-action-text --skip-action-mailbox
```

Keep `AGENTS.md`, `CLAUDE.md` and `docs/` when asked about conflicts. Confirm `.ruby-version` says `4.0.10`.

- [ ] **Step 3: Add `compose.yaml` with `db` and `redis`**: `redis:8-alpine` with a `redis-cli ping` healthcheck and port `6379:6379`; `postgres:19-alpine`, `POSTGRES_USER`/`POSTGRES_PASSWORD` = `postgres`, port `5432:5432`, named volume (Postgres 18+ mounts at `/var/lib/postgresql`, not `.../data`), `pg_isready` healthcheck.
- [ ] **Step 4: Point `config/database.yml` default at env vars**: `host: <%= ENV.fetch("DB_HOST", "localhost") %>`, `username`/`password` from `DB_USERNAME`/`DB_PASSWORD` defaulting to `postgres`. Add `.env.example` naming these variables and `REDIS_URL` (default `redis://localhost:6379/0`).
- [ ] **Step 5: Sidekiq.** Add `gem "sidekiq", "~> 8.1"` and `gem "sidekiq-cron", "~> 2.4"`; set `config.active_job.queue_adapter = :sidekiq` in `development.rb` and `production.rb`; `config/initializers/sidekiq.rb` reads `REDIS_URL` for client and server (sidekiq-cron loading comes in Task 7).
- [ ] **Step 6: Add `gem "jbuilder"`**, `bundle install`.
- [ ] **Step 7: Update `AGENTS.md`**: stack (PostgreSQL, API mode, Jbuilder, no Hotwire/Tailwind/Capybara), commands (`docker compose up`, `docker compose up -d db redis` for local dev, `bundle exec sidekiq` for a local worker), testing line ("request tests" instead of system tests), strategy step 3 ("exercise the API with curl against `docker compose up`").
- [ ] **Step 8: Verify**

Run: `docker compose up -d db redis && mise exec -- bin/rails db:prepare && mise exec -- bin/ci`
Expected: no `solid_*` gems or `config/queue.yml` left, RuboCop/Brakeman/bundler-audit clean, `0 runs, 0 failures`.

- [ ] **Step 9: Commit** `chore: scaffold Rails API app on PostgreSQL`.

### Task 2: Readers

**Files:**
- Create: `db/migrate/<ts>_create_readers.rb`, `app/models/reader.rb`, `app/controllers/readers_controller.rb`, `app/views/readers/{index,_reader,create}.json.jbuilder`, `test/fixtures/readers.yml`, `test/models/reader_test.rb`, `test/controllers/readers_controller_test.rb`
- Modify: `app/controllers/application_controller.rb`, `config/routes.rb`, `config/application.rb`

**Interfaces:**
- Produces: `Reader(card_number:string, name:string, email:string)`, `Reader.find_by!(card_number:)`; `ApplicationController` rescues `ActiveRecord::RecordNotFound` → 404, `ActionController::ParameterMissing` → 400, `ConflictError` → 409, and `#render_invalid(record)` → 422 `{ errors: record.errors.to_hash }`; `ConflictError < StandardError` in `app/models/conflict_error.rb`; partial `readers/_reader` renders `card_number, name, email`; fixtures `readers(:ann)` card `100001`, `readers(:bob)` card `100002`.

- [ ] **Step 1: Write failing model tests**: valid fixture; `card_number` `"12345"`, `"1234567"`, `"12a456"` invalid; duplicate card invalid; `email` normalized (`" Ann@Example.COM "` → `"ann@example.com"`); duplicate email in other case invalid; blank name/email invalid; malformed email (`"ann"`) invalid; DB check constraint rejects `Reader.new(...).save(validate: false)` with card `"12345"` (`assert_raises ActiveRecord::StatementInvalid`).
- [ ] **Step 2: Run** `mise exec -- bin/rails test test/models/reader_test.rb` — expect failures (no table).
- [ ] **Step 3: Migration**: all columns `null: false`; unique index on `card_number`; unique index on `lower(email)`; `add_check_constraint :readers, "card_number ~ '^[0-9]{6}$'"`.
- [ ] **Step 4: Model**: `normalizes :email, with: ->(e) { e.strip.downcase }`; validations mirroring the schema; email format with `URI::MailTo::EMAIL_REGEXP`.
- [ ] **Step 5: Run model tests** — expect PASS.
- [ ] **Step 6: Write failing request tests**: `GET /readers` returns both fixtures ordered by `card_number`; `POST /readers` with flat JSON `{card_number, name, email}` → 201 and body; invalid → 422 with `errors.card_number`; duplicate email in other case → 422; `POST /readers` with `{}` → 400 JSON `error`.
- [ ] **Step 7: Implement** routes `resources :readers, only: %i[index create]`, controller with `params.expect(reader: %i[card_number name email])` (relies on JSON param wrapping), the `ApplicationController` rescues and `ConflictError` listed above, Jbuilder views.
- [ ] **Step 8: Run** `mise exec -- bin/rails test` — expect PASS.
- [ ] **Step 9: Commit** `feat: add readers endpoints`.

### Task 3: Books with soft delete

**Files:**
- Create: `db/migrate/<ts>_create_books.rb`, `app/models/book.rb`, `app/controllers/books_controller.rb`, `app/views/books/{index,show,create,_book}.json.jbuilder`, `test/fixtures/books.yml`, `test/models/book_test.rb`, `test/controllers/books_controller_test.rb`
- Modify: `config/routes.rb`

**Interfaces:**
- Consumes: `ApplicationController` rescues, `ConflictError` (Task 2).
- Produces: `Book(serial_number, title, author, deleted_at)`; `Book.kept`; `Book#soft_delete!` (sets `deleted_at = Time.current`; Task 4 adds the borrowed check); `Book#to_param` returns `serial_number`; routes `resources :books, only: %i[index show create destroy], param: :serial_number`; controller finds with `Book.kept.find_by!(serial_number: params[:serial_number])`; partial `books/_book` renders `serial_number, title, author`; fixtures `books(:dune)` `000001`, `books(:emma)` `000002`, `books(:gone)` `000003` with `deleted_at` set.

- [ ] **Step 1: Write failing model tests**: serial `"000001"` keeps leading zeros; five/seven digits and letters invalid; blank title/author invalid; duplicate serial invalid, including the serial of a deleted book (`000003`); `Book.kept` excludes `gone`; `soft_delete!` sets `deleted_at` and keeps the row; check constraint rejects a bad serial with `save(validate: false)`.
- [ ] **Step 2: Run** — expect failures.
- [ ] **Step 3: Migration**: `serial_number`, `title`, `author` `null: false`; `deleted_at` datetime; unique index on `serial_number`; check constraint `serial_number ~ '^[0-9]{6}$'`.
- [ ] **Step 4: Model**: validations (plain `uniqueness`), `scope :kept`, `soft_delete!`, `to_param`.
- [ ] **Step 5: Run model tests** — expect PASS.
- [ ] **Step 6: Write failing request tests**: `GET /books` lists kept books ordered by `serial_number` and omits `gone`; `POST /books` → 201; serial sent as JSON number `123456` → 201 with `"123456"`; `12345` → 422; `POST /books` with deleted serial `000003` → 422 `errors.serial_number`; `GET /books/000001` → 200; `GET /books/000003` (deleted) → 404; `GET /books/999999` → 404; `DELETE /books/000001` → 204, then `GET` → 404, row still in the database.
- [ ] **Step 7: Implement** routes, controller, views. Status and borrowings fields come in Task 5.
- [ ] **Step 8: Run** `mise exec -- bin/rails test` — expect PASS.
- [ ] **Step 9: Commit** `feat: add books endpoints with soft delete`.

### Task 4: Borrowing model and domain rules

**Files:**
- Create: `db/migrate/<ts>_create_borrowings.rb`, `app/models/borrowing.rb`, `test/fixtures/borrowings.yml`, `test/models/borrowing_test.rb`
- Modify: `app/models/book.rb`, `app/models/reader.rb`, `test/models/book_test.rb`

**Interfaces:**
- Consumes: `Book`, `Reader`, `ConflictError`.
- Produces:
  - `Borrowing::LOAN_PERIOD = 30.days`; columns `book_id, reader_id, borrowed_at, due_on, returned_at, due_soon_reminder_sent_at, due_today_reminder_sent_at`.
  - `Borrowing.active`, `Borrowing.due_soon(today)` (active, `due_on > today AND due_on <= today + 3`, `due_soon_reminder_sent_at IS NULL`), `Borrowing.due_today(today)` (active, `due_on = today`, `due_today_reminder_sent_at IS NULL`).
  - `Borrowing#overdue?(today = Date.current) -> Boolean`, `#returned? -> Boolean`.
  - `Book#borrow!(reader) -> Borrowing`, raises `ConflictError, "Book is already borrowed"`; `Book#return! -> Borrowing`, raises `ConflictError, "Book is not borrowed"`; `Book#soft_delete!` raises `ConflictError, "Book is borrowed"`; `Book#current_borrowing` (`has_one ... -> { active }`); `Book#status -> "available" | "borrowed"`; `Book has_many :borrowings`; `Reader has_many :borrowings`.
  - Fixtures: `borrowings(:emma_by_bob)` active; `borrowings(:dune_returned)` returned.

- [ ] **Step 1: Write failing tests**: `borrow!` creates a borrowing with `borrowed_at` now and `due_on` 30 days later (under `travel_to Time.utc(2027, 1, 1, 10)` → `due_on == Date.new(2027, 1, 31)`); borrowing a borrowed book raises `ConflictError`; `test_borrow_translates_unique_violation_to_conflict` (load `book.current_borrowing` while it is nil, then `Borrowing.create!` an active borrowing for that book from another instance, then `book.borrow!(reader)` on the stale instance; expect `ConflictError`); `return!` sets `returned_at` and makes status `available`; `return!` on an available book raises; `soft_delete!` on a borrowed book raises and leaves `deleted_at` nil; `overdue?` false on `due_on`, true the day after, false once returned; `due_soon`/`due_today` boundaries at today+4 (no), +3 (yes), +1 (yes), 0 (only due_today), and exclusion of returned or already-reminded borrowings; partial unique index rejects two active borrowings for one book.
- [ ] **Step 2: Run** — expect failures.
- [ ] **Step 3: Migration**: foreign keys, `null: false` on `book_id, reader_id, borrowed_at, due_on`; unique index on `book_id` `where: "returned_at IS NULL"`; index on `due_on`.
- [ ] **Step 4: Implement** model, scopes, `Book`/`Reader` associations and methods. `borrow!` checks `current_borrowing` first and rescues `ActiveRecord::RecordNotUnique` into `ConflictError`.
- [ ] **Step 5: Run** `mise exec -- bin/rails test` — expect PASS.
- [ ] **Step 6: Commit** `feat: add borrowings with loan rules`.

### Task 5: Borrow and return endpoints, status and history in book JSON

**Files:**
- Create: `app/controllers/borrowings_controller.rb`, `app/views/borrowings/{_borrowing,show}.json.jbuilder`, `test/controllers/borrowings_controller_test.rb`
- Modify: `config/routes.rb`, `app/controllers/books_controller.rb`, `app/views/books/*`, `test/controllers/books_controller_test.rb`

**Interfaces:**
- Consumes: Task 4 methods.
- Produces: `resource :borrowing, only: %i[create destroy]` nested in books (param `:book_serial_number`); JSON shapes:
  - `_borrowing`: `borrowed_at, due_on, returned_at, overdue, reader { card_number, name, email }`
  - books index item: `_book` + `status` + `current_borrowing` (`_borrowing` or `null`)
  - books show: index item + `borrowings` (all, newest `borrowed_at` first)
  - borrow/return response: `_borrowing` + `book { serial_number, title, author }`

- [ ] **Step 1: Write failing request tests**: `POST /books/000001/borrowing` `{ "card_number": "100001" }` → 201, `due_on` 30 days ahead; again → 409 `error`; unknown card → 404; deleted book → 404; body `{}` → 400; `DELETE /books/000002/borrowing` → 200 with `returned_at`; on available book → 409; `DELETE /books/000002` while borrowed → 409; `GET /books` shows `status` and `current_borrowing.reader.card_number` for `emma`, `null` for `dune`; `GET /books/000001` lists `dune_returned` in `borrowings` with reader data; `overdue` true after `travel` past `due_on`; index runs without N+1 (preload `current_borrowing: :reader`, `borrowings: :reader`).
- [ ] **Step 2: Run** — expect failures.
- [ ] **Step 3: Implement** routes, controller (`params.expect(:card_number)`, `Reader.find_by!`), views, preloading in `BooksController`.
- [ ] **Step 4: Run** `mise exec -- bin/rails test` — expect PASS.
- [ ] **Step 5: Commit** `feat: borrow and return books, show status and history`.

### Task 6: Reminder mailer

**Files:**
- Create: `app/mailers/borrowing_mailer.rb`, `app/views/borrowing_mailer/{due_soon,due_today}.{text,html}.erb`, `test/mailers/borrowing_mailer_test.rb`, `test/mailers/previews/borrowing_mailer_preview.rb`
- Modify: `app/mailers/application_mailer.rb`, `config/environments/development.rb`

**Interfaces:**
- Produces: `BorrowingMailer.with(borrowing:).due_soon` and `.due_today`; from `library@example.com`; subjects `Reminder: "<title>" is due on <due_on>` and `"<title>" is due today`; bodies name the reader, title, author, due date.

- [ ] **Step 1: Write failing mailer tests**: recipient is the reader's email, exact subjects above, body includes title and due date, both parts present.
- [ ] **Step 2: Run** — expect failures.
- [ ] **Step 3: Implement** mailer and templates. In `development.rb`: `delivery_method = :test`, `perform_deliveries = true`, `default_url_options = { host: "localhost", port: 3000 }`. Previews use `Borrowing.active.first` or build one in memory.
- [ ] **Step 4: Run tests** — expect PASS. Start `mise exec -- bin/rails server`, open `http://localhost:3000/rails/mailers/borrowing_mailer/due_soon`; confirm it renders in API mode (if not, include the needed middleware or controller config and note it in the README).
- [ ] **Step 5: Commit** `feat: add return reminder emails`.

### Task 7: Daily reminder job

**Files:**
- Create: `app/jobs/return_reminder_job.rb`, `test/jobs/return_reminder_job_test.rb`
- Create: `config/schedule.yml`
- Modify: `config/initializers/sidekiq.rb`

**Interfaces:**
- Consumes: `Borrowing.due_soon(today)`, `Borrowing.due_today(today)`, `BorrowingMailer`.
- Produces: `ReturnReminderJob#perform(today = Date.current)`; sidekiq-cron entry `return_reminders` in `config/schedule.yml`: `cron: "0 8 * * * UTC"`, `class: "ReturnReminderJob"`, loaded in `Sidekiq.configure_server` via `Sidekiq::Cron::Job.load_from_hash!` from the YAML (sidekiq-cron 2.x also auto-loads `config/schedule.yml`; use whichever its README documents for 2.4 and do not load twice).

- [ ] **Step 1: Write failing job tests** (borrowed 2027-01-01, due 2027-01-31): on 2027-01-27 nothing enqueued; on 2027-01-28 one `due_soon` enqueued and `due_soon_reminder_sent_at` set; rerun same day enqueues nothing; first run on 2027-01-30 still sends `due_soon` (catch-up); on 2027-01-31 one `due_today`; a borrowing returned on 2027-01-20 gets nothing. Use `assert_enqueued_email_with`.
- [ ] **Step 2: Run** — expect failures.
- [ ] **Step 3: Implement** the job: for each scope, preload `:book, :reader`, `deliver_later`, then `update!` the matching `*_reminder_sent_at`. Add the schedule entry; add a test that `config/schedule.yml` parses and names `ReturnReminderJob` with `0 8 * * * UTC`.
- [ ] **Step 4: Run** `mise exec -- bin/rails test` — expect PASS.
- [ ] **Step 5: Commit** `feat: send daily return reminders`.

### Task 8: Docker Compose and seeds

**Files:**
- Modify/replace: `Dockerfile` (development image), `bin/docker-entrypoint`, `compose.yaml`, `.dockerignore`
- Create: `db/seeds.rb`

**Interfaces:**
- Produces: `docker compose up` serves the API on `http://localhost:3000` with seeded data and a Sidekiq worker with the cron job registered.

- [ ] **Step 1: Seeds**: idempotent (`find_or_create_by!`): 5 books, 3 readers, one active borrowing, one returned, one deleted book; set `borrowed_at` 28 days ago on one active borrowing so it is due within 3 days and the reminder job has something to send.
- [ ] **Step 2: Dockerfile**: `ruby:4.0.10-slim`, install `build-essential libpq-dev libyaml-dev curl` (curl for the `/up` healthcheck), `bundle install` (all groups), copy app, `ENV RAILS_ENV=development`, entrypoint runs `bin/rails db:prepare` (creates, migrates, seeds on first run), `CMD ["bin/rails", "server", "-b", "0.0.0.0"]`.
- [ ] **Step 3: compose.yaml**: add `web` (build `.`, `DB_HOST=db`, `REDIS_URL=redis://redis:6379/0`, port `3000:3000`) and `worker` (same image and env, `command: bundle exec sidekiq`, no entrypoint migration race: `depends_on` `web: condition: service_healthy` with a `web` healthcheck on `GET /up`); both depend on healthy `db` and `redis`.
- [ ] **Step 4: Verify on a clean state**

Run: `docker compose down -v && docker compose up --build`
Expected: app boots without manual steps; `curl localhost:3000/books` returns seeded books; worker logs show Sidekiq started and the `return_reminders` cron job loaded.

- [ ] **Step 5: Exercise every endpoint with curl** (create reader and book, borrow, list, show, return, delete, error cases) and open both mailer previews; trigger `ReturnReminderJob.perform_later` via `docker compose exec web bin/rails runner` and confirm the worker log shows the full email.
- [ ] **Step 6: Commit** `feat: run with docker compose up`.

### Task 9: README and final verification

**Files:**
- Create/replace: `README.md`

- [ ] **Step 1: Write README**: what it is; run (`docker compose up`); endpoint table with one curl example each; reminders (schedule, how to trigger manually, where to see mail: worker log and `/rails/mailers`); key decisions (serial as string and unique forever, soft delete, daily sweep, Sidekiq with sidekiq-cron, development env in Docker); additions and why (reader endpoints, overdue flag, refusing delete of borrowed books, soft delete for statistics); limitations and ideas (auth, pagination, real mail delivery, production config, statistics endpoints, Sidekiq Web UI). No emojis.
- [ ] **Step 2: Final check**: `mise exec -- bin/ci` green; `docker compose down -v && docker compose up --build` then repeat the Task 8 curl run.
- [ ] **Step 3: Commit** `docs: add README for reviewers`.
