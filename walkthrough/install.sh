#!/usr/bin/env bash
set -euo pipefail

revision=f6e07b4fe251587d447c08885f1334d762ffb9fd
codex_dir="${CODEX_HOME:-$HOME/.codex}"
skill_target="$codex_dir/skills/walkthrough"
mkdir -p "$codex_dir/skills"
stage="$(mktemp -d "$codex_dir/.walkthrough.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

git init --bare --quiet "$stage/source.git"
git --git-dir="$stage/source.git" fetch --quiet --depth 1 https://github.com/austeane/walkthrough.git "$revision"
mkdir "$stage/skill"
git --git-dir="$stage/source.git" archive "$revision" | tar -xf - -C "$stage/skill"
if [[ ! -f "$stage/skill/SKILL.md" || ! -f "$stage/skill/scripts/render_html.py" ]]; then
  printf 'Walkthrough source is missing required skill files.\n' >&2
  exit 1
fi

python3 - "$stage/skill" "$skill_target" "$codex_dir/skill-backups" <<'PY'
import sys
import tempfile
from pathlib import Path

source, target, backups = map(Path, sys.argv[1:])
backup = None
if target.exists() or target.is_symlink():
    backups.mkdir(exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix='walkthrough.', dir=backups)) / target.name
    target.rename(backup)
try:
    source.rename(target)
except OSError:
    if backup is not None and not target.exists() and not target.is_symlink():
        backup.rename(target)
    raise
if backup is not None:
    print(f'Previous skill backed up to: {backup}')
PY

printf 'Codex skill installed: %s\nAvailable on your next Codex turn.\n' "$skill_target"
