#!/bin/bash
# Write the issue tracker out as plain text, so git carries a copy no tool owns.
#
# bd keeps issues and `bd remember` memories in an embedded Dolt database
# (.beads/embeddeddolt/, gitignored) and syncs it through the non-standard
# `refs/dolt/data` ref. Both are binary and readable only by bd + Dolt, so
# nothing in a clone survives bd going away. `bd export` is deterministic, and
# `bd import` reads the result back, which makes this file the restore path.
#
# Run by the beads-export pre-commit job; safe to run by hand.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# Fresh machines and CI have no bd and must still be able to commit.
command -v bd >/dev/null || exit 0
# A clone carries the export but no database until `bd init`.
bd where >/dev/null 2>&1 || exit 0

mkdir -p .beads
new=$(mktemp)
trap 'rm -f "$new"' EXIT
bd export --include-memories -o "$new"

# Compare keys, not line counts: a duplicate can hide a missing record.
# Independent reads can disagree during a concurrent edit. A mismatch blocks
# the commit on purpose, like a failed export or a leak, and leaves the old
# export unchanged. Rerun the commit to take a fresh snapshot.
python3 - "$new" <<'PY'
import json
import subprocess
import sys


def read_bd(*args):
    return json.loads(subprocess.check_output(["bd", "--readonly", *args, "--json"]))


def owner_config(key):
    return read_bd("config", "get", key)["value"]


def export_keys(path):
    keys = {"issue": set(), "memory": set()}
    with open(path, encoding="utf-8") as export:
        for line in export:
            record = json.loads(line)
            kind = record["_type"]
            key = record[{"issue": "id", "memory": "key"}[kind]]
            if not isinstance(key, str) or not key or key in keys[kind]:
                raise ValueError("invalid or duplicate export key")
            keys[kind].add(key)
    return keys


try:
    exported = export_keys(sys.argv[1])
    excluded = {owner.strip() for owner in owner_config("export.exclude_owners").split(",")}
    excluded.add(owner_config("export.exclude_owner").strip())
    excluded.discard("")
    issues = read_bd("list", "--all", "--include-gates", "--limit", "0", "--brief")
    memories = read_bd("memories")
    del memories["schema_version"]
    expected = {
        "issue": {issue["id"] for issue in issues if issue.get("created_by") not in excluded},
        "memory": set(memories),
    }
except (KeyError, TypeError, ValueError, OSError, subprocess.CalledProcessError):
    sys.exit("export-beads: cannot validate JSONL against the Beads database; export unchanged.")

if exported != expected:
    sys.exit("export-beads: issue IDs or memory keys differ from the database; export unchanged.")
PY

if [ ! -s "$new" ] && [ -s .beads/issues.jsonl ]; then
	echo "export-beads: the beads database is empty but .beads/issues.jsonl is not. Run 'bd import' to restore it. Export skipped." >&2
	exit 0
fi
# cat keeps the file mode.
cat "$new" >.beads/issues.jsonl

# A consumer whose .gitignore still ignores .beads wholesale must not get a
# blocked commit from a job it cannot see the cause of.
git add .beads/issues.jsonl 2>/dev/null || echo "export-beads: .beads/issues.jsonl is git-ignored, not staged"

# The standards-checks job scanned the index before this job staged the export,
# so scan again only when the export changed. A leak exits non-zero and blocks
# the commit (set -e). -v prints the rule and file.
if command -v gitleaks >/dev/null 2>&1 &&
	! git diff --cached --quiet -- .beads/issues.jsonl; then
	gitleaks git --staged --no-banner --redact -v .
fi
