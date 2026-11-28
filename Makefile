# got-source — install the `get` shell function + the `got` script.
#
#   make install      install files + deploy the hook + report wiring
#   make uninstall    remove the files (+ strip LEGACY rc blocks)
#   make check        smoke-test an installed tree
#
# Knobs:
#   PREFIX   install root (default $HOME/.local)
#   DESTDIR  staging prefix for packaged installs (prepended to PREFIX)
#   FORCE=1     clobber an existing deployed hook.sh with ours (the
#               upgrade path; default keeps an existing hook — theirs)
#   SKIP_RC=1   skip the rc wiring report
#   RC_FILES="..."   explicit rc file list (default: existing ~/.bashrc
#                    and ~/.zshrc)
#
# The shell extension is wired by a DISTRIBUTED hook file: make install
# deploys share/got/hook.sh and NEVER edits any rc file (we don't own
# them; the user's single sourcing line goes inert after uninstall).
# Wire your rc once with:
#   [ -f "$HOME/.local/share/got/hook.sh" ] && . "$HOME/.local/share/got/hook.sh"
# The repo-side hook.sh is a gitignored path, force-add tracked and
# skip-worktree'd: per-machine content and local tweaks stay out of
# git status; unset skip-worktree to change the committed default.

PREFIX    ?= $(HOME)/.local
BINDIR    := $(DESTDIR)$(PREFIX)/bin
SHAREDIR  := $(DESTDIR)$(PREFIX)/share/got
# Distributed paths must reference the REAL (post-staging) location, so
# they derive from PREFIX alone — DESTDIR is packaging scaffolding only.
GET_SH    := $(PREFIX)/share/got/get.sh
HOOK_SH   := $(PREFIX)/share/got/hook.sh
DESTHOOK  := $(SHAREDIR)/hook.sh
# The repo-side hook artifact (see header).
HOOK      := hook.sh

RC_FILES  ?= $(wildcard $(HOME)/.bashrc $(HOME)/.zshrc)

.DEFAULT_GOAL := install
.PHONY: install install-bin install-hook install-rc-verify uninstall uninstall-rc check

install: install-bin install-hook install-rc-verify
	@echo "got-source: installed ($(BINDIR)/got, $(SHAREDIR)/get.sh, $(HOOK_SH))"

install-bin:
	@install -d "$(BINDIR)" "$(SHAREDIR)"
	@install -m 0755 got "$(BINDIR)/got"
	@install -m 0644 get.sh "$(SHAREDIR)/get.sh"

# First generation writes the portable default (the standard $HOME/.local
# path, expanded by the shell at source time) and force-adds it with
# skip-worktree, so per-machine content never shows in git status.
# Deployment: an existing hook.sh is THE USER'S — kept as-is unless
# FORCE=1 clobbers it with ours (the upgrade path).
install-hook:
	@install -d "$(SHAREDIR)"
	@if [ ! -f "$(HOOK)" ]; then \
		if [ "$(GET_SH)" = "$(HOME)/.local/share/got/get.sh" ]; then \
			_src='$$HOME/.local/share/got/get.sh'; \
		else \
			_src='$(GET_SH)'; \
		fi; \
		{ printf '%s\n' '# got-source hook — sourced ONCE from your shell rc;'; \
		  printf '%s\n' '# this file is distributed and refreshed by make install.'; \
		  printf '[ -f "%s" ] && . "%s"\n' "$$_src" "$$_src"; } > "$(HOOK)"; \
		if git rev-parse --git-dir >/dev/null 2>&1; then \
			git add -f "$(HOOK)" 2>/dev/null || true; \
			git update-index --skip-worktree "$(HOOK)" 2>/dev/null || true; \
		fi; \
		echo "got-source: generated $(HOOK) (gitignored, force-add tracked, skip-worktree)"; \
	fi
	@if [ -f "$(DESTHOOK)" ] && [ -z "$(FORCE)" ]; then \
		echo; \
		echo "got-source: WARNING: existing hook.sh kept as-is (theirs wins)"; \
		echo "got-source: after an upgrade the new default hook is NOT applied until you run:"; \
		echo "got-source:   make install FORCE=1"; \
		echo; \
	else \
		install -m 0644 "$(HOOK)" "$(DESTHOOK)" \
			&& echo "got-source: hook deployed ($(HOOK_SH))$(if $(FORCE), — clobbered with ours)"; \
	fi

# Check, never touch: report how each rc file is wired, or the exact
# line for the user to add. The user owns their rc files; make install
# only distributes files.
install-rc-verify:
ifeq ($(SKIP_RC),)
	@for rc in $(RC_FILES); do \
		[ -f "$$rc" ] || continue; \
		if grep -qF 'hook.sh' "$$rc"; then \
			echo "got-source: hook wired in $$rc"; \
		elif grep -qF 'share/got/get.sh' "$$rc"; then \
			echo "got-source: $$rc sources get.sh directly (legacy/dots wiring; fine)"; \
		elif grep -qF '# >>> got-source >>>' "$$rc"; then \
			echo "got-source: LEGACY marker block in $$rc — strip it with 'make uninstall-rc', then add the hook line"; \
		else \
			echo "got-source: no hook in $$rc — add this ONE line (you own the file; we never write it):"; \
			echo "  [ -f \"$(HOME)/.local/share/got/hook.sh\" ] && . \"$(HOME)/.local/share/got/hook.sh\""; \
		fi; \
	done
endif

uninstall: uninstall-rc
	@rm -f "$(BINDIR)/got" "$(SHAREDIR)/get.sh" "$(SHAREDIR)/hook.sh"
	@rmdir -p "$(SHAREDIR)" 2>/dev/null || true
	@echo "got-source: uninstalled (your rc sourcing line goes inert without the files)"

uninstall-rc:
	@for rc in $(RC_FILES); do \
		[ -f "$$rc" ] || continue; \
		tmp=$$(mktemp); \
		sed "\|^# >>> got-source >>>\$$|,\|^# <<< got-source <<<\$$|d" "$$rc" > "$$tmp" \
			&& cat "$$tmp" > "$$rc"; \
		rm -f "$$tmp"; \
	done

check:
	@"$(BINDIR)/got" --help >/dev/null && echo "got-source: got runs"
	@sh -c '. "$(SHAREDIR)/get.sh" && type get >/dev/null' \
		&& echo "got-source: get() sources"
	@tmp=$$(mktemp -d); \
	printf 'got-smoke\n' > "$$tmp/f"; \
	mkdir -p "$$tmp/sub"; \
	printf 'deep-needle\n' > "$$tmp/sub/named-file"; \
	"$(BINDIR)/got" "+$$tmp/f" </dev/null | grep -qx 'got-smoke' \
		&& echo "got-source: + watches via blitch (non-tty dump)"; \
	"$(BINDIR)/got" "@$$tmp/f" </dev/null | grep -qx "$$tmp/f" \
		&& echo "got-source: @ prints the resolved path"; \
	"$(BINDIR)/got" "-$$tmp/f" </dev/null | grep -qx 'got-smoke' \
		&& echo "got-source: - forces the view"; \
	"$(BINDIR)/got" named-file "$$tmp" </dev/null | grep -q "named-file" \
		&& echo "got-source: dir+query locates by filename first"; \
	"$(BINDIR)/got" deep-needle "$$tmp" </dev/null | grep -q "deep-needle" \
		&& echo "got-source: no-name-match falls back to content grep"; \
	"$(BINDIR)/got" :deep-needle "$$tmp" </dev/null | grep -q "deep-needle" \
		&& echo "got-source: ':text' greps the whole haystack"; \
	out=$$("$(BINDIR)/got" named-file:deep-needle "$$tmp" </dev/null); \
	printf '%s' "$$out" | grep -q "named-file:1:deep-needle" \
		&& echo "got-source: 'name:text' greps within located files only"; \
	out=$$("$(BINDIR)/got" named-file: "$$tmp" </dev/null); \
	printf '%s' "$$out" | grep -q "named-file$$" \
		&& echo "got-source: 'name:' locates by filename only"; \
	rm -rf "$$tmp"
	@if [ -f "$(SHAREDIR)/hook.sh" ]; then \
		sh -c '. "$(SHAREDIR)/hook.sh" && type get >/dev/null' \
			&& echo "got-source: hook.sh sources"; \
	else \
		echo "got-source: hook.sh not deployed (run make install)"; \
	fi
