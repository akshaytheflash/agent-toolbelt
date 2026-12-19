#!/usr/bin/env bash
# Install agent-toolbelt skills.
#   ./scripts/install.sh claude [skill ...]   -> ~/.claude/skills (or ./.claude/skills with --project)
#   ./scripts/install.sh cursor [skill ...]   -> ./.cursor/rules  (run inside your project)
# With no skill names, installs all of them.
set -euo pipefail

usage() {
  cat <<EOF
usage: $0 claude|cursor [skill ...] [--project]

Install agent-toolbelt skills.
  claude    ~/.claude/skills (or ./.claude/skills with --project)
  cursor    ./.cursor/rules (run inside your project)

With no skill names, installs all skills.
--project selects a local install for the claude target.
EOF
}

if [ "${1:-}" = "--help" ]; then
  usage
  exit 0
fi

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target="${1:-}"; shift || true
project=0
names=()
for a in "$@"; do
  if [ "$a" = "--project" ]; then project=1; else names+=("$a"); fi
done
if [ ${#names[@]} -eq 0 ]; then
  for d in "$here"/skills/*/; do names+=("$(basename "$d")"); done
fi

# Validate the full list before making any changes.
for n in "${names[@]}"; do
  if [[ ! "$n" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ || ! -d "$here/skills/$n" || -L "$here/skills/$n" ]]; then
    echo "unknown skill: $n" >&2
    exit 1
  fi
done

# Preflight the expected source file for every selected skill before creating
# any destination, so a checkout missing a file cannot leave a partial install.
source_rel=""
case "$target" in
  claude) source_rel="SKILL.md" ;;
  cursor) source_rel="rule.mdc" ;;
esac
if [ -n "$source_rel" ]; then
  for n in "${names[@]}"; do
    if [ ! -f "$here/skills/$n/$source_rel" ]; then
      echo "missing source file for skill $n: $here/skills/$n/$source_rel" >&2
      exit 1
    fi
  done
fi

prepare_destination() {
  local output="$1"
  if [ -L "$(dirname "$output")" ] || [ -L "$output" ]; then
    echo "refusing to install into symlink: $output" >&2
    return 1
  fi
  mkdir -p "$output"
}

copy_file() {
  local source="$1" output="$2" temp
  if [ -L "$output" ] || [ -d "$output" ]; then
    echo "refusing to replace non-regular destination: $output" >&2
    return 1
  fi
  temp="$(mktemp "$output.XXXXXX")"
  if ! cp "$source" "$temp" || ! mv -f "$temp" "$output"; then
    rm -f "$temp"
    return 1
  fi
}

case "$target" in
  claude)
    if [ "$project" -eq 1 ]; then
      dest="./.claude/skills"
    else
      if [ -z "${HOME:-}" ]; then
        echo "error: HOME is not set; set HOME or use --project for a local install" >&2
        exit 1
      fi
      dest="$HOME/.claude/skills"
    fi
    prepare_destination "$dest"
    for n in "${names[@]}"; do
      if [ -L "$dest/$n" ]; then
        echo "refusing to install into symlink: $dest/$n" >&2
        exit 1
      fi
      mkdir -p "$dest/$n"
      copy_file "$here/skills/$n/SKILL.md" "$dest/$n/SKILL.md"
      echo "installed $n -> $dest/$n"
    done ;;
  cursor)
    dest="./.cursor/rules"; prepare_destination "$dest"
    for n in "${names[@]}"; do
      copy_file "$here/skills/$n/rule.mdc" "$dest/$n.mdc"
      echo "installed $n -> $dest/$n.mdc"
    done ;;
  *) echo "usage: $0 claude|cursor [skill ...] [--project]" >&2; exit 2 ;;
esac
