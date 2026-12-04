#!/bin/sh
# Runs TLC on the models of this folder and says, for each, whether it did what it must.
#
#   TLA2TOOLS=/path/to/tla2tools.jar sh spec/tlc.sh <what>...
#
# <what> is a config relative to spec/ (Session.cfg, broken/Transfer_SanityGift.cfg), or one of
# `pass` (every config that must pass), `broken` (every config of broken/, which must each report
# the violation of the invariant its first line names), `all`. The module is the part of the config name before the first `_` or `.`.
#
# Environment: TLA2TOOLS (required), JAVA (default `java`), TLC_WORKERS (default `auto`),
# TLC_JAVA_OPTS (default `-XX:+UseParallelGC`; add `-Xmx4g` on a machine shared with other jobs),
# TLC_OUT (default `.scratch/tlc` at the root of the repository: the full output of each run and
# TLC's state folders, both kept out of git), TLC_LIMIT (seconds; a model still running then is
# stopped and reported `unfinished` with the distinct states of its last progress line, which
# fails it; default: no limit).
#
# A line of progress is printed every 20 s. The last line of each model is
# `<config> | <verdict> | <distinct states> | <depth or trace> | <time>`, and the script exits
# with 1 when a model did not do what it must.
spec=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$spec/.." && pwd)
out=${TLC_OUT:-$root/.scratch/tlc}
java=${JAVA:-java}
workers=${TLC_WORKERS:-auto}
opts=${TLC_JAVA_OPTS:--XX:+UseParallelGC}
limit=${TLC_LIMIT:-}
if [ -z "$TLA2TOOLS" ]; then
    echo "tlc.sh: set TLA2TOOLS to the path of tla2tools.jar" >&2
    exit 2
fi
mkdir -p "$out"
cd "$spec" || exit 2

# The invariant a config of broken/ must break: the one its first line names ("TLC must report
# that <name> is violated"), or, for a sanity check ("must FAIL"), the one invariant it lists.
# Empty when the config names none, which fails it: any other violation, a deadlock or a broken
# TypeOK would otherwise pass for the bug the variant is there to show.
expected_of() {
    named=$(head -1 "$1" | sed -nE 's/.*report that ([A-Za-z]+) is violated.*/\1/p')
    if [ -z "$named" ] && head -1 "$1" | grep -q "must FAIL"; then
        named=$(awk '/^INVARIANTS?/ { if (NF > 1) print $2; else { getline; print $1 }; exit }' "$1")
    fi
    echo "$named"
}

run_one() {
    cfg=$1
    base=$(basename "$cfg" .cfg)
    module=${base%%_*}
    name=$(echo "$cfg" | tr '/.' '__')
    log="$out/$name.out"
    rm -rf "$out/$name.states"
    "$java" $opts -cp "$TLA2TOOLS" tlc2.TLC -workers "$workers" -metadir "$out/$name.states" \
        -config "$cfg" "$module" > "$log" 2>&1 &
    pid=$!
    start=$(date +%s)
    stopped=""
    while kill -0 $pid 2>/dev/null; do
        sleep 5
        now=$(( $(date +%s) - start ))
        if [ -n "$limit" ] && [ "$now" -ge "$limit" ] && kill -0 $pid 2>/dev/null; then
            kill $pid
            stopped="$now s"
        elif [ $(( now % 20 )) -lt 5 ] && kill -0 $pid 2>/dev/null; then
            echo "  $cfg: $now s, $(grep -c '^Progress' "$log") progress lines"
        fi
    done
    wait $pid
    if [ -n "$stopped" ]; then
        states=$(grep -E "^Progress" "$log" | tail -1 | sed -E 's/.*, ([0-9][0-9,.]*) distinct states found.*/\1/; s/[^0-9]//g')
        depth=$(grep -E "^Progress\(" "$log" | tail -1 | sed -E 's/^Progress\(([0-9]+)\).*/\1/')
        echo "$cfg | unfinished, stopped at the limit | ${states:-?} | depth ${depth:-?} so far | $stopped"
        return 1
    fi
    states=$(grep -E "distinct states found" "$log" | tail -1 | sed -E 's/.*generated[^0-9]*([0-9][^ ]*) distinct.*/\1/; s/[^0-9]//g')
    took=$(grep -E "^Finished in" "$log" | sed -E 's/Finished in (.*) at \(.*/\1/')
    violated=$(grep -E "is violated|Deadlock reached|Temporal properties were violated" "$log" | head -1 \
        | sed -E 's/Error: //; s/Invariant ([A-Za-z]+) is violated.*/\1/; s/Action property ([A-Za-z]+) is violated.*/\1/')
    if grep -q "No error has been found" "$log"; then
        verdict=pass
        extra="depth $(grep -E 'depth of the complete state graph' "$log" | sed -E 's/[^0-9]//g')"
    elif [ -n "$violated" ]; then
        verdict="violates $violated"
        case "$cfg" in
            broken/*)
                expected=$(expected_of "$cfg")
                [ "$violated" = "$expected" ] || verdict="$verdict, not ${expected:-the invariant its first line must name}"
                ;;
        esac
        extra="trace $(grep -c '^State [0-9]*:' "$log")"
    else
        verdict="ERROR (see $log)"
        extra="-"
    fi
    echo "$cfg | $verdict | ${states:-?} | $extra | ${took:-?}"
    case "$cfg" in
        broken/*) [ -n "$violated" ] && [ "$violated" = "$(expected_of "$cfg")" ] ;;
        *) [ "$verdict" = pass ] ;;
    esac
}

failed=0
for what in "$@"; do
    case "$what" in
        pass) list=$(ls *.cfg) ;;
        broken) list=$(ls broken/*.cfg) ;;
        all) list="$(ls *.cfg) $(ls broken/*.cfg)" ;;
        *) list=$what ;;
    esac
    for cfg in $list; do
        run_one "$cfg" || failed=1
    done
done
if [ $failed -ne 0 ]; then
    echo "tlc.sh: at least one model did not do what it must"
fi
exit $failed
