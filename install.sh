#!/bin/sh
# Public one-liner entrypoint for romanlabs/dev-standard (that repo is
# private, so its own setup.sh can't be curl|sh'd directly).
#
#   curl -fsSL https://raw.githubusercontent.com/jessieroman/dev-standard-bootstrap/main/install.sh | sh -s -- /path/to/target-project
#
# Kept deliberately tiny and stable: clone/update the private repo over
# SSH, check out one exact revision, then hand off entirely to its own
# setup.sh (target project path + any flags passed after `--`). Every
# actual install decision (which use_* toggles, the TUI, copier) lives
# there and can change freely without ever touching this URL or this file.
#
# install.sh checks out the newest v* release tag, so this file never needs
# a bump when dev-standard releases. Override with DEV_STANDARDS_REF=<tag or
# commit> to install a different revision.
#
# This file is public, so it must never hold the private server's address.
# DEV_STANDARDS_REPO_URL names the repo's Git SSH URL. Without it, a rerun
# reads the URL from the cached clone, and a first run asks for it.
set -eu
# A cache dir, not ~/git/dev-standards: the checkout below detaches HEAD,
# which would hijack a developer's working clone of the same repo.
dest="${DEV_STANDARDS_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/dev-standard}"
ref="${DEV_STANDARDS_REF:-}"

log() { printf '\033[1;32m==>\033[0m %s\n' "$1"; }
die() { printf '\033[1;33m!!\033[0m %s\n' "$1" >&2; exit 1; }

command -v git >/dev/null 2>&1 || die "install.sh: git is required (clone/update the dev-standard repo)"

repo_url="${DEV_STANDARDS_REPO_URL:-}"
if [ -z "$repo_url" ] && [ -d "$dest/.git" ]; then
  repo_url=$(git -C "$dest" remote get-url origin) || repo_url=
  # GitHub no longer receives releases, so an old clone's URL is not an answer.
  case $repo_url in *github.com[:/]*) repo_url= ;; esac
fi
# stdin carries this script when piped from curl, so ask on the terminal.
if [ -z "$repo_url" ] && ( : </dev/tty ) 2>/dev/null; then
  printf 'Git SSH URL of the private dev-standard repo: ' >&2
  read -r repo_url </dev/tty || repo_url=
fi
[ -n "$repo_url" ] || die "install.sh: set DEV_STANDARDS_REPO_URL to the Git SSH URL of the private dev-standard repo, then run this again"
case $repo_url in -*) die "install.sh: not a repository URL: $repo_url" ;; esac

if [ -d "$dest/.git" ]; then
  log "updating existing clone at $dest"
  git -C "$dest" remote set-url origin "$repo_url"
  # A previous run leaves HEAD detached at the pin, where pull has no upstream.
  if git -C "$dest" symbolic-ref -q HEAD >/dev/null; then
    git -C "$dest" pull --ff-only
  fi
else
  log "cloning $repo_url to $dest"
  mkdir -p "$(dirname "$dest")"
  git clone "$repo_url" "$dest" ||
    die "install.sh: cannot clone $repo_url. Check the URL, the private network or VPN, and your SSH key on that server."
fi

# Prune tags: a cache from another source may hold v* tags that origin lacks
# or has moved, and the newest local tag is the code that runs below.
git -C "$dest" fetch --quiet --force --prune --prune-tags origin
# ponytail: trusts whoever can push a v* tag to dev-standard; sign tags and
# run git verify-tag here if anyone besides the owner gets write access.
[ -n "$ref" ] || ref=$(git -C "$dest" tag -l 'v*' --sort=-v:refname | sed -n 1p)
[ -n "$ref" ] || die "install.sh: no v* release tag found in $dest"
log "checking out $ref"
git -C "$dest" checkout --quiet --detach "$ref^{commit}" ||
  die "install.sh: cannot check out $ref"

log "handing off to $dest/setup.sh"
# No cd: setup.sh targets the caller's directory by default.
exec "$dest/setup.sh" "$@"
