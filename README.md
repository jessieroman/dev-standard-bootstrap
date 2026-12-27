# dev-standard-bootstrap

Public one-liner entrypoint for the private `romanlabs/dev-standard` repo
on a private Git server. This small public repo gives the private
repo's `setup.sh` a stable `curl | sh` URL without authentication:

```bash
curl -fsSL https://raw.githubusercontent.com/jessieroman/dev-standard-bootstrap/main/install.sh | sh
```

`main` is protected (`enforce_admins`, no force-push, no deletion,
linear history). A push to `main` is live for the one-liner at once.

The clone follows releases: `install.sh` checks out the newest `v*` tag
of `romanlabs/dev-standard`, so a `dev-standard` release needs no
change here. Override that revision with `DEV_STANDARDS_REF`.

Anything after `-s --` is forwarded to `setup.sh` unchanged — e.g. add
`--yes` to skip the checkbox TUI, or `--prefix myproj`.

`install.sh` here does exactly one thing: clone or update
`romanlabs/dev-standard` over SSH into `~/.cache/dev-standard`
(`$XDG_CACHE_HOME` respected; override with
`DEV_STANDARDS_DIR`/`DEV_STANDARDS_REPO_URL`), then exec that
repo's own `setup.sh`. Every install decision lives in the private repo.
That covers the `use_*` toggles, the Textual checkbox TUI and the copier
template. These can change freely without touching this file or its URL.

Requires access to the private network and this machine's SSH key on
that server. The first run asks for the repo's Git SSH URL, and later
runs reuse it. `DEV_STANDARDS_REPO_URL` skips the question. This repo
is public, so never write the server's address here.

Nothing sensitive lives here on purpose: no secrets, no other
machine-specific config. Just the pull-and-handoff step.
