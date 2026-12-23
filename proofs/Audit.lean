/-
The build fails if any result below depends on anything except Lean's three standard axioms.
An unfinished proof (`sorry`) would show up here as `sorryAx`.
-/
import RaftLease

/-- info: 'RaftLease.LogExec.gate_R3' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.LogExec.gate_R3

/-- info: 'RaftLease.LogExec.weakGate_causalLin' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.LogExec.weakGate_causalLin

/-- info: 'RaftLease.Voters.theorem1' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.Voters.theorem1

/-- info: 'RaftLease.Voters.theorem1_weak' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.Voters.theorem1_weak

/-- info: 'RaftLease.condition_tight' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.condition_tight

/-- info: 'RaftLease.exec_R3' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.exec_R3

/-- info: 'RaftLease.prop2' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop2

/-- info: 'RaftLease.prop3_1' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop3_1

/-- info: 'RaftLease.raft_timer_rule' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.raft_timer_rule

/-- info: 'RaftLease.raft_timer_rule_weak' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.raft_timer_rule_weak

/-- info: 'RaftLease.commit_gated_timer_rule' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.commit_gated_timer_rule

/-- info: 'RaftLease.prop3_2' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop3_2

/-- info: 'RaftLease.prop3_3' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop3_3

/-- info: 'RaftLease.k_comp' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.k_comp

/-- info: 'RaftLease.Voters.theorem1_majority' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.Voters.theorem1_majority

/-- info: 'RaftLease.Voters.two_servers' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.Voters.two_servers

/-- info: 'RaftLease.prop3_2_drift' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop3_2_drift

/-- info: 'RaftLease.prop3_3_drift' depends on axioms: [propext, Classical.choice, Quot.sound] -/
#guard_msgs in #print axioms RaftLease.prop3_3_drift
