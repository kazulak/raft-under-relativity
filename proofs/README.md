# Lean proofs of the lease condition

Machine-checked versions of Theorem 1 and Propositions 2 and 3 of the [paper](../paper/main.pdf) (Appendix A), in Lean 4.34.1 with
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
| Theorem 1 | `Voters.theorem1` | If every lease read is in the causal past of the expiry of each voter's timer in its quorum, the history is R3-linearizable: one order serves all observers. Lease reads and ReadIndex reads may be mixed. Holds for any partial order of events, so also in curved spacetime. |
| The gate | `LogExec.gate_R3` | The same conclusion for any mechanism that puts every read in the causal past of everything a later leader does after it has committed in its own term. |
| Condition (1), three servers and a quorum of two | `condition_tight` | It cannot be weakened: for any events that violate it, some execution of this kind meets all assumptions and is not R2-linearizable. |
| A weaker condition in general | `Voters.theorem1_majority`, `Voters.two_servers` | It is enough that every majority contains the serving leader or a voter that satisfies the condition. With two servers no condition is needed. |
| Proposition 2 | `prop2` | The timer rule T' ≤ (1−ρ)/(1+ρ) · N_L/N_V · T/(k(β_L) k(β_V)) gives condition (1). Leader and voters may accelerate; static gravity enters through the bounds N_L and N_V. |
| Theorem 1 with Proposition 2 | `raft_timer_rule` | Raft with that timer rule is R3-linearizable. |
| The same for leases that bind the new leader | `commit_gated_timer_rule` | The rule also suffices if a new leader waits before it commits, as in LeaseGuard with local timers. |
| Proposition 3 (1) | `prop3_1`, `raft_timer_rule_weak` | With the milder rule T' ≤ (1−ρ)/(1+ρ) · N_L/N_V · T√(1−β_L²), one order agrees with everything a signal could reveal, for reads and writes. |
| Proposition 3 (2) | `prop3_2`, `prop3_2_drift` | In flat spacetime, for all speeds below 1, all clock errors ρ below 1 and every lease longer than the limit in Proposition 2, some execution with three servers is not R2-linearizable. |
| Proposition 3 (3) | `prop3_3`, `prop3_3_drift` | In flat spacetime, if the leader may fly out and back, then for every lease longer than the limit in Proposition 3 (1) some read is stale for every observer. |

## What is assumed

Lean checks that the conclusions follow from the definitions. It cannot check that the definitions describe Raft. A reviewer should read these first:

- **`LogExec` in `RaftLease/Raft.lean`.** Its fields are the assumptions H1 and H2. They include standard Raft results, such as Leader Completeness,
  which are *assumed* here and not derived from the protocol's code. `client_inj` says that no client operation is logged twice, so retried commands must be filtered.
- **`Voters` in the same file.** H3: elections by a majority, and voters that wait. Raft's rule about votes after an acknowledgement is standard. That a restart does not
  shorten the wait is an extra requirement, which we did not find in the Raft thesis.
- **`R2`, `R3`, `Linearizes` and `CausalLin` in `RaftLease/History.lean`.** The first three restate the definitions of Aeini and Golab for finite histories. `CausalLin` appears to be their weakest condition, R0, but we could not compare it with the original text, which was read in September and not available in December.
- **`Ev`, `Path`, `properTime` and `Timed` in `RaftLease/Spacetime.lean`.** An event is a time and a point of a metric space whose distance is the travel time of light, and one event precedes another if the distance is at most the time between them. This describes flat
  spacetime in an inertial frame, and static spacetimes in which the fastest signal exists; the paper's proof does not need that. It is not a Lorentzian manifold: speeds, clock rates and path lengths are linked by the inequalities in `Path`. The coordinates
  `φ` of `raft_timer_rule` only have to preserve the causal order, so they also allow a change of units; the path bounds must hold in the coordinates chosen.
- **`exec` in `RaftLease/Counterexample.lean`.** The counterexamples are lists of events at leaders and voters. Servers at the same place exchange messages with no delay, and the log of each
  server is not modelled. With an early read the same construction meets every assumption, so the assumptions do not contradict each other (`exec_R3`).

No person has reviewed the definitions. Nothing here covers spacetimes that are not static, membership changes, leadership transfer, or LeaseGuard's inherited lease reads.
