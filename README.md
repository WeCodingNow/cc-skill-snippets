# snippets

A Claude Code [skill](https://code.claude.com/docs/en/skills) that gives an
agent a project-local library of **worked examples** to consult before writing
non-obvious code — each one a captured git diff showing how a recurring task is
actually carried out in a given codebase and its stack.

It exists for framework-heavy projects where the idiomatic way to do something
isn't discoverable from type signatures — a wrapped or forked dependency, or a
runtime with its own registration rules — and where "add a config key" or "wire
a new operator" means touching five files, one of which is a re-export nobody
guesses. Deriving that map costs an agent a lot of reading. Reading it off a
diff that already worked costs almost nothing.

The skill itself is project-agnostic; everything specific to a project lives in
that project's own `.snippets` library.

See [`SKILL.md`](./SKILL.md) for the rules the agent follows; this file is about
installing and operating the skill itself.

## The `.snippets` library

The library lives at `.snippets/` in the project root and is **its own git
repository** — covered by the user's global gitignore, so the project repo never
sees it, stages it, or reports it in `git status`. It has meaningful history of
its own and can be pushed to its own remote. Operate on it with `git -C
.snippets …`.

Each snippet is one markdown file:

````
---
description: >
  What this shows how to do — the only thing a browsing agent sees.
tags: [config, plugins]
---

Optional prose outline of the touch points and why each is needed.

```diff
<the diff>
```
````

`description` is required (it's what a listing matches on). `tags` are what the
load-time summary is built from, so an untagged snippet is one nobody thinks to
go looking for.

## Injected tag coverage & permissions

On load the skill injects a one-line summary of the library — every tag, with a
count of the snippets carrying it — via
[dynamic context](https://code.claude.com/docs/en/skills#inject-dynamic-context).
That line stays in context for the rest of the session, so it has to stay small:
tags grow with the number of *areas* the library covers, while descriptions
would grow with every snippet ever added. It gives the agent a cheap gate — if
no tag is even loosely related to the work ahead, it drops the lookup without
spending a command; if one is, it runs the script for descriptions and opens the
single file that fits.

`scripts/list-snippets.sh` serves both steps, and always degrades to a single
explanatory line — never a crash or stray stderr — when there is no library,
it's empty, or `python3` is missing.

The `allowed-tools` frontmatter auto-approves exactly two read-only things: that
script, and `Read` on files under any `.snippets` directory. Nothing in this
skill writes; capturing a new snippet goes through the usual write and commit
prompts.

## Using the script directly

```sh
scripts/list-snippets.sh --tags           # every tag with counts (injected on load)
scripts/list-snippets.sh                  # name + tags + description of each snippet
scripts/list-snippets.sh --tag config     # filter by tag (repeatable, AND)
scripts/list-snippets.sh config set       # filter by free-text terms (AND)
scripts/list-snippets.sh --tag config set # both
```

The library is located by walking up from `$PWD` for a `.snippets` directory, so
the script works from a subdirectory or from a worktree nested under the project
root. `$SNIPPETS_DIR` overrides the search.

Files whose frontmatter is missing or has no `description` are listed at the end
as skipped, so they get fixed rather than silently staying unfindable.

## Install

`./install.py` links the skill into a Claude Code extension layout through
the installer engine vendored at [`vendor/extension-installer/`](./vendor/extension-installer/).
Per project:

```sh
./install.py
```

Into the Claude home (`~/.claude` by default):

```sh
./install.py --global
```

`./install.py --check` verifies the installed state without changing it;
`./install.py --uninstall` removes the links the installer manages.

The installed name (`snippets`) must match the skill `name:` in `SKILL.md`'s
frontmatter, since `allowed-tools` references the script by that installed path.

## Requirements

- `bash`; `python3` for the formatted index — without it the script falls back
  to dumping raw frontmatter blocks, which is still browsable.

## Layout

```
SKILL.md                    - the skill: when to consult, how to adapt, how to capture
scripts/list-snippets.sh    - tag summary (injected on load) and frontmatter listing
```
