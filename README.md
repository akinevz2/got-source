# got-source

One command for the terminal's most common reflexes: **what you hand
`got` decides what it does** — a directory gets listed, a file gets
displayed (bat, or cat as the fallback), a word gets grepped, and a
loose query over a folder becomes a filename search with an fzf pick.

## Demo

```console
> got                      # ls -al the current directory
> get docs                 # cd into docs/ and list it in one step
> get README.md            # view a file (bat; plain cat without it)
> get traversal src/       # grep "traversal" with file+line numbers
> get -n release .         # filename search under ./ — fzf picks one
> get @notes.md            # open notes.md in $EDITOR
> get +README.md           # watch README.md live (blitch pager)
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
got +<name> [more...]            watch <name> live via blitch view (the
                                 colour-coded inotify pager); without
                                 blitch — or for a folder or extra
                                 args — degrade to the editor action
got @<name> [more...]            open <name> in $EDITOR; if <name> is not
                                 a local file, resolve it on $PATH and
                                 follow symlinks to the real file;
                                 non-interactive: print the resolved
                                 path(s) instead
got @                            ls the current directory, then find
                                 extra names beneath it
got -<name> [more...]            force a plain stdout view of each
                                 -prefixed argument (any position
                                 before "--"; wins over +, @, grep)
got <dir> [names...]             ls the dir, then find each name beneath it
got <file...>                    cat/bat the files
got <queries...> <file|dir>      grep each query (with file+line numbers);
                                 for a folder, find matching filenames
                                 under it and fzf-pick one
got <queries...> -- <file|dir>…  same, with an explicit queries/targets
                                 split
got -n <queries...> <dir>        filename search + fzf pick

get -                            cd to the previous directory first
get <dir> [names...]             cd into <dir>, then behave like `got .`
```

Without `--`: an argument that exists as a file/dir is a target,
everything else is a query. No queries → targets are displayed; queries
→ targets are searched.

## The `+`, `-` and `@` prefixes

Three verbs, one mode each:

- **`+<name>`** is the watcher: it execs into `blitch view` — the
  inotify-based, colour-coded live pager (green added bytes, red
  deleted tokens, yellow replaced) — and `got` is gone; no polling
  happens in `got` at all. Without `blitch` on PATH — or when the
  target is a folder, or extra arguments are present (`blitch` views
  a single FILE) — it degrades to exactly the editor action of
  `@<name>`.
- **`@<name>`** is the editor: interactive, it opens `$EDITOR` (with
  `$PATH` resolution and symlink following); when stdin or stdout is
  not a tty it prints the canonical resolved path(s) instead, so
  `cat "$(get @x)"` keeps working. Bare `@` lists the current
  directory and finds extra names beneath it.
- **`-<name>`** is the explicit per-argument "view to stdout" override:
  wherever it appears (before `--`), that argument is displayed, no
  matter what — over the editor, over the watch, and over the query
  classification. Bare `-` is untouched: `get -` still cds to the
  previous directory.

## Requirements

- **bat** — richer file display; without it, plain `cat` is used.
- **fzf** — the pick UI for folder filename search; without it the
  search still prints matches, just without the picker.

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
