# get.sh — the `get` shell function behind `got`.
#
# Sourced by bash and zsh (via the got-source rc hook, or ~/.shellx.rc
# on dots-managed machines).  POSIX-portable: no bashisms, no zshisms.
#
# `got` (~/.local/bin/got) holds all the logic; `get` is the shell
# wrapper doing what a child process cannot: cd.  The flows:
#
#   get -            cd to the previous directory, then `got`
#   get <dirs...>    cd through every named dir, list the last
#   get <mix>        the MIXED BAG: every argument that exists as a
#                    DIRECTORY is a search root, wherever it sits; +,
#                    - and @ prefixed args are actioned names (+ WATCH,
#                    - DISPLAY, @ EDIT) searched after prefix-stripping
#                    under ALL roots; bare non-dirs are extra seeds with
#                    the default display action.  Each seed gets its own
#                    incremental fzf; the bundle exhausts in order —
#                    watches sequentially (closing one proceeds to the
#                    next), then the printouts, then ONE editor for the
#                    whole @-bundle, each pick preceded by cd into its
#                    containing folder + ls.  Without dirs the same
#                    bundle exhausts over the named files directly in
#                    the cwd; @-names pass raw to that one editor
#                    (existing files/dirs open naturally, nonexistent
#                    names open as fresh files when the editor
#                    supports it).
#   get <args>       anything else: raw `got` (display, search
#                    grammar, "@" edit with PATH resolution...)
get() {
    if [ $# -gt 0 ]; then
        if [ "$1" = "-" ]; then
            cd - || return 1
            shift
        elif [ -f "$1" ]; then
            # DEFINITELY a file (exists as a regular path in the cwd):
            # every LATER argument is a string to search for inside it,
            # line-numbered — got's `--`-split makes them queries even
            # when a word happens to name an existing path.
            f=$1
            shift
            got "$@" -- "$f"
            return $?
        elif [ $# -eq 1 ]; then
            # one bare argument: a dir is entered and listed, anything
            # else is got's raw display / PATH-resolve view
            if [ -d "$1" ]; then
                cd -- "$1" || return 1
                got
                return $?
            fi
            got "$@"
            return $?
        elif [ -d "$1" ]; then
            # DIR-FIRST: the quick locate — the remaining names go
            # through one seeded incremental fzf each; the pick cds
            # into the containing folder
            _get_mixed "$@"
            return $?
        elif _get_prefixed "$@"; then
            # action prefixes anywhere: the mixed-bag bundle
            _get_mixed "$@"
            return $?
        else
            # NAME-FIRST (the first argument is not a local path):
            # every later DIRECTORY argument is an enumeration root —
            # all fuzzy filename matches are printed, nothing is
            # picked or opened.  No dirs in the mix: the no-roots
            # bundle (display/act directly in the cwd).
            dirs_nl=""
            seeds_nl=""
            for a in "$@"; do
                if [ -d "$a" ]; then
                    dirs_nl="$dirs_nl$a
"
                else
                    seeds_nl="$seeds_nl$a
"
                fi
            done
            if [ -n "$dirs_nl" ]; then
                case $- in
                    *f*) was_f=1 ;;
                    *)   was_f=0 ; set -f 2>/dev/null ;;
                esac
                oifs=$IFS
                IFS='
'
                for dd in $dirs_nl; do
                    if ap=$(cd -- "$dd" 2>/dev/null && pwd); then
                        absdirs="$absdirs$ap
"
                    fi
                done
                set -- $absdirs
                IFS=$oifs
                _get_restore_f "$was_f"
                export GOT_ENUM=1
                for nm in $seeds_nl; do
                    got "$nm" -- "$@"
                done
                unset GOT_ENUM
                return 0
            fi
            _get_mixed "$@"
            return $?
        fi
    fi
    got "$@"
}

# True when ANY argument carries a +, - or @ action prefix
# (a prefix alone is not an action — it needs a name after it).
# The dash is FIRST: "[+-@]" parses "+".."-" as a character RANGE
# (silently including "," and ".") — a dot-prefixed path must never
# be read as an actioned name.
_get_prefixed() {
    for a in "$@"; do
        case $a in
            [-+@]?*) return 0 ;;
        esac
    done
    return 1
}

# Restore noglob to the caller's state (0 = it was off; we turned it
# on for the splitting and must turn it back off).
_get_restore_f() {
    if [ "$1" -eq 0 ]; then
        set +f 2>/dev/null
    fi
    return 0
}

# One LOOK-AROUND step for a pick path: cd into its containing
# folder, echo the pick, list the folder.
_get_arrive() {
    cd -- "$(dirname -- "$1")" || return 1
    printf '%s\n' "$1"
    got
}

# The mixed bag: classify EVERY argument.  Seeds are collected as
# "<action><name>" pairs: the action is a single leading character
# (+ watch, - display, @ edit, . default display).
_get_mixed() {
    dirs_nl=""
    seeds_nl=""
    first_dir=""
    inplace=0
    for a in "$@"; do
        case $a in
            "")     ;;
            :*|*:*) inplace=1 ;;
            [-+@]?*)
                seeds_nl="$seeds_nl${a%"${a#?}"}${a#?}
"
                ;;
            *)
                if [ -d "$a" ]; then
                    [ -n "$first_dir" ] || first_dir=$a
                    dirs_nl="$dirs_nl$a
"
                else
                    seeds_nl="$seeds_nl.$a
"
                fi
                ;;
        esac
    done
    case $- in
        *f*) was_f=1 ;;
        *)   was_f=0 ; set -f 2>/dev/null ;;
    esac
    if [ $inplace -eq 1 ]; then
        # Grammar queries keep the staged search, rooted at the first
        # dir (or plain got in the cwd when no dir is in the mix).
        oifs=$IFS
        IFS='
'
        for dd in $dirs_nl; do
            first_dir=$dd
            break
        done
        IFS=$oifs
        if [ -n "$dirs_nl" ]; then
            cd -- "$first_dir" || return 1
            got . "$@"
            rc=$?
        else
            got "$@"
            rc=$?
        fi
        _get_restore_f "$was_f"
        return $rc
    fi
    oifs=$IFS
    IFS='
'
    if [ -z "$dirs_nl" ]; then
        # No roots: the bundle acts right here in the cwd — watches
        # exhaust sequentially (closing one proceeds to the next),
        # then the printouts, then ONE editor for the whole @-bundle
        # (existing files/dirs pass as-is, nonexistent names pass raw
        # as fresh files when the editor supports them).
        for entry in $seeds_nl; do
            act=${entry%"${entry#?}"}
            case $act in
                +) got +"${entry#?}" ;;
            esac
        done
        for entry in $seeds_nl; do
            act=${entry%"${entry#?}"}
            case $act in
                -) got -"${entry#?}" ;;
            esac
        done
        edits_nl=""
        for entry in $seeds_nl; do
            act=${entry%"${entry#?}"}
            case $act in
                @) edits_nl="$edits_nl${entry#?}
" ;;
            esac
        done
        IFS=$oifs
        if [ -n "$edits_nl" ]; then
            IFS='
'
            set -- $edits_nl
            IFS=$oifs
            first=$1
            shift
            export GOT_RAW_EDIT=1
            got "@$first" "$@"
            rc=$?
            unset GOT_RAW_EDIT
        else
            rc=0
        fi
        _get_restore_f "$was_f"
        return $rc
    fi
    if [ -z "$seeds_nl" ]; then
        # Names-less: walk through every named dir (the list of
        # roots), stop in the last one, list it.
        for dd in $dirs_nl; do
            if ! cd -- "$dd"; then
                IFS=$oifs
                _get_restore_f "$was_f"
                return 1
            fi
        done
        IFS=$oifs
        got
        _get_restore_f "$was_f"
        return 0
    fi
    # Roots present: resolve every root to an ABSOLUTE path first, so
    # the cds made while dispatching picks cannot break the searches
    # of the remaining seeds.  Each seed gets its own union search
    # (one incremental fzf over all roots) and yields at most one
    # pick.
    absdirs_nl=""
    for dd in $dirs_nl; do
        if ap=$(cd -- "$dd" && pwd); then
            absdirs_nl="$absdirs_nl$ap
"
        else
            echo "get: not a directory: $dd" >&2
        fi
    done
    set -- $absdirs_nl
    IFS=$oifs
    found_nl=""
    export GOT_PICK=1
    for entry in $seeds_nl; do
        act=${entry%"${entry#?}"}
        nm=${entry#?}
        pick=$(got "$nm" -- "$@")
        case $pick in
            ?*) found_nl="$found_nl$act$pick
" ;;
        esac
    done
    unset GOT_PICK
    # Watches exhaust sequentially, each with the look-around.
    for fnd in $found_nl; do
        act=${fnd%"${fnd#?}"}
        case $act in
            +)
                p=${fnd#?}
                _get_arrive "$p" && got +"$p"
                ;;
        esac
    done
    # Then the printouts.
    for fnd in $found_nl; do
        act=${fnd%"${fnd#?}"}
        case $act in
            -)
                p=${fnd#?}
                _get_arrive "$p" && got -"$p"
                ;;
        esac
    done
    # Then ONE editor for the whole @-bundle.
    edits_nl=""
    last_edit=""
    for fnd in $found_nl; do
        act=${fnd%"${fnd#?}"}
        case $act in
            @)
                p=${fnd#?}
                edits_nl="$edits_nl$p
"
                last_edit=$p
                ;;
        esac
    done
    IFS=$oifs
    if [ -n "$last_edit" ]; then
        _get_arrive "$last_edit"
    fi
    if [ -n "$edits_nl" ]; then
        IFS='
'
        set -- $edits_nl
        IFS=$oifs
        first=$1
        shift
        export GOT_RAW_EDIT=1
        got "@$first" "$@"
        rc=$?
        unset GOT_RAW_EDIT
    else
        rc=0
    fi
    # The default display action for bare seeds — after the prefixed
    # bundle, ending in the same look-around as the plain flow.
    IFS='
'
    for fnd in $found_nl; do
        act=${fnd%"${fnd#?}"}
        case $act in
            .)
                p=${fnd#?}
                _get_arrive "$p" && got -"$p"
                ;;
        esac
    done
    IFS=$oifs
    _get_restore_f "$was_f"
    return $rc
}
