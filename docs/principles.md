# Engineering principles

These principles say **why** we work the way we do and change rarely.
`AGENTS.md` turns them into concrete rules and commands and changes often. When
the two disagree, fix `AGENTS.md`.

## A. How the system is built

1. **Rails, the Rails way.** Convention over configuration. Use what Rails 8
   ships with before reaching for a gem: Active Record, Hotwire (Turbo and
   Stimulus), Importmap, Propshaft, Solid Queue, Solid Cache, Solid Cable,
   Minitest. A departure from the default needs a written reason.
2. **Boring, popular technology.** Agents and newcomers are most reliable with
   tools that are well represented in documentation and training data. Prefer
   the mainstream option and the latest stable versions.
3. **Simple over clever.** No speculative abstractions, no service objects,
   concerns or layers until the second real use asks for them. Fat models with
   clear names and thin controllers first; extract a plain Ruby object when a
   model grows a separate responsibility.
4. **The database guards the data.** Constraints, foreign keys, `NOT NULL` and
   unique indexes live in the schema, not only in validations.
5. **Generated files are never edited by hand.** `db/schema.rb`, lockfiles and
   generated binstubs change through their source and are regenerated.

## B. How work is proven

6. **Untested is unfinished.** Model, controller/integration and system tests.
7. **Tests come first.** Write the failing test, then the code. Tests written
   after the code describe the code instead of the requirement.
8. **Tests assert behavior.** No assertion-free tests, no snapshot-only tests
   of logic. Test through public interfaces, not private methods.
9. **Tests are hermetic and deterministic.** No real network or third-party
   APIs: external services are faked at their boundary. Time and randomness
   are fixed (`travel_to`, seeded data). A flaky test is fixed immediately.
10. **The work is proven on the running system.** Green tests are not the
    finish line. Before claiming done, run the app and use the change for real:
    in a browser for anything a user sees, with real requests for APIs.

## C. How environments work

11. **One command up.** `bin/setup` brings a fresh checkout to a running,
    seeded app. No manual steps in between.
12. **No secrets in the repository.** Credentials live in Rails encrypted
    credentials or environment variables; only `.env.example`, which names the
    variables, is committed. Master keys never are.

## D. How changes are guarded

13. **Every change is reversible.** Migrations are reversible and expand
    before they contract, so the previous version of the code runs against the
    new schema.
14. **CI enforces; hooks assist.** `bin/ci` runs every check that matters:
    RuboCop, Brakeman, dependency audit, tests. Local hooks only save a round
    trip.
15. **Supply chain is guarded.** Every new gem is justified. Agents can invent
    gem names, and attackers register them.

## E. How agents stay effective

16. **Encode, don't exhort.** When the same correction is needed twice, it
    becomes a RuboCop rule, test, database constraint or CI check. A line in
    `AGENTS.md` is the fallback when nothing mechanical can enforce it.
17. **Failures point to the fix.** Error messages, check output and scripts say
    what went wrong and what to do next.
18. **Context is a budget.** Small files, focused classes, short root docs.
    The repository is the only memory: decisions live in `docs/`, not in chat
    history.
19. **A change fits one session.** If a change cannot be built and verified in
    one session, split it.
