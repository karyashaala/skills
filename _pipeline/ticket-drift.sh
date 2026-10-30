#!/usr/bin/env bash
# ticket-drift.sh — is this ticket still true against the tree it will be built on?
#
#   ticket-drift.sh <ID>     one ticket, e.g. RN04 or S1-1 — full report
#   ticket-drift.sh all      every ticket whose Status is open, in progress or blocked —
#                            per ticket only the lines that need eyes, then a table
#
# Base commit: the last `plan:` / `docs(plan):` commit that touched the ticket file.
# Nothing to fill in by hand; the commit prefix is the anchor.
#
# Every backticked cite in the ticket is classified:
#   ok       path    exists, untouched since base
#   touched  path    exists, N commits touched it since base — re-read the cited region
#   ok       dir     directory exists (no touch count; a directory is a scope, not a claim)
#   ok       symbol  found in code (outside plan/, .repos/ and *.md — a doc mention never
#                    satisfies a code cite); `A.b.c` may match by its last segment, tagged
#   ok       text    not a file, but the literal string is in the tree: package name, URL,
#                    script or service name
#   MISSING          none of the above — stale, or a thing the ticket is about to create
# A `file.ts:123` cite is checked as the file and tagged: the format bans line numbers.
# Tokens with spaces, quotes, globs, braces or under 4 chars are skipped (commands, strings).
#
# Every `Depends on` ticket: done and its commit is an ancestor of HEAD ("in tree"),
# done but on another branch ("NOT in this tree"), or not done yet (queued).
#
# Exit: 0 clean · 1 at least one MISSING cite · 2 a dependency is not in this tree.
# It reports; the reader decides. Run from anywhere inside the repo.

set -u
cd "$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "not in a git repo" >&2; exit 3; }
[ -d plan/tickets ] || { echo "no plan/tickets/ here" >&2; exit 3; }

QUIET=0
CODE=(':!plan' ':!.repos' ':!*.md' ':!*.lock')   # where a symbol must live
TEXT=(':!plan' ':!.repos' ':!*.lock')            # where a name may live

find_ticket() { find plan/tickets -name "$1-*.md" | head -1; }
status_of()   { grep -m1 -oE 'Status: .*' "$1" | sed 's/^Status: //'; }
id_of()       { basename "$1" .md | sed -E 's/^([A-Z]+[0-9]+(-[0-9]+)?)-.*/\1/'; }
hits()        { git grep -Fl -e "$1" -- "${@:2}" 2>/dev/null | wc -l | tr -d ' '; }

base_of() {
  local f=$1 b
  b=$(git log -1 --format=%h --grep='^plan' --grep='^docs(plan)' -- "$f")
  [ -z "$b" ] && b=$(git log --format=%h --diff-filter=A -- "$f" | tail -1)
  [ -z "$b" ] && b=$(git rev-parse --short HEAD)
  echo "$b"
}

# One ticket. Prints the report; returns 0/1/2 as documented above.
check_ticket() {
  local id=$1 f=$2
  local base ok=0 touched=0 missing=0 skipped=0 depbad=0 depqueued=0 rc=0
  base=$(base_of "$f")

  echo "== $id · $(status_of "$f" | cut -c1-60)"
  echo "   $f"
  echo "   base $base ($(git log -1 --format='%cs "%s"' "$base" | cut -c1-70)) · commits on HEAD since base: $(git rev-list --count "$base"..HEAD)"

  # ---- dependencies -------------------------------------------------------
  local depline deps d df ds dh
  depline=$(grep -m1 '^Depends on:' "$f" | sed 's/^Depends on://; s/\. .*//')
  deps=$(printf '%s' "$depline" | grep -oE '[A-Z]{1,3}[0-9]{1,3}(-[0-9]+)?' | sort -u)
  for d in $deps; do
    df=$(find_ticket "$d")
    if [ -z "$df" ]; then
      echo "   dep  $d  no ticket file (milestone or decision reference, not a ticket)"; continue
    fi
    ds=$(status_of "$df")
    dh=$(printf '%s' "$ds" | grep -oE 'done \([0-9a-f]{7,}' | grep -oE '[0-9a-f]{7,}$')
    if [ -z "$dh" ]; then
      echo "   dep  $d  not done yet: ${ds:0:50}"; depqueued=$((depqueued+1))
    elif ! git cat-file -e "$dh^{commit}" 2>/dev/null; then
      echo "   dep  $d  done ($dh) but that commit is not in this repo"; depbad=1
    elif git merge-base --is-ancestor "$dh" HEAD; then
      [ "$QUIET" -eq 0 ] && echo "   dep  $d  done ($dh) in tree"
    else
      echo "   dep  $d  done ($dh) NOT in this tree — wrong branch?"; depbad=1
    fi
  done

  # ---- cites --------------------------------------------------------------
  local tok esc paths n tag seg
  while IFS= read -r tok; do
    [ -z "$tok" ] && continue
    case "$tok" in
      *" "*|//*|'$'*|'"'*|"'"*|-*|'<'*|':'*|*'('*|*'*'*|*'|'*|*'{'*|*'['*|*…*)
        skipped=$((skipped+1)); continue;;
    esac
    if [ ${#tok} -lt 4 ]; then skipped=$((skipped+1)); continue; fi

    tag=""
    if [[ "$tok" =~ ^(.+):[0-9]+(-[0-9]+)?$ ]]; then
      tok=${BASH_REMATCH[1]}; tag="  (line-number cite — the format bans these)"
    fi

    if [[ "$tok" == */* || "$tok" =~ ^[A-Za-z0-9_.-]+\.[A-Za-z]{1,5}$ ]]; then
      tok=${tok%/}
      esc=$(printf '%s' "$tok" | sed 's/[.[\*^$]/\\&/g')
      paths=$(git ls-files | grep -E "(^|/)${esc}$")
      if [ -n "$paths" ]; then
        # shellcheck disable=SC2086
        n=$(git rev-list --count "$base"..HEAD -- $paths)
        if [ "$n" -gt 0 ]; then
          printf '   touched  path    %-58s %s commits since base%s\n' "$tok" "$n" "$tag"; touched=$((touched+1))
        else
          [ "$QUIET" -eq 0 ] && echo "   ok       path    $tok$tag"; ok=$((ok+1))
        fi
      elif [ -n "$(git ls-files -- "$tok/" 2>/dev/null | head -1)" ]; then
        [ "$QUIET" -eq 0 ] && echo "   ok       dir     $tok$tag"; ok=$((ok+1))
      else
        n=$(hits "$tok" "${TEXT[@]}")
        if [ "$n" -gt 0 ]; then
          [ "$QUIET" -eq 0 ] && printf '   ok       text    %-58s %s files%s\n' "$tok" "$n" "$tag"; ok=$((ok+1))
        else
          echo "   MISSING  path    $tok$tag"; missing=$((missing+1))
        fi
      fi

    elif [[ "$tok" =~ ^[A-Za-z_][A-Za-z0-9_.:-]*$ ]]; then
      n=$(hits "$tok" "${CODE[@]}")
      if [ "$n" -eq 0 ] && [[ "$tok" == *.* ]]; then
        # `BRAND.urls.hostedApp` is never written literally; try the last segment when it
        # looks like an identifier rather than a word (5+ chars, not all lowercase)
        seg=${tok##*.}
        if [ ${#seg} -ge 5 ] && [[ "$seg" != "$(printf '%s' "$seg" | tr 'A-Z' 'a-z')" ]]; then
          n=$(hits "$seg" "${CODE[@]}")
          [ "$n" -gt 0 ] && tag="  (matched by last segment $seg)"
        fi
      fi
      if [ "$n" -gt 0 ]; then
        [ "$QUIET" -eq 0 ] && printf '   ok       symbol  %-58s %s files%s\n' "$tok" "$n" "$tag"; ok=$((ok+1))
      else
        echo "   MISSING  symbol  $tok$tag"; missing=$((missing+1))
      fi

    else
      skipped=$((skipped+1))
    fi
  done < <(grep -oE '`[^`]+`' "$f" | tr -d '`' | sort -u)

  # ---- summary ------------------------------------------------------------
  local depnote="deps ok"
  [ "$depqueued" -gt 0 ] && depnote="$depqueued dep(s) queued"
  [ "$depbad" -gt 0 ] && depnote="DEPENDENCY NOT IN TREE"
  echo "   summary: $missing MISSING · $touched touched · $ok ok · $skipped skipped · $depnote"
  [ "$missing" -gt 0 ] && rc=1
  [ "$depbad" -gt 0 ] && rc=2
  SUMMARY_ROWS="$SUMMARY_ROWS
$(printf '%-8s %-14s %-11s %2s MISSING  %2s touched  %s' "$id" "$(status_of "$f" | cut -c1-14)" "$base" "$missing" "$touched" "$depnote")"
  return $rc
}

SUMMARY_ROWS=""
case "${1:-}" in
  "")
    sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 3;;
  all)
    QUIET=1; worst=0
    for f in $(find plan/tickets -name '*.md' | sort); do
      s=$(status_of "$f")
      case "$s" in open*|"in progress"*|blocked*) ;; *) continue;; esac
      check_ticket "$(id_of "$f")" "$f"; rc=$?
      [ "$rc" -gt "$worst" ] && worst=$rc
      echo
    done
    echo "== table"
    printf '%-8s %-14s %-11s %s\n' ID STATUS BASE "CITES / DEPS"
    printf '%s\n' "$SUMMARY_ROWS" | sed '/^$/d'
    exit $worst;;
  *)
    f=$(find_ticket "$1")
    [ -z "$f" ] && { echo "no ticket file for $1 under plan/tickets/" >&2; exit 3; }
    check_ticket "$1" "$f";;
esac
