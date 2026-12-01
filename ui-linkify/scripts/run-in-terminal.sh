#!/bin/sh
# Runs a command an assistant message proposes with the terminal handed to it
# (the ▷ button): $1 is the person's shell, $2 the command, $3 the line shown
# before it and $4 the one shown after it. Claude Code clears the screen as it
# hands the terminal over and draws over it as soon as this exits, so the line
# before says what runs while the command prints nothing, and the wait for
# Enter after it keeps what it printed on screen until the person has read it.
# Exits with the command's status. Ctrl+C stops the command and not this, which
# goes on to the wait; there, Enter or a second Ctrl+C ends it. sh finishes a
# read before it runs a trap, so the wait reads in a subshell, where Ctrl+C has
# its default action again and ends it.
trap : INT
printf '%s\n\n' "$3"
"$1" -c "$2"
status=$?
printf '\n%s ' "$4"
(read -r _)
exit "$status"
