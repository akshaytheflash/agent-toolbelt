#!/usr/bin/env python3
"""Validate every skill folder. Exits non-zero with readable errors.

Checks:
  * skills/<folder>/SKILL.md exists
  * frontmatter has `name` and `description`
  * `name` is kebab-case and equals the folder name
  * description is 20-1024 characters
  * body is not empty
  * rule.mdc exists and is in sync with SKILL.md
"""
import argparse
import sys
from skilllib import skill_dirs, split_frontmatter, render_cursor_rule, NAME_RE

def validate(dirs, *, check_rules=True):
    errors = []

    def err(skill, msg):
        errors.append(f"skills/{skill}: {msg}")

    if not dirs:
        errors.append("no skills found in skills/")

    for d in dirs:
        f = d / "SKILL.md"
        if not f.exists():
            err(d.name, "missing SKILL.md")
            continue
        try:
            meta, body = split_frontmatter(f.read_text(encoding="utf-8"))
        except (OSError, ValueError) as e:
            err(d.name, f"SKILL.md: {e}")
            continue
        for key in ("name", "description"):
            if not meta.get(key):
                err(d.name, f"frontmatter is missing required key '{key}'")
        name = meta.get("name", "")
        if name and not NAME_RE.match(name):
            err(d.name, f"name '{name}' must be kebab-case (a-z, 0-9, hyphens)")
        if name and name != d.name:
            err(d.name, f"name '{name}' must match the folder name '{d.name}'")
        desc = meta.get("description", "")
        if desc and not 20 <= len(desc) <= 1024:
            err(d.name, f"description must be 20-1024 chars (got {len(desc)})")
        if not body.strip():
            err(d.name, "SKILL.md body is empty")
        if not check_rules:
            continue
        rule = d / "rule.mdc"
        if not rule.exists():
            err(d.name, "missing rule.mdc (run: python3 scripts/validate_skills.py --refresh)")
        elif meta.get("description"):
            try:
                content = rule.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                err(d.name, "rule.mdc is not valid UTF-8")
                continue
            except OSError as e:
                err(d.name, f"rule.mdc: {e}")
                continue
            if content != render_cursor_rule(meta, body):
                err(d.name, "rule.mdc is out of date (run: python3 scripts/validate_skills.py --refresh)")

    return errors


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true",
                        help="Validate sources, regenerate rules, then check them")
    args = parser.parse_args(argv)
    dirs = skill_dirs()
    errors = validate(dirs, check_rules=not args.refresh)
    if args.refresh and not errors:
        for folder in dirs:
            try:
                meta, body = split_frontmatter((folder / "SKILL.md").read_text(encoding="utf-8"))
            except (OSError, ValueError) as e:
                errors.append(f"skills/{folder.name}: SKILL.md: {e}")
                continue
            rule = folder / "rule.mdc"
            rendered = render_cursor_rule(meta, body)
            try:
                if rule.read_text(encoding="utf-8") == rendered:
                    continue
            except (FileNotFoundError, UnicodeDecodeError):
                pass
            try:
                rule.write_text(rendered, encoding="utf-8")
            except OSError as e:
                errors.append(f"skills/{folder.name}: rule.mdc: {e}")
                continue
        if not errors:
            errors = validate(dirs)
    if errors:
        print("Skill validation failed:", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1
    print(f"OK: {len(dirs)} skills validated")
    return 0


if __name__ == "__main__":
    sys.exit(main())
