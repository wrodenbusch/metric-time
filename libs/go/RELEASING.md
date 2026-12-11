# Releasing the Go modules

Three modules live in this directory of https://github.com/wrodenbusch/metric-time:

| Module path | Directory in the repository | First tag |
|---|---|---|
| `earthmetrictime.org/go/emt` (includes `cmd/emt`) | `libs/go` | `libs/go/v0.1.0` |
| `earthmetrictime.org/go/emt/emtpgx` | `libs/go/emtpgx` | `libs/go/emtpgx/v0.1.0` |
| `earthmetrictime.org/go/emt/emtgorm` | `libs/go/emtgorm` | `libs/go/emtgorm/v0.1.0` |

Nothing has been published yet. Every step below is for the owner; none of it has been done.

## 1. The vanity import pages (must exist before any tag is useful)

`go get earthmetrictime.org/go/emt` fetches `https://earthmetrictime.org/go/emt?go-get=1` and reads
a `go-import` meta tag. Because the module is not at the repository root, the tag uses the
four-field form `prefix vcs repo-root subdirectory`, which Go supports from **Go 1.25**.

Serve these four pages (on GitHub Pages: `go/emt/index.html` and so on; Pages redirects
`/go/emt` to `/go/emt/` and Go follows the redirect; the `?go-get=1` query is ignored, which is
fine):

**`https://earthmetrictime.org/go/emt/`** and **`https://earthmetrictime.org/go/emt/cmd/emt/`**
(identical content):

```html
<!doctype html>
<html><head>
<meta charset="utf-8">
<meta name="go-import" content="earthmetrictime.org/go/emt git https://github.com/wrodenbusch/metric-time libs/go">
<meta name="go-source" content="earthmetrictime.org/go/emt https://github.com/wrodenbusch/metric-time https://github.com/wrodenbusch/metric-time/tree/main/libs/go{/dir} https://github.com/wrodenbusch/metric-time/blob/main/libs/go{/dir}/{file}#L{line}">
<meta http-equiv="refresh" content="0; url=https://pkg.go.dev/earthmetrictime.org/go/emt">
<title>earthmetrictime.org/go/emt</title>
</head><body><a href="https://pkg.go.dev/earthmetrictime.org/go/emt">Documentation on pkg.go.dev</a></body></html>
```

**`https://earthmetrictime.org/go/emt/emtpgx/`**:

```html
<!doctype html>
<html><head>
<meta charset="utf-8">
<meta name="go-import" content="earthmetrictime.org/go/emt/emtpgx git https://github.com/wrodenbusch/metric-time libs/go/emtpgx">
<meta name="go-source" content="earthmetrictime.org/go/emt/emtpgx https://github.com/wrodenbusch/metric-time https://github.com/wrodenbusch/metric-time/tree/main/libs/go/emtpgx{/dir} https://github.com/wrodenbusch/metric-time/blob/main/libs/go/emtpgx{/dir}/{file}#L{line}">
<meta http-equiv="refresh" content="0; url=https://pkg.go.dev/earthmetrictime.org/go/emt/emtpgx">
<title>earthmetrictime.org/go/emt/emtpgx</title>
</head><body><a href="https://pkg.go.dev/earthmetrictime.org/go/emt/emtpgx">Documentation on pkg.go.dev</a></body></html>
```

**`https://earthmetrictime.org/go/emt/emtgorm/`**: the same as `emtpgx` with `emtpgx` replaced by
`emtgorm` everywhere.

**Why the adapters get their own tag.** With one shared tag (prefix `earthmetrictime.org/go/emt`,
subdirectory `libs/go`) Go 1.25.14 looks for `emtpgx` in `emtpgx/libs/go` and for the tag
`emtpgx/libs/go/v0.1.0`: it joins the path suffix and the subdirectory in that order
(`cmd/go/internal/modfetch/coderepo.go`, `newCodeRepo`). A tag whose prefix is the full module path
avoids the join, and works on Go 1.25 and 1.26.

**Checked end to end** on 2026-12-10, in the `golang:1.25` (go1.25.14) and `golang:1.26` images,
with exactly these pages served from a local web server (repository URL swapped for a local copy of
this directory with the three tags above): `go list -m earthmetrictime.org/go/emt@libs/go/v0.1.0`,
`go get earthmetrictime.org/go/emt@v0.1.0 …/emtpgx@v0.1.0 …/emtgorm@v0.1.0`, building a program that
imports all three with `-mod=readonly`, and `go install earthmetrictime.org/go/emt/cmd/emt@v0.1.0`
all succeeded. Not yet checked against the real site and GitHub, which do not have the pages or tags.

**Older Go.** Toolchains before 1.25 do not understand the four-field tag. They still work through
the default module proxy (proxy.golang.org runs a current Go), but fail with
`GOPROXY=direct` or when the module is listed in `GOPRIVATE`/`GONOPROXY`.

## 2. Tag the core

```sh
git tag -a libs/go/v0.1.0 -m "Go: earthmetrictime.org/go/emt v0.1.0"
git push origin libs/go/v0.1.0
GOPROXY=direct GOFLAGS=-mod=mod go list -m earthmetrictime.org/go/emt@libs/go/v0.1.0   # from a scratch module
curl https://proxy.golang.org/earthmetrictime.org/go/emt/@v/v0.1.0.info               # asks the proxy to fetch it
```

## 3. Adapters: record the core's checksum, then tag

The adapters' `go.mod` already require `earthmetrictime.org/go/emt v0.1.0` and contain no `replace`.
During development a committed `go.work` in each adapter directory points that requirement at the
parent directory (Go ignores `go.work` when the module is someone else's dependency). Once the core
tag exists:

```sh
cd libs/go/emtpgx  && GOWORK=off go mod tidy && GOWORK=off go test ./...   # go.sum gains the core's hashes
cd ../emtgorm      && GOWORK=off go mod tidy && GOWORK=off go test ./...
# remove the TODO(owner) comment on the require line in both go.mod files, then commit
git tag -a libs/go/emtpgx/v0.1.0  -m "Go: emtpgx v0.1.0"
git tag -a libs/go/emtgorm/v0.1.0 -m "Go: emtgorm v0.1.0"
git push origin libs/go/emtpgx/v0.1.0 libs/go/emtgorm/v0.1.0
curl https://proxy.golang.org/earthmetrictime.org/go/emt/emtpgx/@v/v0.1.0.info
curl https://proxy.golang.org/earthmetrictime.org/go/emt/emtgorm/@v/v0.1.0.info
```

Later releases follow the same pattern: `libs/go/vX.Y.Z` for the core, `libs/go/emtpgx/vX.Y.Z` and
`libs/go/emtgorm/vX.Y.Z` for the adapters. Tag the core first whenever an adapter needs a new core.

## What ships in each module zip

Checked with `golang.org/x/mod/zip.CreateFromDir` (the code the proxy uses): the core zip holds the
Go sources and tests, `cmd/emt`, `README.md`, `STATUS.md`, this file, `LICENSE-MIT` and
`LICENSE-APACHE`; each adapter zip holds its sources, `go.mod`, `go.sum`, `go.work`, `README.md`,
`STATUS.md` and both licence files. The shared `vectors/vectors.json` is not in any zip, so the
vector tests skip (and say so) when run from the module cache; set `EMT_REQUIRE_VECTORS=1` to make
that a failure.
