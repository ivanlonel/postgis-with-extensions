# AGENTS.md

Guidance for coding agents working in this repository.

## Project

Builds and publishes `ivanlonel/postgis-with-extensions` (Docker Hub and GHCR): the `postgis/postgis` Debian images
plus 100+ extensions. The images follow upstream's Debian tags (amd64 only); CI builds PostGIS 3.7 for PostgreSQL
14–18, each as a regular image (`X-3.7`) and an extended one (`X-3.7-full`) that adds heavy or niche extensions,
Citus and DocumentDB among them. `X-3.6` tags got a single final release and are frozen.

## Layout

- `Dockerfile`: one stage per source build (`make install DESTDIR=/out`, copied into `final`); the `vendor` stage
  downloads third-party `.deb`s; `final` installs `build/apt-packages.txt` via `build/install-runtime.sh`, which also
  adds the PostGIS 3.7 compatibility shims (tiger geocoder on PG 14/15, `address_standardizer-3.so`, `-3` aliases).
  `final` also copies the earlier TimescaleDB, Toolkit and pgRouting releases' libraries (`timescaledb-*.so`,
  `timescaledb_toolkit-*.so`, `libpgrouting-*.so`) out of the published image of its tag (`PREVIOUS_IMAGE`): existing
  databases load them until they run `ALTER EXTENSION … UPDATE`.
  `extended` (the `-full` tags) builds on `final`: `build/apt-packages-extended.txt`, `vendor-extended`
  (`build/fetch-vendor-extended.sh`, stripping upstream's debug info), pgrx sources (`build/build-pgrx.sh` on
  `rust-base`) and its own stages; it sets `PWE_VARIANT=extended`, which the tests read.
- `docker-bake.hcl`: the build matrix (`PG_MAJORS` × regular/extended, for `POSTGIS_VERSION`), per-major TimescaleDB
  pins, tags (`EXTENDED_SUFFIX`), labels.
- `image/`: the entrypoint wrapper (applies `SHARED_PRELOAD_LIBRARIES` on every start), the preload registry
  (`preload-libraries.txt`, shared by the wrapper, the init scripts and the tests), `preload.sh` helpers, and the init
  scripts, whose file names (`z_conf.sh`, `setup_powa-archivist.sh`) must not change: users may override them.
- `extensions.toml`: the manifest behind the README tables and the catalog tests (`extended = true`: `-full` only).
- `build/github-packages.txt`: PGXS extensions built from GitHub tags (or commits, with the branch Renovate follows),
  next to `build/pgxn-packages.txt` for PGXN; the `vendor` stage (`build/fetch-vendor.sh`) takes upstream binaries.
- `justfile`: the common tasks (`just --list`): lint, static tests, README rendering, image builds and tests, CI
  dispatch and logs.
- `tests/`: pytest drives the docker CLI (`tests/_docker.py`); `tests/sql/*.sql` are per-extension pgTAP scripts with
  `-- preload:` / `-- conflicts:` / `-- pg:` / `-- database:` / `-- image: extended` directives, run on a server
  preloading just what they need and on the `all` one; `tests/sql/lib/helpers.sql` gives them `wait_until()` and
  `plan_of()`, `tests/sql/data/` is served at `http://127.0.0.1:8000/`, and on extended images
  `tests/sql/lib/embeddings.py` fakes pg_vectorize's embeddings service at `:8001`; `tests/baseline/` snapshots the extensions of the
  pre-rewrite images and must never lose a name; `tests/upgrade/` reopens clusters created by the previous image.

## Rules

- Never break existing containers: no edits to existing clusters' configuration files, the wrapper only adds
  libraries, and published tags keep their meaning. Ask before any change that alters behaviour for existing clusters.
- Pin every non-apt source (with a `# renovate:` comment); PGDG packages float and refresh weekly.
- When adding an extension, record its library's background workers in `image/preload-libraries.txt` (they size
  `max_worker_processes`), and list any logical decoding output plugin it ships in `trusted_plugins`
  (`image/initdb/z_conf.sh`): since the August 2026 minor releases, PostgreSQL refuses other plugins, even for
  superusers.
- Before pushing image changes, build and test them locally (`just build <pg>`, `just test <pg>`) on the oldest
  and newest PostgreSQL majors in `PG_MAJORS` (`docker-bake.hcl`) plus any major the change singles out, and push only once they pass; CI runs the full matrix. The
  maintainer's machine has Docker Desktop, but it may not be running: if `docker version` can't reach the server,
  ask the maintainer to start it.
- Python is 3.13+, fully typed, with Sphinx field-list docstrings (`:param:`, `:return:`, `:raise:`); prek runs ruff
  (`ALL`), ty and pydoclint. Every suppression comment carries a reason.
- Shell scripts use bash with `set -Eeuo pipefail`; shellcheck and shfmt must pass.
- Each extension's test must prove it works, not just that it loads: known-answer assertions on its main features,
  index use checked with `plan_of()`, background workers seen doing their job. Remote-database FDWs, which have no
  server in CI, must show their client library loading and trying to connect.
- Run `uv run prek run --all-files` before committing, after `git add`-ing new files (it only checks tracked ones);
  `uv run python -m scripts.render_readme` after editing `extensions.toml`.
- Commit messages follow Conventional Commits.
- Pull requests to master merge by rebase once the `CI passed` check succeeds (master's ruleset requires it), and
  master's push run then publishes the images (Renovate's wait for Monday's scheduled run). Renovate turns auto-merge
  on for its own; for the owner's, turn it on right after opening one that's ready to ship
  (`gh pr merge --auto --rebase <number>`), and open work in progress as a draft instead.
