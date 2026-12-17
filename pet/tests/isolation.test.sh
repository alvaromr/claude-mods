#!/bin/sh
# What is particular to Orca stays in its own folders, so the pet serves as well whoever has no Orca: no other
# file of the mod's code names it, but the lines of the two main.swift that register it and run its tests. That the
# pet builds and passes its tests without those folders is app/test.sh's to prove.
set -eu
cd "$(dirname "$0")/.."

named=$(grep -rniI orca app hooks tests \
	--exclude-dir=Orca --exclude=isolation.test.sh --exclude=mutants.json |
	grep -vE '^app/main\.swift:[0-9]+:hosts = Orca\.ifInstalled\(\)$' |
	grep -vE '^app/tests/main\.swift:[0-9]+:(hosts = \[Orca\(\)\]|orcaSuite\(\))$' || true)

if [ -n "$named" ]; then
	printf 'isolation: these name Orca outside app/Orca:\n%s\n' "$named" >&2
	exit 1
fi
echo 'isolation: nothing names Orca outside app/Orca'
