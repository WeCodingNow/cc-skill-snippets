#!/usr/bin/env bash
# Browse the project's `.snippets` library without opening the snippets
# themselves: `--tags` summarises which categories exist, the default mode
# prints every snippet's frontmatter so a caller can pick one to read in full.
#
# Usage:
#   list-snippets.sh --tags               every tag in the library, with counts
#   list-snippets.sh                      name + tags + description of each snippet
#   list-snippets.sh --tag config         only snippets carrying that tag (repeatable, AND)
#   list-snippets.sh config set           only snippets whose name/description/tags
#                                         contain every term (case-insensitive)
#   list-snippets.sh --tag config set     both filters combined
#   list-snippets.sh --path               absolute path of the library — where it is,
#                                         or where it belongs if not created yet
#
# `--tags` is what SKILL.md injects at load time: it stays small as the library
# grows, where the full index would not.
#
# The library is located by walking up from CWD for a `.snippets` directory, so
# this works from a subdirectory or from a worktree nested under the main
# checkout. $SNIPPETS_DIR overrides the search.
#
# Contract: ALWAYS exit 0 and print exactly one useful block. This runs at
# skill-load time via context injection, so a non-zero exit or stray stderr
# would corrupt the injected prose. Every failure mode degrades to a single
# explanatory line instead.
#
# Read-only: it opens files under `.snippets` and prints their frontmatter.
set -uo pipefail

note() { printf '%s\n' "$*"; exit 0; }

find_snippets_dir() {
  if [ -n "${SNIPPETS_DIR:-}" ]; then
    [ -d "$SNIPPETS_DIR" ] && printf '%s' "$SNIPPETS_DIR"
    return
  fi
  local d
  d="$(pwd -P 2>/dev/null || pwd)"
  while [ -n "$d" ] && [ "$d" != "/" ]; do
    if [ -d "$d/.snippets" ]; then
      printf '%s' "$d/.snippets"
      return
    fi
    d="$(dirname "$d")"
  done
}

dir="$(find_snippets_dir)"

# The library belongs in the main checkout. Worktrees are throwaway and
# `.snippets` is untracked, so one created inside a worktree is lost with it.
# `--git-common-dir` points at the shared .git even from a worktree; its parent
# is the main checkout.
main_checkout() {
  local common
  common="$(git rev-parse --git-common-dir 2>/dev/null)" || return 1
  [ -n "$common" ] || return 1
  case "$common" in
    /*) ;;
    *) common="$(pwd -P)/$common" ;;
  esac
  (cd "$common/.." 2>/dev/null && pwd -P)
}

# --path: the library's absolute location — where it is, or where it belongs if
# it doesn't exist yet. Callers use this so writes never land in a worktree.
for _arg in "$@"; do
  if [ "$_arg" = "--path" ]; then
    if [ -n "$dir" ]; then
      printf '%s\n' "$dir"
    else
      root="$(main_checkout)" || root=""
      printf '%s/.snippets\n' "${root:-$(pwd -P)}"
    fi
    exit 0
  fi
done

if [ -z "$dir" ]; then
  root="$(main_checkout)" || root=""
  root="${root:-$(pwd -P)}"
  note "_No snippet library exists yet. To start one: \`mkdir $root/.snippets && git -C $root/.snippets init\`. It belongs in the main checkout (that path), never in a worktree — it is globally gitignored and untracked, so a copy inside a worktree is lost when the worktree is removed._"
fi

# `find` rather than a glob so a library with no .md files is detected cleanly.
if ! find "$dir" -maxdepth 1 -name '*.md' -type f -print -quit 2>/dev/null | grep -q .; then
  note "_The snippet library at \`$dir\` is empty. Nothing to consult yet — capture snippets as described below._"
fi

if ! command -v python3 >/dev/null 2>&1; then
  # Degraded path: dump raw frontmatter blocks, which is still browsable.
  printf 'Snippets in %s (raw frontmatter; python3 unavailable for formatting):\n\n' "$dir"
  for f in "$dir"/*.md; do
    printf '%s\n' "${f##*/}"
    awk 'NR==1 && $0!="---" {exit} NR==1 {next} /^(---|\.\.\.)$/ {exit} {print "  " $0}' "$f"
    printf '\n'
  done
  exit 0
fi

SNIPPETS_LIST_DIR="$dir" python3 - "$@" <<'PY'
import os, re, sys, textwrap

d = os.environ["SNIPPETS_LIST_DIR"]

tags_filter, terms = [], []
tags_only = False
args = sys.argv[1:]
i = 0
while i < len(args):
    a = args[i]
    if a == "--tags":
        tags_only = True; i += 1
    elif a in ("--tag", "-t") and i + 1 < len(args):
        tags_filter.append(args[i + 1].lower()); i += 2
    elif a.startswith("--tag="):
        tags_filter.append(a.split("=", 1)[1].lower()); i += 1
    else:
        terms.append(a.lower()); i += 1


def frontmatter_lines(text):
    """Lines between the leading `---` and its closing delimiter, or None."""
    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        return None
    for i in range(1, len(lines)):
        if lines[i].strip() in ("---", "..."):
            return lines[1:i]
    return None


def parse(fm):
    """Minimal YAML: scalars, [flow, lists], `- block` lists, `>`/`|` scalars."""
    data, i, n = {}, 0, len(fm)
    while i < n:
        line = fm[i]
        m = re.match(r"^([A-Za-z_][\w-]*)\s*:\s*(.*)$", line)
        if not m:
            i += 1
            continue
        key, rest = m.group(1), m.group(2).strip()
        i += 1
        if rest[:1] in (">", "|") and rest.rstrip("+-") in (">", "|"):
            fold, buf = rest.startswith(">"), []
            while i < n and (not fm[i].strip() or fm[i][:1] in (" ", "\t")):
                buf.append(fm[i].strip())
                i += 1
            data[key] = (" " if fold else "\n").join(x for x in buf if x)
        elif rest == "":
            items = []
            while i < n and re.match(r"^\s*-\s+", fm[i]):
                items.append(re.sub(r"^\s*-\s+", "", fm[i]).strip().strip("'\""))
                i += 1
            data[key] = items
        elif rest.startswith("[") and rest.endswith("]"):
            data[key] = [x.strip().strip("'\"") for x in rest[1:-1].split(",") if x.strip()]
        else:
            data[key] = rest.strip().strip("'\"")
    return data


entries, malformed = [], []
for name in sorted(os.listdir(d)):
    if not name.endswith(".md") or name.upper().startswith("README"):
        continue
    path = os.path.join(d, name)
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError:
        malformed.append((name, "unreadable"))
        continue
    fm = frontmatter_lines(text)
    if fm is None:
        malformed.append((name, "no frontmatter"))
        continue
    meta = parse(fm)
    desc = meta.get("description") or ""
    if isinstance(desc, list):
        desc = " ".join(desc)
    if not desc.strip():
        malformed.append((name, "no description"))
        continue
    tags = meta.get("tags") or []
    if isinstance(tags, str):
        tags = [t.strip() for t in re.split(r"[,\s]+", tags) if t.strip()]
    entries.append((name, desc.strip(), [str(t) for t in tags]))

if tags_only:
    counts = {}
    untagged = 0
    for _name, _desc, tags in entries:
        seen = {t.lower() for t in tags}
        if not seen:
            untagged += 1
        for t in seen:
            counts[t] = counts.get(t, 0) + 1
    n = len(entries)
    head = "%d snippet%s in `%s`" % (n, "" if n == 1 else "s", d)
    if counts:
        # Commonest tags first — those name the areas the library actually covers.
        order = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))
        body = ", ".join("%s (%d)" % (t, c) for t, c in order)
        tail = ", %d untagged" % untagged if untagged else ""
        print(head + ", tagged: " + body + tail + ".")
    else:
        print(head + ", none of them tagged.")
    sys.exit(0)

selected = []
for name, desc, tags in entries:
    hay = " ".join([name, desc, " ".join(tags)]).lower()
    lowtags = [t.lower() for t in tags]
    if any(t not in lowtags for t in tags_filter):
        continue
    if any(term not in hay for term in terms):
        continue
    selected.append((name, desc, tags))

filt = ""
if tags_filter or terms:
    bits = ["tag " + t for t in tags_filter] + ['"%s"' % t for t in terms]
    filt = " matching " + " + ".join(bits)

if not selected:
    print("No snippets%s in `%s` (%d in the library)."
          % (filt, d, len(entries)))
    if filt:
        print("Re-run without filters to see everything.")
    sys.exit(0)

print("%d snippet%s%s in `%s` — frontmatter only. Read the file in full before "
      "using one; each is a worked example to adapt, not a patch to apply."
      % (len(selected), "" if len(selected) == 1 else "s", filt, d))
print()
for name, desc, tags in selected:
    head = os.path.join(d, name)
    if tags:
        head += "  [" + ", ".join(tags) + "]"
    print(head)
    for line in textwrap.wrap(desc, width=84) or [""]:
        print("    " + line)
    print()

if malformed:
    print("Skipped (fix the frontmatter so these become findable): "
          + ", ".join("%s (%s)" % (n, why) for n, why in malformed))
PY
