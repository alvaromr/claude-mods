#!/bin/sh
# Runs the launcher's tests, then builds the pet's own tests with its sources
# and runs them in a home of their own, so they read the sessions and
# transcripts they write and none of yours. Then the same without the hosts,
# the folders beside this file that each hold what is particular to one app:
# the pet must build and pass its tests with none of them.
set -eu

src=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

sh "$src/tests/launch.test.sh"

# The pet compiles with whatever Swift its user has, so the tests say which.
swiftc --version 2>&1 | head -1

# The pet's own Swift files but its main.swift, which starts the app; the tests have their own.
set --
for file in "$src"/*.swift; do
	[ "${file##*/}" = main.swift ] || set -- "$@" "$file"
done

# The tests run with none of this shell's environment but what they need: a host
# tells where a session lives by its process's, and would find the tests' own.
run() { # run <built tests>
	env -i HOME="$HOME" PATH="$PATH" TMPDIR="${TMPDIR:-/tmp}" CFFIXED_USER_HOME="$tmp/home" "$1"
	rm -rf "${tmp:?}/home"
}

# Each file of the hosts' and the tests' folders is one directory down, or two for a host's tests.
swiftc -o "$tmp/tests" "$@" "$src"/*/*.swift "$src"/tests/*/*.swift
run "$tmp/tests"

# The lines of a main.swift that name no host, by the hosts' folders, which are their names.
names=$(for dir in "$src"/*/; do basename "$dir"; done | grep -vx tests | paste -sd '|' -)
hostless() { grep -viE "$names" "$1"; }

echo 'without any host:'
mkdir "$tmp/app" "$tmp/bare"
hostless "$src/main.swift" >"$tmp/app/main.swift"
swiftc -typecheck "$@" "$tmp/app/main.swift"
hostless "$src/tests/main.swift" >"$tmp/bare/main.swift"
for file in "$src"/tests/*.swift; do
	[ "${file##*/}" = main.swift ] || set -- "$@" "$file"
done
swiftc -o "$tmp/hostless" "$@" "$tmp/bare/main.swift"
run "$tmp/hostless"
