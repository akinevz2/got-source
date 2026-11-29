# got-source

One command for the terminal's most common reflexes: **what you hand
`got` decides what it does** — a directory gets listed, a file gets
displayed (the display chain: `$EDITOR`, falling back to `cat`), and a
search is one `<filename>:<filecontent>` token away from exact.

## Demo

```console
> got                      # ls -al the current directory
> get docs                 # cd into docs/ and list it in one step
> get README.md            # view a file (the display chain)
> get Makefile: src/       # locate files named Makefile under src/
> get :traversal src/      # grep "traversal" with file+line numbers
> get Makefile:traversal src/   # grep only within the located files
> get @notes.md            # edit notes.md ($VISUAL → $EDITOR → cat)
> get +README.md           # watch README.md live (blitch → $PAGER → cat)
> get -README.md           # force a plain stdout view
```

## Why two names

`got` is a POSIX-sh script, `get` is a thin bash/zsh function wrapping
it — a subprocess can't `cd` for you, so the function owns the cd-then-
list flow (`get <dir>`, `get -` for the previous directory) while `got`
holds all the viewing/searching logic.

## Usage

```
got                              ls -al the current directory
got +<name> [more...]            watch <name> through the watch chain:
                                 blitch view (the inotify pager) →
                                 $PAGER → cat; a folder or extra args
                                 degrade to the display action
got @<name> [more...]            edit <name> through the edit chain:
                                 $VISUAL → $EDITOR → cat; if <name> is
                                 not a local file, resolve it on $PATH
                                 and follow symlinks to the real file;
                                 non-interactive: print the resolved
                                 path(s) instead
got @                            ls the current directory, then find
                                 extra names beneath it
got -<name> [more...]            force a plain stdout view of each
                                 -prefixed argument (any position
                                 before "--"; wins over +, @, and the
                                 search)
got <file...>                    display the files through the display
                                 chain: $EDITOR → cat
got <filename>:<filecontent> <haystack>
                                 the unified search: files named
                                 <filename> under <haystack>, grepped
                                 for <filecontent>.  Omit a part to
                                 widen: `:text` greps the whole
                                 haystack, `name:` locates by filename
                                 only; a bare query (no colon) stages
                                 names first, contents second; a token
                                 with a non-leading `::` stays a
                                 literal query, so `std::vector` greps
                                 verbatim
got <queries...> <file|dir>      same grammar — file targets always
                                 grep the content part
got <queries...> -- <file|dir>…  same, with an explicit queries/targets
                                 split

get -                            cd to the previous directory first
get <dir> [names...]             cd into <dir>, then search it:
                                 `got . <names...>` (names-first staging)
```

Without `--`: an argument that exists as a file/dir is a target,
everything else is a query. No queries → targets are displayed; queries
→ targets are searched.

## Fail-fast chains

The three display actions resolve through a candidate list, tried in
order — a **chain**:

| action | prefix | default chain | override |
| ------ | ------ | ------------- | -------- |
| edit   | `@`    | `$VISUAL` → `$EDITOR` → `cat` | `GOT_EDIT` |
| watch  | `+`    | `blitch` → `$PAGER` → `cat` | `GOT_WATCH` |
| display | (bare files) | `$EDITOR` → `cat` | `GOT_DISPLAY` |

A candidate whose binary does not resolve on `$PATH` is skipped.
Interactively, a resolved candidate that exits non-zero on an existing
file ("errors out on open") falls through to the next candidate.
Non-interactive callers (scripting environments — stdin or stdout not
a tty) bypass the chain entirely and get the terminal fallback: the
chain's LAST entry. An override replaces the whole default chain,
so keep the terminal fallback in it. The `-` prefix is the forced-
stdout view (bat/cat) and never enters a chain.

## Environment knobs

| variable | effect |
| -------- | ------ |
| `VISUAL`, `EDITOR` | the edit and display chain heads, in that order |
| `PAGER` | the watch-chain runner-up and the flood pager (default `less`) |
| `GOT_EDIT` / `GOT_WATCH` / `GOT_DISPLAY` | replace a whole default chain |
| `GOT_PAGE_LINES` | interactive content-output threshold before paging (default 40; `0` pages everything) |

## Search: one grammar, `<filename>:<filecontent>`

A query token is `<filename>:<filecontent>` against a directory
target (the haystack).  Omitting a part widens the search:

| query | meaning |
| ----- | ------- |
| `Makefile:traversal src/` | files named `Makefile` under `src/`, grepped for `traversal` |
| `Makefile: src/` | filenames only — locate, banner'd, fzf-picked when interactive |
| `:traversal src/` | content only — grep the whole haystack |
| `traversal src/` | bare query: auto staging — names first, contents second |

The parts are literal: `find -name` exactness for the filename,
`grep -e` for the content.  Argument orientation does not matter —
targets are the arguments that exist as paths, in any position.  File
targets always grep the content part (the meaningful one), with no
names stage.

Three parsing rules keep the grammar honest:

- a **leading colon** makes everything after it the content pattern —
  content containing colons is written with one (`:std::vector`);
- a token with a **non-leading `::`** stays a literal query, so
  `std::vector` greps verbatim instead of splitting;
- a single non-leading colon splits at the FIRST colon (`a:b:c` →
  name `a`, content `b:c`).

The old `-n`/`-c` switches are removed: `-n` now resolves as a
forced-view of a file named `n` and fails with the new grammar as the
hint.

Long interactive content output is never refused — anything longer
than `GOT_PAGE_LINES` lines (default 40) pages through `$PAGER`
(`less` as the fallback). Scripts always get the full raw output.

## The `+`, `-` and `@` prefixes

Three verbs, one mode each:

- **`+<name>`** is the watcher: it dispatches through the watch chain —
  by default `blitch view`, the inotify-based, colour-coded live pager
  (green added bytes, red deleted tokens, yellow replaced) — and `got`
  is gone into the winner; no polling happens in `got` at all. When the
  target is a folder, or extra arguments are present (the watch
  candidates view a single FILE), it degrades to the display action.
- **`@<name>`** is the editor: interactive, it dispatches through the
  edit chain (with `$PATH` resolution and symlink following); when
  stdin or stdout is not a tty it prints the canonical resolved
  path(s) instead, so `cat "$(get @x)"` keeps working. Bare `@` lists
  the current directory and finds extra names beneath it.
- **`-<name>`** is the explicit per-argument "view to stdout" override:
  wherever it appears (before `--`), that argument is displayed, no
  matter what — over the edit, watch, and display chains and over the
  query classification. Bare `-` is untouched: `get -` still cds to
  the previous directory.

## Requirements

- **blitch** — the inotify live pager behind `+`; without it the watch
  chain falls to `$PAGER`, then `cat`.
- **bat** — richer forced-stdout display (`-`); without it, plain `cat`.
- **fzf** — the pick UI for filename-stage matches; without it the
  matches still print, just without the picker.
- **less** (or `$PAGER`) — the flood paging for long interactive
  content output.

## Install

```sh
make install          # $HOME/.local prefix
```

`make install` distributes files only — it **never edits your rc
files** (we don't own them). The shell extension is wired by sourcing
the deployed hook ONCE — add this line yourself (dots machines wire it
via `~/.shellx.rc` instead):

```sh
[ -f "$HOME/.local/share/got/hook.sh" ] && . "$HOME/.local/share/got/hook.sh"
```

An existing `hook.sh` is preserved on install (theirs wins); after an
upgrade, `make install FORCE=1` clobbers it with the shipped default.
The repo's `hook.sh` is a gitignored path, force-add tracked and
skip-worktree'd — per-machine content and local tweaks stay out of
`git status`. Knobs: `PREFIX=...`, `DESTDIR=...` (staging),
`SKIP_RC=1` (skip the wiring report), `RC_FILES="..."` (wiring-report
scope). `make uninstall` removes the owned files — your rc line goes
inert automatically; `make uninstall-rc` strips LEGACY marker blocks
from old installs; `make check` smoke-tests the tree.

## Naming caveat

`got` collides with OpenBSD's Game of Trees VCS binary, and the word is
nearly unsearchable on its own. Search for "got-source" or the repo
URL; if the collision ever bites on your box, the script is standalone
— rename the installed file freely.

## Comment from author

Sorry for the binary-mode documentation. Tool produced via GLM-5.3-Flash
