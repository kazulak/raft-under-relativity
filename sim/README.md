# Raft in spacetime

An interactive way to learn Raft, and to see what changes as its assumptions change, up to special
relativity. It is a small Raft simulator in Rust with a viewer and a set of experiments. It was written by
Claude Code (Claude Opus 5.6) as part of an AI-driven study.

![The leader flies away](images/flies-away.png)

## Run it

You need [Rust](https://rustup.rs). From this folder:

```
cargo run --release                                                  # the viewer
cargo run --release --no-default-features --bin experiments          # about 30 s; writes results/
cargo test --release --no-default-features --test safety             # about 15 s
```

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
| 12 | The twin paradox | A leader that turns back can serve reads that are stale for everyone |

Time runs to the right. In lessons 9 to 12 light travels at 45 degrees. Every lesson can be changed on the right-hand side:
read method, lease rule, timeouts, message loss, clock error, speed, and crashes or cuts at the current time. The
observer's speed slider redraws the same events for someone who is moving.

Space plays and pauses, and the arrow keys step by 10 ms. Hover over a message, a read or a log entry to see what it is.

## What is simulated

Leader election with the log check, log replication and repair, the rule that a leader commits only entries of its own
term by counting, PreVote, sticky votes, CheckQuorum, ReadIndex and lease reads, crashes with saved state,
message loss and cuts. Membership changes, snapshots and leadership transfer are not simulated.

Space has one dimension. With special relativity, messages travel at light speed plus a small processing delay, and clocks
measure proper time along each server's path. There is no gravity. A read is judged only by which events a signal could
connect, never by a global clock.

## Results and checks

[results/README.md](results/README.md) has the experiments, with charts and CSV files. The tests run 1,500 random fault scenarios for each of
four configurations and look for broken Raft invariants and wrong reads. They also plant faults (a quorum below a majority, unchecked reads, a lease
without sticky votes, a lease without the Doppler factor) and fail if those go unnoticed.

A simulation can find mistakes, but it cannot show that there are none. For the lease rule, see the
[Lean proofs](../proofs/README.md).
