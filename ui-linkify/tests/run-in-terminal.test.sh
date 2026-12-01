#!/bin/sh
# The tests of scripts/run-in-terminal.sh, which runs its commands in real
# shells, fed the person's Enter on standard input.
set -eu

script=$(cd "$(dirname "$0")/../scripts" && pwd)/run-in-terminal.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

failures=0
expect() { # expect <got> <wanted> <what>
	if [ "$1" != "$2" ]; then
		failures=$((failures + 1))
		echo "  $3: got '$1', wanted '$2'"
	fi
}

# Waits, a few seconds at most, for <file> to hold <text>.
wait_for() { # wait_for <text> <file>
	tries=0
	until grep -q "$1" "$2" || [ "$tries" -ge 50 ]; do
		tries=$((tries + 1))
		sleep 0.1
	done
}

status=0
printf '\n' | sh "$script" /bin/sh 'echo out; echo err >&2; exit 3' 'before' 'after' >"$tmp/run" 2>&1 || status=$?
expect "$(cat "$tmp/run")" "$(printf 'before\n\nout\nerr\n\nafter ')" \
	"the line before, what the command prints on both streams, then the line after"
expect "$status" 3 "it exits with the command's status"

printf '#!/bin/sh\necho "the shell got $*"\n' >"$tmp/shell"
chmod +x "$tmp/shell"
expect "$(printf '\n' | sh "$script" "$tmp/shell" 'echo hi' 'before' 'after' | sed -n 3p)" "the shell got -c echo hi" \
	"the command runs in the shell it is given"

expect "$(printf '\nleft\n' | { sh "$script" /bin/sh true 'before' 'after' >/dev/null && cat; })" left \
	"it waits for one line, the person's Enter, and reads no more"

status=0
sh "$script" /bin/sh 'exit 4' 'before' 'after' </dev/null >/dev/null || status=$?
expect "$status" 4 "with no input left, it ends after the command, with its status"

# Ctrl+C reaches the whole group the terminal is handed to: it stops the command
# and leaves the wait, so what the command printed stays until Enter.
mkfifo "$tmp/enter"
set -m
sh "$script" /bin/sh 'echo started; sleep 5; echo never' 'before' 'after' <"$tmp/enter" >"$tmp/stopped" 2>&1 &
group=$!
set +m
exec 3>"$tmp/enter"
wait_for started "$tmp/stopped"
kill -INT -- "-$group"
wait_for after "$tmp/stopped"
expect "$(kill -0 "$group" 2>/dev/null && echo waiting)" waiting "after Ctrl+C it still waits for Enter"
echo >&3
status=0
wait "$group" || status=$?
exec 3>&-
expect "$(cat "$tmp/stopped")" "$(printf 'before\n\nstarted\n\nafter ')" \
	"Ctrl+C stops the command, and the line after still shows"
expect "$status" 130 "a command Ctrl+C stopped exits as one SIGINT ended"

# At the wait, Ctrl+C ends it as Enter does, with the command's status.
mkfifo "$tmp/leave"
set -m
sh "$script" /bin/sh 'echo done; exit 5' 'before' 'after' <"$tmp/leave" >"$tmp/left" 2>&1 &
group=$!
set +m
exec 3>"$tmp/leave"
wait_for after "$tmp/left"
kill -INT -- "-$group"
tries=0
while kill -0 "$group" 2>/dev/null && [ "$tries" -lt 50 ]; do
	tries=$((tries + 1))
	sleep 0.1
done
expect "$(kill -0 "$group" 2>/dev/null && echo waiting)" "" "Ctrl+C at the wait ends it"
# Closing the input ends a wait that Ctrl+C did not.
exec 3>&-
status=0
wait "$group" || status=$?
expect "$status" 5 "left with Ctrl+C, it exits with the command's status"

if [ "$failures" -eq 0 ]; then echo "run-in-terminal: all passed"; else echo "run-in-terminal: $failures failed"; fi
[ "$failures" -eq 0 ]
