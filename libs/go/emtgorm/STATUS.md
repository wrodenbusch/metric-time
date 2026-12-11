# Status — `libs/go/emtgorm`

Last run 2026-12-11 (also 2026-12-10) on Linux x86-64 with Go 1.25.14, GORM v1.31.2 and its PostgreSQL driver v1.6.3
(pgx v5.13.0), against **PostgreSQL 17** in a throwaway container (private network, no published
port, removed afterwards). The core is resolved through the committed `go.work`; `go.mod` requires
the not-yet-tagged core `v0.1.0` with no `replace` (see `../RELEASING.md`). Earlier runs used Go
1.23.12, GORM v1.25.12 and driver v1.5.11.

## Verified

| What | How | Result |
|---|---|---|
| Formatting, vet | `gofmt -l .`, `go vet ./...` | clean |
| PostgreSQL | `EMT_TEST_DATABASE_URL=postgres://… go test -v ./...` | `AutoMigrate` creates `timestamp with time zone` and `bigint` columns (read back from `information_schema`); create, `ORDER BY`, equality and range queries, a nullable pointer field; the timestamp column keeps microseconds and the `bigint` column the exact nanosecond; an instant outside int64 nanoseconds is refused for `UnixNano` and accepted for `Instant`. |

## Not verified

- **Only PostgreSQL was run.** The MySQL, SQL Server and SQLite column types returned by
  `GormDBDataType` are untested against those databases. Since 2026-12-10 the core's `Scan` also
  reads the timestamp text those drivers can return (`2026-12-10 20:41:48.123456`, RFC 3339, with
  or without an offset); that is unit-tested in the core, not through a real MySQL or SQLite.
- `govulncheck ./...` (v1.1.4): no vulnerabilities (the earlier reachable `golang.org/x/text` v0.14.0
  issue GO-2026-5970 is gone with v0.41.0). Re-run before each release.
- Without `EMT_TEST_DATABASE_URL` the test is skipped (it says so).
- This test uses a few hand-picked instants, not the shared vectors; the vectors go through the same
  database in `../emtpgx`.

## Licence

MIT OR Apache-2.0, at your option. `LICENSE-MIT` and `LICENSE-APACHE` are in this directory, so they
ship inside this module's zip (checked with `golang.org/x/mod/zip`).
