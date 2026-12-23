/-
The build fails if any result below depends on anything except Lean's three standard axioms.
An unfinished proof (`sorry`) would show up here as `sorryAx`.
-/
import RaftLease

/-- info: 'RaftLease.RaftExec.theorem1' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.RaftExec.theorem1

/-- info: 'RaftLease.prop2' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop2

/-- info: 'RaftLease.raft_timer_rule' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.raft_timer_rule

/-- info: 'RaftLease.RaftExec.not_causally_stale' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.RaftExec.not_causally_stale

/-- info: 'RaftLease.expiry_not_le_read' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.expiry_not_le_read

/-- info: 'RaftLease.prop3_2' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop3_2

/-- info: 'RaftLease.exec_R3' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.exec_R3
