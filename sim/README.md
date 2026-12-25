# Raft in spacetime

An interactive way to learn Raft, and to see what changes as its assumptions change, up to special
relativity. It is a small Raft simulator in Rust with a viewer and a set of experiments. It was written by
Claude Code (Claude Opus 5.6) as part of an AI-driven study.

![A leader comes home from a fast trip and gives old answers](images/playground.png)

## Run it

You need [Rust](https://rustup.rs). From this folder:

```
cargo run --release                                                  # the viewer
cargo run --release --no-default-features --bin experiments          # about 25 s; writes results/
cargo test --release                                                 # about 50 s
```

If PowerShell cannot find `cargo`, use `& "$env:USERPROFILE\.cargo\bin\cargo.exe" run --release`.

## Playground

The viewer opens here. You see the computers themselves, in space, and the messages that travel between them.

- **Grab a computer and throw it.** The longer the arrow, the faster it flies, up to 95% of light speed.
- **Add computers.** Choose from 3 to 9. The size of the majority changes, so the scene starts again.
- **Slow down or speed up.** Use "Slower" and "Faster" below the picture, or the up and down keys: from 1/16 of the usual speed to 8 times.
- **Break things.** Crash a computer or switch off its radio, and watch the others notice.
- **Ride along.** Choose a computer under "Who is watching?". It then stands still, all others fly, and *their* clocks are the slow ones.

The ring around a computer is the time until it calls an election. Each heartbeat refills it. A green ring around the leader is its lease.
Numbered blocks are log entries: the number is the term, and a solid block is known to be committed.

| Scene | What it shows |
|---|---|
| Just Raft | One leader, and heartbeats that keep the others calm |
| The leader crashes | An election, and a computer that catches up |
| The leader flies away | Answers that are fresh for some observers and old for others |
| There and back again | The twin paradox: answers that are old for everyone |
| Satellites | Raft works while everyone circles at 30% of light speed |
| Everybody scatters | Messages take longer and longer, until nobody can win an election |

Positions, speeds, clocks and messages come from the simulator, and flying computers are shortened as relativity says. Only the size of the computers is invented, and their faces.
Two scenes, "The leader flies away" and "There and back again", use a random seed that was chosen for each number of computers so that the effect shows. With many other seeds it does not.
Every lesson below can also be watched this way: choose "Live" or "Diagram" next to its title.

## Lessons

| | Lesson | What it shows |
|---|---|---|
| 1 | A healthy cluster | Election, replication, commit |
| 2 | The leader crashes | Failover and catching up |
| 3 | Split votes | Why election timeouts are random |
| 4 | A server comes back | Why PreVote and sticky votes exist |
| 5 | Unchecked local reads | Stale reads from a leader that was replaced |
| 6 | ReadIndex | Safe reads without clocks, at the cost of a round trip |
| 7 | Leases | Safe reads without messages, at the cost of trusting clocks |
| 8 | A lease with bad clocks | What clock drift breaks, and the margin that fixes it |
| 9 | Light sets the pace | Elections fail when the timeout is shorter than the light round trip |
| 10 | The leader flies away | Reads that are stale for some observers only |
| 11 | The Doppler factor | The shorter lease that satisfies every observer |
| 12 | The twin paradox | A leader that turns back can serve reads that are stale for everyone, unless its lease also allows for its own time dilation |

![The leader flies away](images/flies-away.png)

In the diagram, time runs to the right. In lessons 9 to 12 light travels at 45 degrees. Every lesson can be changed on the right-hand side:
read method, lease rule, timeouts, message loss, clock error, speed, and crashes or cuts at the current time. The
observer's speed slider redraws the same events for someone who is moving.

Space plays and pauses, the left and right keys step by 10 ms, and the up and down keys change the speed. Hover over a message, a read or a log entry to see what it is.

## What is simulated

Leader election with the log check, log replication and repair, the rule that a leader commits only entries of its own
term by counting, PreVote, sticky votes, CheckQuorum, ReadIndex and lease reads, crashes with saved state,
message loss and cuts. Membership changes, snapshots and leadership transfer are not simulated.

Space has two dimensions; the lessons and experiments use one of them. With special relativity, messages travel at light speed plus a small processing delay, and clocks
measure proper time along each server's path. There is no gravity. A read is judged only by which events a signal could
connect, never by a global clock.

## Results and checks

[results/README.md](results/README.md) has the experiments, with charts and CSV files. One of them searches for the longest lease that causes no bad read and compares it
with the limits proved in the paper.

The tests work in three ways:

- **Random faults.** 1,500 scenarios for each of four configurations, checked for broken Raft invariants and wrong reads. A read counts as wrong if it is older than any write or any
  other read that had already been answered.
- **Schedules without slack.** Random schedules hide small excesses: they cannot tell a lease of T from a lease of T/k at low speeds. For lease rules, other tests therefore use a schedule in which a
  rival asks for votes all the time and writes as soon as it wins.
- **Planted faults.** Nine kinds of protocol fault, such as a quorum below a majority, forgotten votes or an acknowledgement from an old round, must each be noticed. We also changed the
  simulator's own code in 24 ways. The tests notice 23 of them; the last does not change what the simulated protocol does.

This work exposed an error in an earlier version of the simulator: the rejection of a message from an old term could be counted as an acknowledgement in the new term. It is fixed.

A simulation can find mistakes, but it cannot show that there are none. For the lease rule, see the
[Lean proofs](../proofs/README.md).
