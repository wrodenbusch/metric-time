# Status — `libs/go/emtgorm`

Run on Linux x86-64 with Go 1.23.12, GORM v1.25.12 and its PostgreSQL driver v1.5.11, against
**PostgreSQL 17** in a throwaway container (private network, no published port, removed afterwards).

## Verified

| What | How | Result |
|---|---|---|
| Formatting, vet | `gofmt -l .`, `go vet ./...` | clean |
| PostgreSQL | `EMT_TEST_DATABASE_URL=postgres://… go test -v ./...` | `AutoMigrate` creates `timestamp with time zone` and `bigint` columns (read back from `information_schema`); create, `ORDER BY`, equality and range queries, a nullable pointer field; the timestamp column keeps microseconds and the `bigint` column the exact nanosecond; an instant outside int64 nanoseconds is refused for `UnixNano` and accepted for `Instant`. |

## Not verified

- **Only PostgreSQL was run.** The MySQL, SQL Server and SQLite column types returned by
  `GormDBDataType` are untested.
- Without `EMT_TEST_DATABASE_URL` the test is skipped (it says so).
- This test uses a few hand-picked instants, not the shared vectors; the vectors go through the same
  database in `../emtpgx`.

## Licence

None chosen by the owner yet; no LICENSE file.
