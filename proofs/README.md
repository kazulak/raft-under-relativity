# Lean proofs of the lease condition

Machine-checked versions of Theorem 1 and Propositions 2 and 3 of the [paper](../paper/main.pdf) (Section 7), in Lean 4.34.1 with
Mathlib. Written by Claude Code (Claude Opus 5.6) as part of an AI-driven study.

## Check them

Install [elan](https://github.com/leanprover/elan), then run in this folder:

```
lake exe cache get     # downloads prebuilt Mathlib, several GB
lake build
```

`lake build` fails if a proof is wrong or unfinished. `Audit.lean` also makes it fail if a result depends on anything except
Lean's three standard axioms.

## What is proved

| Paper | Lean | Statement |
|---|---|---|
| Theorem 1 | `RaftExec.theorem1` | If every lease read is in the causal past of the expiry of each voter's timer in its quorum, the history is R3-linearizable: one order serves all observers. Holds for any partial order of events, so also in curved spacetime. |
| Proposition 2 | `prop2` | In flat spacetime of any dimension, the timer rule T' ≤ (1−ρ)/(1+ρ) · T/k gives that condition. Voters may accelerate. |
| Both together | `raft_timer_rule` | Raft with that timer rule is R3-linearizable. |
| Proposition 3 (1) | `expiry_not_le_read`, `RaftExec.not_causally_stale` | With T' ≤ T and ideal clocks, no read misses a write whose completion could have been signalled to it. |
| Proposition 3 (2) | `prop3_2` | For every speed 0 < β < 1 and every lease longer than T/k, some execution is not R2-linearizable. |

## What is assumed

Lean checks that the conclusions follow from the definitions. It cannot check that the definitions describe Raft. A reviewer should read these first:

- **`RaftExec` in `RaftLease/Raft.lean`.** Its fields are the assumptions H1 to H3. They include standard Raft results, such as Leader Completeness
  and election by a majority, which are *assumed* here and not derived from the protocol's code.
- **`R2`, `R3` and `Linearizes` in `RaftLease/History.lean`.** These restate the definitions of Aeini and Golab.
- **`Mink`, `Path` and `properTime` in `RaftLease/Minkowski.lean`.** Proper time is defined by the usual integral. Proposition 2 is stated in the
  leader's rest frame.
- **`exec` in `RaftLease/Counterexample.lean`.** The counterexample idealises: servers at the same place exchange messages with no delay. Its other use is to show that the
  assumptions do not contradict each other (`exec_R3`).

No person has reviewed the definitions. Nothing here covers accelerating leaders, gravity, membership changes or leadership transfer.
