# What is particular to Orca lives apart in the pet

**Decided by:** the owner.

**What:** all the `pet` app knows of Orca is in `pet/app/Orca/`, its texts and its script too, and its tests in
`pet/app/tests/Orca/`. The rest of the pet knows only `SessionHost` (`pet/app/Hosts.swift`), an app that hosts sessions:
it names them, says where each is, opens them, and adds its settings and help. A line of `pet/app/main.swift` registers
Orca where it is installed. Another such app would be another folder and another line.

**Why:** most people who use the pet have no Orca, and it must serve them as well. With no host registered the pet runs
none of its commands, reads none of its files, and its settings and help name none.

**How it holds:** `pet/tests/isolation.test.sh` fails when any other file of the pet's code names Orca, and
`pet/app/test.sh` builds the pet and passes its general tests without the hosts' folders.

**Value weighed:** simplicity, as one host alone needs no interface. Changeability wins: a boundary kept only by care
had already let Orca into the sessions, the places, the settings and the help.

**Rejected:** a second mod for Orca, since mods share no code ([shared-code](shared-code.md)) and the pet is one app.
