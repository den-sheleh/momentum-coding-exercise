# Library API

A JSON API for library staff. It tracks books and readers, records who borrowed which book, and emails readers a reminder 3 days before and on the due date. Built as a recruitment task for a Ruby on Rails developer role.

Ruby 4.0, Rails 8.1 (API mode), PostgreSQL, Jbuilder, Sidekiq with sidekiq-cron on Redis, Minitest.

## Run

```
docker compose up
```

The API is at `http://localhost:3000`, seeded with books, readers, one active and one returned borrowing. Nothing else to do: the `web` container creates, migrates and seeds the database; the `worker` container runs Sidekiq with the daily reminder job.

Tests run locally against the Compose database; Redis is not needed:

```
docker compose up -d db
bin/rails db:test:prepare test
bin/ci
```

- `docker compose up -d db` starts only Postgres, in the background.
- `bin/rails db:test:prepare test` creates or updates the test database, then runs the tests.
- `bin/ci` runs every check: gems, database, RuboCop, bundler-audit, Brakeman, the tests and a seeds check.

## Endpoints

Books are addressed by their six-digit serial number, readers by their six-digit card number. Lists come 50 at a time; `?page=2` gives the next 50.

| Method and path | Purpose | Success |
|---|---|---|
| `GET /books` | Books with `status` (`available`/`borrowed`) and `current_borrowing` | 200 |
| `POST /books` | Add a book | 201 |
| `GET /books/:serial_number` | A book with its borrowing history, newest first, paged | 200 |
| `DELETE /books/:serial_number` | Delete a book (soft) | 204 |
| `POST /books/:serial_number/borrowing` | Borrow a book for 30 days | 201 |
| `DELETE /books/:serial_number/borrowing` | Return a book | 200 |
| `GET /readers` | Readers | 200 |
| `GET /readers/:card_number` | A reader with the books they hold, soonest due first | 200 |
| `POST /readers` | Add a reader | 201 |

Try it, in order: list books, add a book, show it, add a reader, list readers, show the reader, borrow the book, return it, delete it.

```
curl localhost:3000/books
curl -X POST localhost:3000/books -H "Content-Type: application/json" -d '{"serial_number":"000007","title":"Beloved","author":"Toni Morrison"}'
curl localhost:3000/books/000007
curl -X POST localhost:3000/readers -H "Content-Type: application/json" -d '{"card_number":"100004","name":"Dee","email":"dee@example.com"}'
curl localhost:3000/readers
curl localhost:3000/readers/100004
curl -X POST localhost:3000/books/000007/borrowing -H "Content-Type: application/json" -d '{"card_number":"100004"}'
curl -X DELETE localhost:3000/books/000007/borrowing
curl -X DELETE localhost:3000/books/000007
```

Errors: 404 `{"error": "..."}` for an unknown book or reader; 422 `{"errors": {"field": ["..."]}}` for invalid input; 409 `{"error": "..."}` for borrowing a borrowed book, a sixth book for one reader or any book for a reader with an overdue one, returning an available book or deleting a borrowed one; 400 `{"error": "..."}` for a request body without the expected fields.

## Reminders

`ReturnReminderJob` runs daily at 08:00 UTC (`config/schedule.yml`). It emails readers whose book is due within the next 3 days, and readers whose book is due today. A missed due-today reminder goes out on the next run, worded as "was due on". Each reminder is sent once per borrowing; a returned book gets none.

Mail is never sent. To see it:

- Previews: `http://localhost:3000/rails/mailers`
- Worker log, after triggering the job by hand:

```
docker compose exec web bin/rails runner ReturnReminderJob.perform_later
docker compose logs worker
```

The seeds include a borrowing due in 2 days, so the job has something to send.

## Key decisions

- **Serial and card numbers are strings** with a six-digit check in the model and the database, so leading zeros survive. A serial number stays unique forever, deleted books included, so it always names one physical book in the history.
- **Soft delete** (`deleted_at` and a `Book.kept` scope, no gem, no `default_scope`). Deleted books disappear from the API but their borrowing history stays.
- **The database guards the rules.** A partial unique index allows one active borrowing per book; two simultaneous borrow requests get a 409, not a double loan. Validations mirror every constraint so clients get 422 messages.
- **A daily sweep instead of per-borrowing scheduled jobs.** One idempotent job: returned books drop out on their own, reruns send nothing twice (`*_reminder_sent_at`), and a missed day catches up within the 3-day window.
- **Sidekiq with sidekiq-cron**, as the brief suggested. Tests use the Active Job test adapter and need no Redis.
- **Docker runs the development environment**, so mailer previews work and no secrets are needed.

## Additions

- **Reader endpoints** (`GET`/`POST /readers`): without them staff cannot register a reader, so the API would not be usable on its own.
- **`overdue` flag** on each borrowing: the first question staff ask about a borrowed book.
- **Refusing to delete a borrowed book** (409): otherwise a book on loan would vanish from the API while a reader still holds it. Borrowing and deleting lock the book row, so the two cannot race.
- **At most 5 books per reader** (409 on the sixth).
- **No new loans while a book is overdue** (409): a library's usual rule, and the step after the reminders.
- **`GET /readers/:card_number`** with the books the reader holds and which are overdue: the first question at the desk.
- **Return locks the book row**, like borrow and delete: two simultaneous returns give one 200 and one 409.
- **Surrounding spaces are stripped** from book titles and authors.
- **Soft delete**: keeps history for future statistics.
- **Pagination** (`?page=`, 50 per page): lists and book history grow with every year of use.

## Limitations and ideas

- No authentication or authorization; anyone who reaches the API can change data.
- No search or editing of books and readers.
- No production configuration: real mail delivery, secrets, a production Docker image.
- Statistics endpoints (most borrowed books, overdue readers) on top of the kept history.
- The Sidekiq Web UI to watch jobs.

## Repository map

- `app/models`: `Book`, `Reader`, `Borrowing` and the domain rules
- `app/controllers`, `app/views`: thin controllers and Jbuilder views
- `app/mailers`, `app/jobs`: reminder mail and the daily job
- `config/schedule.yml`: recurring jobs
- `test/`: model, request, mailer and job tests
- `docs/`: principles, design and plan
- `docs/library-api.postman_collection.json`: Postman collection that walks the API, with tests
