---
name: snippets
description: Look up this project's `.snippets` library — worked examples, each a captured git diff showing how a recurring task is actually carried out in this codebase and its stack — before writing code whose shape you would otherwise derive from scratch. Reach for it when about to do framework-heavy or non-obvious wiring such as hooking into an extension point, adding a config option, registering something with a runtime or plugin system, implementing an interface the framework calls back into, or threading a value through layers; when working in a wrapped, forked, or heavily abstracted dependency whose idiomatic usage is not visible in the type signatures; when you catch yourself hunting the codebase for an existing example to copy; when the user says "check the snippets", "is there a snippet for X", "save this as a snippet"; and when an approach you just worked out is worth capturing for next time. Injects the library's tag coverage on load.
allowed-tools:
  - Bash(*/.claude/skills/snippets/scripts/list-snippets.sh)
  - Bash(*/.claude/skills/snippets/scripts/list-snippets.sh *)
  - Read(.snippets/**)
  - Read(//**/.snippets/**)
---

# Snippets: worked examples of how a thing is done here

`.snippets/` at the project root is a library of **worked examples**. Each file
is one markdown document: frontmatter carrying a `description` and `tags`, an
optional prose outline, and a git diff showing one complete, repeatable way of
carrying out a recurring task in this codebase.

A snippet answers *"what does doing X here actually touch, and in what shape?"*
— which files, which extension points, which registration steps, in what order.
That is knowledge that costs a lot to re-derive by reading a forked framework's
source, and almost nothing to read off a diff someone already got working.

The moments a lookup pays for itself: you're about to add a config option, an
extension, an implementation of an interface the framework calls back into, or
a service registration, and aren't sure what the full set of touch points is;
you're in a wrapped or forked dependency where the wiring isn't visible in the
type signatures; you're about to grep for "an existing example of X to copy"; or
the change ahead looks like four or more files touched in a mechanical,
repeatable way.

## What the library covers

!`${CLAUDE_SKILL_DIR}/scripts/list-snippets.sh --tags`

That is the whole library summarised by category, injected fresh on load. It is
deliberately *not* the descriptions — those grow without bound as the library
does, and this line has to stay in context for the rest of the session.

Use it as a cheap gate. If no tag is even loosely related to the work ahead,
skip the lookup and get on with the task. If one is, spend a single command to
see what's actually in there.

## Workflow

1. **List the candidates.** Run the script — with `--tag <tag>` when a tag above
   matches, bare for the whole library, or with free-text terms to narrow it:

   ```
   ${CLAUDE_SKILL_DIR}/scripts/list-snippets.sh --tag <tag>
   ${CLAUDE_SKILL_DIR}/scripts/list-snippets.sh
   ${CLAUDE_SKILL_DIR}/scripts/list-snippets.sh config set
   ```

   You get one entry per snippet — absolute path, tags, description. Still
   metadata only; no snippet body has been read yet. Match on the *task*, not on
   vocabulary: a snippet described as "add a custom config key" is the right read
   for "make the cache TTL settable at runtime", because the touch points are
   the same.
2. **Read the one that fits, in full**, with the Read tool at the absolute path
   the listing prints. Read the prose outline *and* the diff — the outline says
   which parts are the essential pattern and which are incidental to the
   example.
3. **Adapt it to the task at hand.** Work out the current equivalent of each
   touch point in the diff, then write the change yourself.
4. **Verify normally.** A snippet is evidence of an approach that worked once,
   not evidence that your adaptation compiles. Build and test as you always
   would.

Consulting the library is worth a look, never an obligation. If nothing fits,
proceed as normal — no need to report the miss.

If the tag line above shows an unexpanded injection placeholder, an error, or a
policy message instead of a summary, the injection didn't run — run the script
yourself before deciding there's nothing relevant.

## A snippet is a pattern, not a patch

This is the one way to get snippets wrong. **Never apply a snippet
mechanically** — no `git apply`, no `patch`, no copying hunks verbatim into
files.

The diff was captured against the tree as it stood at some earlier moment. Its
line numbers, hunk context, surrounding identifiers, and the upstream APIs it
calls are all a snapshot; the current tree has moved. What survives the drift is
the *shape*: the set of places that need touching, the extension point being
implemented, the registration that makes the runtime notice, the order things
have to happen in.

So read it as a map, and treat every concrete detail as a claim to re-check
against the code in front of you:

- **The set of files is the real payload.** A pattern that touches five files
  fails silently when you find four of them yourself. That fifth hunk — some
  `mod.rs` re-export, a registration in a startup path — is usually the part
  that was expensive to discover.
- **Names and signatures may have drifted.** If a function in the diff no longer
  exists, find its current equivalent rather than assuming the snippet is stale
  and abandoning it. The pattern usually outlives the rename.
- **Prune the example's scaffolding.** Diffs are often captured from a spike, so
  they can carry `dbg!()`, temporary logging, or a hardcoded value that proved
  the wiring worked. Those demonstrate the mechanism; they are not part of what
  you ship.
- **A stale snippet is worth fixing.** If a snippet turns out to describe a shape
  the codebase has genuinely moved past, say so, and offer to re-capture it from
  the change you just made.

## Capturing a new snippet

Capture when you have just worked out something **repeatable and non-obvious**:
it took real effort to find the touch points, and the next occurrence of the
same task would benefit from the map. Skip anything a reader would derive
directly from the type signatures, and skip one-off fixes — a bug fix is not a
pattern.

Ask before adding one unless the user asked for it. Then:

1. **Get the diff.** Usually `git diff <base>..HEAD -- <the files that matter>`,
   or `git show <sha>`. Trim it to the hunks that carry the pattern — unrelated
   changes that rode along in the same commit are noise that makes the shape
   harder to see.
2. **Resolve the library's location**, and use that absolute path for the rest
   of this procedure — never a bare relative `.snippets`:

   ```
   ${CLAUDE_SKILL_DIR}/scripts/list-snippets.sh --path
   ```

   This matters because you may be running inside a worktree, where a relative
   `.snippets` resolves to a throwaway copy that is lost when the worktree is
   removed. `--path` always names the library in the main checkout, whether or
   not it exists yet.
3. **Write the file** as `<library>/<area>_<action>.md`, snake_case
   (`config_add_custom_key.md`):

   ````markdown
   ---
   description: >
     One or two sentences saying what this shows how to do. This is what a
     browsing agent reads to decide, so name the task, not the implementation.
   tags: [config, plugins]
   ---

   Optional short outline: the touch points in order, and why each is needed.
   Call out anything in the diff that is incidental to the example rather than
   part of the pattern.

   ```diff
   <the trimmed diff>
   ```
   ````

   `description` is required and is what a listing matches on — phrase it as the
   task ("how to add a config key the runtime picks up at startup"), not as a
   changelog entry ("added `StatisticsConfigExtension`").

   **Tag it.** Tags are the only part of the library visible before anything is
   listed, so an untagged snippet is one nobody thinks to go looking for. Reuse
   tags already in the coverage summary above rather than coining near-synonyms
   — a new `cfg` alongside an existing `config` splits the category and makes
   both look smaller than they are. Coin a new tag only for genuinely new
   ground.
4. **Commit it in the library's own repo**, so it outlives the working tree:
   `git -C <library> add <file>` then `git -C <library> commit`, using the
   absolute path from step 2. This is a normal commit and follows whatever
   commit conventions the user has set.

## The `.snippets` repo

`.snippets` is a self-contained git repository that the project repo cannot see
— it is covered by the user's global gitignore, so it never shows up in the
project's `git status` and is never staged there.

Three consequences that matter:

- **Always target it explicitly** with `git -C <library> <cmd>`. A bare `git add
  .snippets` from the project root does nothing useful, and the library's own
  history is only reachable through `-C`.
- **It lives in the main checkout, and only there.** Being untracked, it is
  absent from every fresh worktree. Reading is handled for you — the script
  walks up and finds it, and this skill's permissions cover reads at any path —
  but anything that *writes* must use the absolute path from
  `list-snippets.sh --path`. A snippet written to a relative `.snippets` while
  you are inside a worktree lands in a copy that git ignores and `git worktree
  remove` deletes without warning.
- **Commit snippets as you add them.** The library has meaningful history and
  can be pushed to a remote of its own; leaving new snippets uncommitted in a
  working tree that nothing else tracks is how they get lost.

Never commit a snippet containing credentials, tokens, or customer data — the
library is pushable, and a diff captured from a spike is exactly where a
hardcoded secret hides.
