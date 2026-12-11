# Status — `libs/go/emtpgx`

Last run 2026-12-11 (also 2026-12-10) on Linux x86-64 with Go 1.25.14 (official `golang:1.25` image), pgx v5.13.0,
against **PostgreSQL 17** in a throwaway container (official `postgres:17` image, private Docker
network, no published port, removed afterwards). The core is resolved through the committed
`go.work` (development workspace); `go.mod` requires the not-yet-tagged core `v0.1.0` and has no
`replace` (see `../RELEASING.md`). Earlier runs used Go 1.23.12 and pgx v5.7.2.

## Verified

| What | How | Result |
|---|---|---|
| Formatting, vet | `gofmt -l .`, `go vet ./...` | clean |
| Vectors through a real database | `EMT_TEST_DATABASE_URL=postgres://… go test -v ./...` | **6572 of the 6576 vector instants** are written to `timestamptz`, `timestamp` and text columns and read back (timestamps to the microsecond, floored; text exactly). The other **4 are before 4713 BC, outside PostgreSQL's range**, and are checked to be rejected by the server. |
| Exact path | same run | the 5297 instants that fit int64 round-trip exactly through `bigint`; the rest are checked to be refused. |
| Independent calendar check | same run | PostgreSQL's own `to_char(…, 'IYYY IW ID')` agrees with week-year, week and weekday for the 6401 rows with week-year ≥ 1 (PostgreSQL prints earlier years in BC form, which is not compared). `ORDER BY` on the column agrees with `Instant` ordering. |
| NULL, `infinity`, session time zones, `database/sql` | same run | NULL both ways; `infinity` is an error; the instant is unchanged under UTC, Asia/Tokyo and America/Chicago sessions; plain `emt.Instant` works through `database/sql` with the pgx driver. |

## Not verified

- Without `EMT_TEST_DATABASE_URL` the tests are **skipped** (they say so); nothing here runs offline.
- Other PostgreSQL versions, pgx versions other than 5.13.0 (and 5.7.2 earlier), `pgxpool`, COPY,
  arrays of these types.
- Building against the tagged core from the module proxy: the tag does not exist yet. The same layout
  was resolved end to end from a local copy (see `../RELEASING.md`).
- `govulncheck ./...` (v1.1.4): no vulnerabilities. Re-run before each release.

## Licence

MIT OR Apache-2.0, at your option. `LICENSE-MIT` and `LICENSE-APACHE` are in this directory, so they
ship inside this module's zip (checked with `golang.org/x/mod/zip`).
