/-
Proposition 3 (2): an execution that satisfies every assumption in `RaftExec`, keeps the classical
lease rule, and is not R2-linearizable. It also shows that the assumptions are consistent.
Written by an AI agent (Claude Code); checked by Lean, not by a person.

Servers: 0 = leader of term 1, at rest at x = 0. 1 = voter, and 2 = leader of term 2, which move away
at speed β. The heartbeat reaches server 1 at the origin; server 2 misses it. At `expiry` server 1
votes for server 2, which commits a write. Delays between co-located servers are taken as zero.
-/
import RaftLease.Minkowski

namespace RaftLease
open Classical

/-- Where a voter that leaves the origin at speed `β` is after proper time `T`. -/
noncomputable def expiryAt (β T : ℝ) : Mink ℝ := ⟨T / √(1 - β ^ 2), β * (T / √(1 - β ^ 2))⟩

/-- A register that starts as `false`. The only write sets it to `true`. -/
def register : Machine Bool Unit Unit Bool where
  init := false
  step _ _ := true
  outL _ _ := true
  query s _ := s

/-- The read is served, invoked and answered at time `s` at the old leader. -/
noncomputable def badHistory (β T s : ℝ) : History (Mink ℝ) Unit Unit Bool where
  inv | .log _ => expiryAt β T
      | .read _ => ⟨s, 0⟩
  resp | .log _ => some (expiryAt β T)
       | .read _ => some ⟨s, 0⟩
  out | .log _ => true
      | .read _ => false

theorem origin_le_expiryAt {β T : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) (hT : 0 < T) :
    (⟨0, 0⟩ : Mink ℝ) ≤ expiryAt β T := by
  have hq : 0 ≤ T / √(1 - β ^ 2) := div_nonneg hT.le (Real.sqrt_nonneg _)
  simp only [Mink.le_def, expiryAt, sub_zero, Real.norm_eq_abs]
  rw [abs_of_nonneg (mul_nonneg h0 hq)]
  nlinarith

/-- The execution, for a read at any time `s ≥ 0`. -/
noncomputable def exec (β T s : ℝ) (h0 : 0 ≤ β) (h1 : β < 1) (hT : 0 < T) (hs : 0 ≤ s) :
    RaftExec (Mink ℝ) (Fin 3) Bool Unit Unit Bool where
  m := register
  h := badHistory β T s
  n := 2
  term i := i + 1
  client i := if i = 1 then some () else none
  OnLeader t e := (t = 1 ∧ 0 ≤ e.t ∧ e.x = 0) ∨ (t = 2 ∧ e = expiryAt β T)
  commit t _ := t
  VoteAt v t a := (t = 1 ∧ v ≠ 2 ∧ a = ⟨0, 0⟩) ∨ (t = 2 ∧ v ≠ 0 ∧ a = expiryAt β T)
  inv_le_resp := by rintro (_ | _) e h <;> simp [badHistory] at h ⊢ <;> exact h.le
  term_mono i j h _ := by omega
  client_inj i j l _ _ h1 h2 := by
    split_ifs at h1 h2; omega
  commit_le := by rintro t K (⟨rfl, _⟩ | ⟨rfl, _⟩) <;> omega
  leader_worldline := by
    rintro t a b (⟨rfl, ha, hax⟩ | ⟨rfl, rfl⟩) (⟨h, hb, hbx⟩ | ⟨h, rfl⟩)
    · rcases le_total a.t b.t with h | h
      · exact Or.inl (by simp [Mink.le_def, hax, hbx, h])
      · exact Or.inr (by simp [Mink.le_def, hax, hbx, h])
    · omega
    · omega
    · exact Or.inl le_rfl
  commit_mono _ _ _ _ _ _ := le_rfl
  entry_after_inv := by
    rintro t K i l (⟨rfl, _⟩ | ⟨rfl, rfl⟩) hi hl
    · split_ifs at hl; omega
    · exact le_rfl
  log_resp := by
    rintro l e he
    simp only [badHistory, Option.some.injEq] at he
    exact ⟨1, by omega, by simp, by simp [badHistory, register], 2, expiryAt β T,
      Or.inr ⟨rfl, rfl⟩, by omega, he.le⟩
  leader_completeness := by
    rintro s t K i j _ hi hst hj ht; omega
  election := by
    rintro t e (⟨rfl, ht, hx⟩ | ⟨rfl, rfl⟩)
    · refine ⟨{0, 1}, by simp, fun v hv => ⟨⟨0, 0⟩, Or.inl ⟨rfl, ?_, rfl⟩, ?_⟩⟩
      · rintro rfl; simp at hv
      · simp [Mink.le_def, hx, ht]
    · refine ⟨{1, 2}, by simp, fun v hv => ⟨_, Or.inr ⟨rfl, ?_, rfl⟩, le_rfl⟩⟩
      rintro rfl; simp at hv
  rterm _ := 1
  served _ := ⟨s, 0⟩
  ldr _ := 0
  quorum _ := {0, 1}
  served_on _ := Or.inl ⟨rfl, hs, rfl⟩
  inv_served _ := le_rfl
  served_resp := by
    rintro r e he
    simp only [badHistory, Option.some.injEq] at he
    exact he.le
  own_term _ := ⟨0, by omega, rfl⟩
  no_later_term := by intro r j hj; omega
  read_out _ := by simp [badHistory, register, prefixState]
  quorum_majority _ := by simp
  leader_vote := by
    rintro r t a (⟨rfl, _⟩ | ⟨rfl, h, _⟩) ht
    · omega
    · exact absurd rfl h
  ack _ _ := ⟨0, 0⟩
  expiry _ _ := expiryAt β T
  vote_after_ack := by
    rintro r v t a _ _ (⟨rfl, _⟩ | ⟨rfl, _, rfl⟩) ht
    · omega
    · exact origin_le_expiryAt h0 h1 hT
  withhold := by
    rintro r v t a _ _ (⟨rfl, _⟩ | ⟨rfl, _, rfl⟩) ht _
    · omega
    · exact le_rfl

/-- The voter's path obeys the speed bound and its own clock measures exactly `T`. -/
theorem voter_path {β T : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) (hT : 0 < T) :
    Path β (⟨0, 0⟩ : Mink ℝ) (expiryAt β T) (fun _ => β) ∧
      properTime (⟨0, 0⟩ : Mink ℝ) (expiryAt β T) (fun _ => β) = T := by
  have hq : 0 < √(1 - β ^ 2) := Real.sqrt_pos.2 (by nlinarith)
  refine ⟨⟨(div_pos hT hq).le, intervalIntegrable_const, fun t _ => ?_, ?_⟩, ?_⟩
  · simp [abs_of_nonneg h0]
  · simp [expiryAt, mul_comm]
  · simp only [properTime, expiryAt, Real.norm_eq_abs, sq_abs, intervalIntegral.integral_const,
      sub_zero, smul_eq_mul]
    exact div_mul_cancel₀ T hq.ne'

theorem read_le_expiry_iff {β T s : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) (hT : 0 < T) :
    (⟨s, 0⟩ : Mink ℝ) ≤ expiryAt β T ↔ s ≤ T / k β := by
  have hq : 0 < √(1 - β ^ 2) := Real.sqrt_pos.2 (by nlinarith)
  have hk := k_pos h0 h1
  have key : k β * (1 - β) = √(1 - β ^ 2) := by
    have h2 : 0 < 1 - β := by linarith
    rw [k, show (1 : ℝ) - β ^ 2 = (1 + β) / (1 - β) * (1 - β) ^ 2 by field_simp; ring,
      Real.sqrt_mul' _ (sq_nonneg _), Real.sqrt_sq h2.le]
  have e : T / √(1 - β ^ 2) - β * (T / √(1 - β ^ 2)) = T / k β := by
    rw [← key]
    have h2 : (1 : ℝ) - β ≠ 0 := by linarith
    field_simp
  have hx : 0 ≤ β * (T / √(1 - β ^ 2)) := mul_nonneg h0 (div_pos hT hq).le
  simp only [Mink.le_def, expiryAt, sub_zero, Real.norm_eq_abs, abs_of_nonneg hx]
  rw [← e]
  constructor <;> intro h <;> linarith

/-- A read after `T / k` in this execution breaks linearizability for some observer. -/
theorem exec_not_R2 {β T s : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) (hT : 0 < T) (hs : 0 ≤ s)
    (hlate : T / k β < s) :
    ¬ R2 (exec β T s h0 h1 hT hs).m (exec β T s h0 h1 hT hs).h := by
  intro H
  have hnot : ¬ (⟨s, 0⟩ : Mink ℝ) ≤ expiryAt β T := by
    rw [read_le_expiry_iff h0 h1 hT]; exact hlate.not_ge
  obtain ⟨T0, hT0, hord⟩ := exists_refines_before hnot
  obtain ⟨S, hnd, hall, hleg, hrt⟩ := H T0 hT0
  have hr : (Op.read () : Op Unit Unit) ∈ S := hall _ rfl
  have hsub : [Op.log (), Op.read ()].Sublist S :=
    hrt (.log ()) (.read ()) (expiryAt β T) rfl hr hord (fun h => hnot h.ge)
  have hlen : S.length ≤ 2 := by
    have hS : S ⊆ [Op.log (), Op.read ()] := by rintro (_ | _) _ <;> simp
    exact (hnd.subperm hS).length_le
  have hS : [Op.log (), Op.read ()] = S := hsub.eq_of_length_le hlen
  subst hS
  have := hleg.2.1 rfl
  simp [exec, badHistory, register] at this

/-- **Proposition 3 (2).** For every `β` in (0, 1) and every lease `T'` with `T/k < T'`, there is an
execution in which the voter waits for its full timeout `T`, the read is served within the lease,
and the history is not R2-linearizable. This includes the classical rule `T' = T`. -/
theorem prop3_2 {β T T' : ℝ} (h0 : 0 < β) (h1 : β < 1) (hT : 0 < T) (hT' : T / k β < T') :
    ∃ (Y : RaftExec (Mink ℝ) (Fin 3) Bool Unit Unit Bool) (s : ℝ),
      0 ≤ s ∧ s < T' ∧ Y.served () = ⟨s, 0⟩ ∧
      (∀ w ∈ Y.quorum (), w ≠ Y.ldr () → Y.ack () w = ⟨0, 0⟩ ∧
        Path β (Y.ack () w) (Y.expiry () w) (fun _ => β) ∧
        properTime (Y.ack () w) (Y.expiry () w) (fun _ => β) = T) ∧
      ¬ R2 Y.m Y.h := by
  have hk := k_pos h0.le h1
  have hs : 0 ≤ (T / k β + T') / 2 := by have := div_pos hT hk; linarith
  refine ⟨exec β T ((T / k β + T') / 2) h0.le h1 hT hs, _, hs, by linarith, rfl,
    fun w _ _ => ⟨rfl, voter_path h0.le h1 hT⟩, exec_not_R2 h0.le h1 hT hs (by linarith)⟩

/-- The same execution is safe up to `T / k`, so the assumptions of `theorem1` can be met. -/
theorem exec_R3 {β T s : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) (hT : 0 < T) (hs : 0 ≤ s)
    (hearly : s ≤ T / k β) :
    R3 (exec β T s h0 h1 hT hs).m (exec β T s h0 h1 hT hs).h :=
  (exec β T s h0 h1 hT hs).theorem1 fun _ _ _ _ => (read_le_expiry_iff h0 h1 hT).2 hearly

end RaftLease
