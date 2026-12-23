/-
Proposition 3 (2) and (3): executions that satisfy every assumption and break the guarantee as soon
as the timer rule is exceeded. The same execution also shows that the assumptions are consistent.
Written by an AI agent (Claude Code); checked by Lean, not by a person.

Servers: 0 = leader of term 1, 1 = voter, 2 = leader of term 2, which travels with server 1. All
three are at event `O` when server 1 acknowledges server 0's heartbeat; server 2 misses it. The read
is served at `D`. Server 1's timer expires at `C`, where it votes for server 2 (whose own timer has
expired too), which commits a write. Delays between servers at the same place are taken as zero.
The execution is abstract: `O`, `C` and `D` can be any events with `O ≤ C` and `O ≤ D`.
-/
import RaftLease.Spacetime

namespace RaftLease
open Classical MeasureTheory

/-- A register that starts as `false`. The only write sets it to `true`. -/
def register : Machine Bool Unit Unit Bool where
  init := false
  step _ _ := true
  outL _ _ := true
  query s _ := s

section Abstract
variable {E : Type*} [PartialOrder E] {O C D : E}

/-- The write happens at `C`; the read happens at `D` and returns the initial value. -/
def badHistory (C D : E) : History E Unit Unit Bool where
  inv | .log _ => C
      | .read _ => D
  resp | .log _ => some C
       | .read _ => some D
  out | .log _ => true
      | .read _ => false

/-- The log: one no-op of term 1 and the write in term 2. -/
def exec (O C D : E) (hD : O ≤ D) : LogExec E Bool Unit Unit Bool where
  m := register
  h := badHistory C D
  n := 2
  term i := i + 1
  client i := if i = 1 then some () else none
  OnLeader t e := (t = 1 ∧ (e = O ∨ e = D)) ∨ (t = 2 ∧ e = C)
  commit t _ := t
  inv_le_resp := by rintro (_ | _) e h <;> simp [badHistory] at h ⊢ <;> exact h.le
  term_mono i j h _ := by omega
  client_inj i j l _ _ h1 h2 := by
    split_ifs at h1 h2; omega
  commit_le := by rintro t K (⟨rfl, _⟩ | ⟨rfl, _⟩) <;> omega
  leader_worldline := by
    rintro t a b (⟨rfl, rfl | rfl⟩ | ⟨rfl, rfl⟩) (⟨h, rfl | rfl⟩ | ⟨h, rfl⟩) <;>
      first | omega | exact Or.inl le_rfl | exact Or.inl hD | exact Or.inr hD
  commit_mono _ _ _ _ _ _ := le_rfl
  entry_after_inv := by
    rintro t K i l (⟨rfl, _⟩ | ⟨rfl, rfl⟩) hi hl
    · split_ifs at hl; omega
    · exact le_rfl
  log_resp := by
    rintro l e he
    simp only [badHistory, Option.some.injEq] at he
    exact ⟨1, by omega, by simp, by simp [badHistory, register], 2, C,
      Or.inr ⟨rfl, rfl⟩, by omega, ⟨1, by omega, rfl⟩, he.le⟩
  leader_completeness := by
    rintro s t K i j _ hi hst hj ht; omega
  rterm _ := 1
  check _ := D
  query _ := D
  seen _ := 1
  check_on _ := Or.inl ⟨rfl, Or.inr rfl⟩
  query_on _ := Or.inl ⟨rfl, Or.inr rfl⟩
  inv_check _ := le_rfl
  check_query _ := le_rfl
  query_resp := by
    rintro r e he
    simp only [badHistory, Option.some.injEq] at he
    exact he.le
  own_term _ := ⟨0, by omega, rfl⟩
  no_later_term := by intro r j hj; omega
  seen_ge _ := le_rfl
  seen_le _ := le_rfl
  read_out _ := by simp [badHistory, register, prefixState]

/-- The votes. Server 1 withholds its vote from `O` until its timer expires at `C`. -/
def execVoters (O C D : E) (hC : O ≤ C) (hD : O ≤ D) :
    Voters (Srv := Fin 3) (exec O C D hD) where
  VoteAt v t a := (t = 1 ∧ v ≠ 2 ∧ a = O) ∨ (t = 2 ∧ v ≠ 0 ∧ a = C)
  election := by
    rintro t e (⟨rfl, h⟩ | ⟨rfl, rfl⟩)
    · refine ⟨{0, 1}, by simp, fun v hv => ⟨O, Or.inl ⟨rfl, ?_, rfl⟩, ?_⟩⟩
      · rintro rfl; simp at hv
      · rcases h with rfl | rfl
        · exact le_rfl
        · exact hD
    · refine ⟨{1, 2}, by simp, fun v hv => ⟨_, Or.inr ⟨rfl, ?_, rfl⟩, le_rfl⟩⟩
      rintro rfl; simp at hv
  ldr _ := 0
  quorum _ := {0, 1}
  quorum_majority _ := by simp
  leader_vote := by
    rintro r t a (⟨rfl, _⟩ | ⟨rfl, h, _⟩) ht
    · exact absurd ht (lt_irrefl _)
    · exact absurd rfl h
  ack _ _ := O
  vote_after_ack := by
    rintro r v t a _ _ (⟨rfl, _⟩ | ⟨rfl, _, rfl⟩) ht
    · exact absurd ht (lt_irrefl _)
    · exact hC
  Lease _ := True
  expiry _ _ := C
  withhold := by
    rintro r _ v t a _ _ (⟨rfl, _⟩ | ⟨rfl, _, rfl⟩) ht _
    · exact absurd ht (lt_irrefl _)
    · exact le_rfl

/-- In a legal order of this history the read cannot come after the write. -/
theorem no_order {hD : O ≤ D} {S : List (Op Unit Unit)} (hnd : S.Nodup)
    (hleg : (exec O C D hD).m.Legal (exec O C D hD).h (exec O C D hD).m.init S) :
    ¬ [Op.log (), Op.read ()].Sublist S := by
  intro hsub
  have hlen : S.length ≤ 2 := by
    have hS : S ⊆ [Op.log (), Op.read ()] := by rintro (_ | _) _ <;> simp
    exact (hnd.subperm hS).length_le
  have hS : [Op.log (), Op.read ()] = S := hsub.eq_of_length_le hlen
  subst hS
  have := hleg.2.1 rfl
  simp [exec, badHistory, register] at this

/-- If the read is not in the causal past of the expiry, some observer sees a stale read. -/
theorem exec_not_R2 (hD : O ≤ D) (hlate : ¬ D ≤ C) : ¬ R2 (exec O C D hD).m (exec O C D hD).h := by
  intro H
  obtain ⟨T, hT, hord⟩ := exists_refines_before hlate
  obtain ⟨S, hnd, hall, hleg, hrt⟩ := H T hT
  exact no_order hnd hleg
    (hrt (.log ()) (.read ()) C rfl (hall _ rfl) hord fun h => hlate h.ge)

/-- If the expiry is strictly in the causal past of the read, the read is stale for everyone. -/
theorem exec_not_causalLin (hD : O ≤ D) (hlate : C < D) :
    ¬ CausalLin (exec O C D hD).m (exec O C D hD).h := by
  rintro ⟨S, hnd, hall, hleg, hrt⟩
  exact no_order hnd hleg (hrt (.log ()) (.read ()) C rfl (hall _ rfl) hlate.le hlate.ne)

/-- Otherwise the same execution is safe, so the assumptions of `theorem1` can be met. -/
theorem exec_R3 (hC : O ≤ C) (hD : O ≤ D) (hearly : D ≤ C) :
    R3 (exec O C D hD).m (exec O C D hD).h :=
  (execVoters O C D hC hD).theorem1 fun _ _ _ _ => by
    unfold Voters.free
    split_ifs with h
    · exact hearly
    · exact absurd trivial h

/-- **With three servers and a quorum of two, condition (1) cannot be weakened** without further assumptions: for any events with `O ≤ C`,
`O ≤ D` and not `D ≤ C`, some execution that meets all assumptions is not R2-linearizable. -/
theorem condition_tight (hC : O ≤ C) (hD : O ≤ D) (hlate : ¬ D ≤ C) :
    ∃ (Y : LogExec E Bool Unit Unit Bool) (Z : Voters (Srv := Fin 3) Y),
      (∀ r, Z.Lease r ∧ Y.check r = D ∧ ∀ v ∈ Z.quorum r, v ≠ Z.ldr r →
        Z.ack r v = O ∧ Z.expiry r v = C) ∧ ¬ R2 Y.m Y.h :=
  ⟨exec O C D hD, execVoters O C D hC hD, fun _ => ⟨trivial, rfl, fun _ _ _ => ⟨rfl, rfl⟩⟩,
    exec_not_R2 hD hlate⟩

end Abstract

section Flat

/-- Where a server that leaves the origin with velocity `v` is after proper time `τ`. -/
noncomputable def arrive (v τ : ℝ) : Ev ℝ := ⟨τ / slow v, v * (τ / slow v)⟩

theorem slow_neg (v : ℝ) : slow (-v) = slow v := by simp [slow]

/-- Constant velocity `v` from the origin: the path obeys the speed bound, and an ideal clock
measures exactly `τ`. -/
theorem inertial_path {v β τ : ℝ} (hv : |v| = β) (h1 : β < 1) (hτ : 0 ≤ τ) :
    (⟨0, 0⟩ : Ev ℝ) ≤ arrive v τ ∧
    Path β 1 1 (⟨0, 0⟩ : Ev ℝ) (arrive v τ) (fun _ => ‖v‖) (fun _ => 1) ∧
      properTime (⟨0, 0⟩ : Ev ℝ) (arrive v τ) (fun _ => ‖v‖) (fun _ => 1) = τ := by
  have h0 : 0 ≤ β := hv ▸ abs_nonneg v
  have hs : slow v = slow β := by rw [← hv]; simp [slow]
  have hq : 0 < slow v := hs ▸ slow_pos h0 h1
  have ht : 0 ≤ τ / slow v := div_nonneg hτ hq.le
  refine ⟨?_, path_of_velocity ht intervalIntegrable_const (fun _ _ => hv.le) ?_, ?_⟩
  · rw [Ev.le_def, dist_comm, Real.dist_eq]
    simp only [arrive, sub_zero, abs_mul, abs_of_nonneg ht, hv]
    nlinarith
  · simp [arrive, mul_comm]
  · have : √(1 - v ^ 2) = slow v := rfl
    simp only [properTime, arrive, Real.norm_eq_abs, sq_abs, one_mul,
      intervalIntegral.integral_const, sub_zero, smul_eq_mul, this]
    exact div_mul_cancel₀ τ hq.ne'

variable {βL βV β T T' s : ℝ}

/-- Leader and voter fly apart at speeds `βL` and `βV`. -/
theorem read_le_expiry_iff (hL0 : 0 ≤ βL) (hL1 : βL < 1) (hV0 : 0 ≤ βV) (hV1 : βV < 1)
    (hT : 0 ≤ T) (hs : 0 ≤ s) : arrive (-βL) s ≤ arrive βV T ↔ s ≤ T / (k βL * k βV) := by
  have a := slow_pos hL0 hL1
  have b := slow_pos hV0 hV1
  have kL := k_pos hL0 hL1
  have kV := k_pos hV0 hV1
  have e1 : s / slow βL * (1 + βL) = s * k βL := by
    rw [← k_mul_slow hL0 hL1]; field_simp
  have e2 : T / slow βV * (1 - βV) = T / k βV := by
    rw [← k_mul_one_sub hV0 hV1]
    have : (1 : ℝ) - βV ≠ 0 := by linarith
    field_simp
  have hx : 0 ≤ βV * (T / slow βV) - -βL * (s / slow βL) := by
    have := mul_nonneg hV0 (div_nonneg hT b.le)
    have := mul_nonneg hL0 (div_nonneg hs a.le)
    linarith
  rw [Ev.le_def, dist_comm, Real.dist_eq]
  simp only [arrive, slow_neg]
  rw [abs_of_nonneg hx, show T / (k βL * k βV) = T / k βV / k βL by field_simp, le_div_iff₀ kL,
    ← e1, ← e2]
  constructor <;> intro h <;> linarith

/-- **Proposition 3 (2).** The rule of Proposition 2 cannot be relaxed. For all speeds below 1 and
every `T' > T / (k βL * k βV)` there is an execution with ideal clocks (the proof uses constant
velocities) in which the voter waits for its full timeout `T`, the read is served within the lease `T'`, and the
history is not R2-linearizable. With `βL = 0 < βV` this includes the classical rule `T' = T`. -/
theorem prop3_2 (hL0 : 0 ≤ βL) (hL1 : βL < 1) (hV0 : 0 ≤ βV) (hV1 : βV < 1) (hT : 0 < T)
    (hT' : T / (k βL * k βV) < T') :
    ∃ (Y : LogExec (Ev ℝ) Bool Unit Unit Bool) (Z : Voters (Srv := Fin 3) Y) (A : Ev ℝ),
      (∀ r, Z.Lease r ∧ ∀ v ∈ Z.quorum r, v ≠ Z.ldr r → A ≤ Z.ack r v ∧ ∃ wL NL wV NV,
        Path βL 1 1 A (Y.check r) wL NL ∧ Path βV 1 1 (Z.ack r v) (Z.expiry r v) wV NV ∧
        properTime (Z.ack r v) (Z.expiry r v) wV NV = T ∧
        properTime A (Y.check r) wL NL < T') ∧ ¬ R2 Y.m Y.h := by
  have hk := div_pos hT (mul_pos (k_pos hL0 hL1) (k_pos hV0 hV1))
  obtain ⟨s, hs1, hs2⟩ := exists_between hT'
  have hs : 0 ≤ s := (hk.trans hs1).le
  obtain ⟨oD, pD, tD⟩ := inertial_path (v := -βL) (by rw [abs_neg, abs_of_nonneg hL0]) hL1 hs
  obtain ⟨oC, pC, tC⟩ := inertial_path (abs_of_nonneg hV0) hV1 hT.le
  exact ⟨exec _ _ _ oD, execVoters _ _ _ oC oD, ⟨0, 0⟩,
    fun _ => ⟨trivial, fun _ _ _ => ⟨le_rfl, _, _, _, _, pD, pC, tC, tD.trans_lt hs2⟩⟩,
    exec_not_R2 oD ((read_le_expiry_iff hL0 hL1 hV0 hV1 hT.le hs).not.2 hs1.not_ge)⟩

/-- Fly out at velocity `β` until time `a`, then back until time `2a`. -/
theorem round_trip {a : ℝ} (hβ : 0 ≤ β) (ha : 0 ≤ a) : ∃ v : ℝ → ℝ,
    IntervalIntegrable v volume 0 (2 * a) ∧ (∀ t, ‖v t‖ = β) ∧ ∫ t in (0 : ℝ)..(2 * a), v t = 0 := by
  let v : ℝ → ℝ := fun t => if t ≤ a then β else -β
  have e1 : Set.EqOn (fun _ => β) v (Set.uIoc 0 a) := fun t ht => by
    rw [Set.uIoc_of_le ha] at ht; simp [v, ht.2]
  have e2 : Set.EqOn (fun _ => -β) v (Set.uIoc a (2 * a)) := fun t ht => by
    rw [Set.uIoc_of_le (by linarith)] at ht; simp [v, ht.1]
  have i1 : IntervalIntegrable v volume 0 a := intervalIntegrable_const.congr e1
  have i2 : IntervalIntegrable v volume a (2 * a) := intervalIntegrable_const.congr e2
  refine ⟨v, i1.trans i2, fun t => ?_, ?_⟩
  · by_cases h : t ≤ a <;> simp [v, h, abs_of_nonneg hβ]
  · rw [← intervalIntegral.integral_add_adjacent_intervals i1 i2,
      ← intervalIntegral.integral_congr_ae (Filter.Eventually.of_forall e1),
      ← intervalIntegral.integral_congr_ae (Filter.Eventually.of_forall e2)]
    simp only [intervalIntegral.integral_const, smul_eq_mul]
    ring

/-- **Proposition 3 (3).** The rule of Proposition 3 (1) cannot be relaxed either. If the leader may
fly out and back at speed `β` while the voter rests, then for every `T' > T * slow β` there is an
execution whose read is stale for every observer. This includes `T' = T` for every `β > 0`. -/
theorem prop3_3 (h0 : 0 ≤ β) (h1 : β < 1) (hT : 0 < T) (hT' : T * slow β < T') :
    ∃ (Y : LogExec (Ev ℝ) Bool Unit Unit Bool) (Z : Voters (Srv := Fin 3) Y) (A : Ev ℝ),
      (∀ r, Z.Lease r ∧ ∀ v ∈ Z.quorum r, v ≠ Z.ldr r → A ≤ Z.ack r v ∧ ∃ wL NL wV NV,
        Path β 1 1 A (Y.check r) wL NL ∧ Path 0 1 1 (Z.ack r v) (Z.expiry r v) wV NV ∧
        properTime (Z.ack r v) (Z.expiry r v) wV NV = T ∧
        properTime A (Y.check r) wL NL < T') ∧ ¬ CausalLin Y.m Y.h := by
  have hq := slow_pos h0 h1
  obtain ⟨s, hs1, hs2⟩ := exists_between hT'
  have hTs : T < s / slow β := (lt_div_iff₀ hq).2 hs1
  obtain ⟨v, vi, vn, v0⟩ := round_trip (β := β) (a := s / slow β / 2) h0 (by linarith)
  rw [mul_div_cancel₀ _ (two_ne_zero' ℝ)] at vi v0
  let D : Ev ℝ := ⟨s / slow β, 0⟩
  have pD : Path β 1 1 (⟨0, 0⟩ : Ev ℝ) D (fun t => ‖v t‖) (fun _ => 1) :=
    path_of_velocity (hT.trans hTs).le vi (fun t _ => (vn t).le) (by simp [D, v0])
  have tD : properTime (⟨0, 0⟩ : Ev ℝ) D (fun t => ‖v t‖) (fun _ => 1) = s := by
    have : √(1 - β ^ 2) = slow β := rfl
    simp only [properTime, vn, one_mul, intervalIntegral.integral_const, sub_zero, smul_eq_mul,
      this, D]
    exact div_mul_cancel₀ s hq.ne'
  have oD : (⟨0, 0⟩ : Ev ℝ) ≤ D := by simp [Ev.le_def, D, (hT.trans hTs).le]
  obtain ⟨oC, pC, tC⟩ := inertial_path (v := 0) abs_zero one_pos hT.le
  have hC : arrive 0 T = ⟨T, 0⟩ := by simp [arrive, slow]
  refine ⟨exec _ _ _ oD, execVoters _ _ _ oC oD, ⟨0, 0⟩,
    fun _ => ⟨trivial, fun _ _ _ => ⟨le_rfl, _, _, _, _, pD, pC, tC, tD.trans_lt hs2⟩⟩,
    exec_not_causalLin oD ?_⟩
  rw [hC]
  refine lt_of_le_of_ne (by simp [Ev.le_def, D, hTs.le]) fun h => ?_
  have := congrArg Ev.t h
  simp only [D] at this
  linarith

/-- Both tightness results with clock error `ρ`: the voter's clock runs fast by `1 + ρ` and the
leader's slow by `1 - ρ`. The limits are exactly the rules of Propositions 2 and 3 (1) without gravity. -/
theorem scale_rule {ρ a T' : ℝ} (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1)
    (h : (1 - ρ) / (1 + ρ) * a < T') : a / (1 + ρ) < T' / (1 - ρ) := by
  have h1 : (0 : ℝ) < 1 - ρ := by linarith
  have h2 : (0 : ℝ) < 1 + ρ := by linarith
  rw [lt_div_iff₀ h1]
  calc a / (1 + ρ) * (1 - ρ) = (1 - ρ) / (1 + ρ) * a := by ring
    _ < T' := h

/-- Proposition 3 (2) with clock error. -/
theorem prop3_2_drift {ρ : ℝ} (hL0 : 0 ≤ βL) (hL1 : βL < 1) (hV0 : 0 ≤ βV) (hV1 : βV < 1)
    (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1) (hT : 0 < T)
    (hT' : (1 - ρ) / (1 + ρ) * (T / (k βL * k βV)) < T') :
    ∃ (Y : LogExec (Ev ℝ) Bool Unit Unit Bool) (Z : Voters (Srv := Fin 3) Y) (A : Ev ℝ),
      (∀ r, Z.Lease r ∧ ∀ v ∈ Z.quorum r, v ≠ Z.ldr r → A ≤ Z.ack r v ∧ ∃ wL NL wV NV,
        Path βL 1 1 A (Y.check r) wL NL ∧ Path βV 1 1 (Z.ack r v) (Z.expiry r v) wV NV ∧
        (1 + ρ) * properTime (Z.ack r v) (Z.expiry r v) wV NV = T ∧
        (1 - ρ) * properTime A (Y.check r) wL NL < T') ∧ ¬ R2 Y.m Y.h := by
  have h1 : (0 : ℝ) < 1 - ρ := by linarith
  have h2 : (0 : ℝ) < 1 + ρ := by linarith
  have h : T / (1 + ρ) / (k βL * k βV) < T' / (1 - ρ) := by
    rw [div_right_comm]; exact scale_rule hρ0 hρ1 hT'
  obtain ⟨Y, Z, A, h3, h4⟩ := prop3_2 hL0 hL1 hV0 hV1 (div_pos hT h2) h
  refine ⟨Y, Z, A, fun r => ⟨(h3 r).1, fun v hv hl => ?_⟩, h4⟩
  obtain ⟨hA, wL, NL, wV, NV, pL, pV, e1, e2⟩ := (h3 r).2 v hv hl
  refine ⟨hA, wL, NL, wV, NV, pL, pV, by rw [e1]; field_simp, ?_⟩
  rw [lt_div_iff₀ h1] at e2; linarith

/-- Proposition 3 (3) with clock error. -/
theorem prop3_3_drift {ρ : ℝ} (h0 : 0 ≤ β) (hβ : β < 1) (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1) (hT : 0 < T)
    (hT' : (1 - ρ) / (1 + ρ) * (T * slow β) < T') :
    ∃ (Y : LogExec (Ev ℝ) Bool Unit Unit Bool) (Z : Voters (Srv := Fin 3) Y) (A : Ev ℝ),
      (∀ r, Z.Lease r ∧ ∀ v ∈ Z.quorum r, v ≠ Z.ldr r → A ≤ Z.ack r v ∧ ∃ wL NL wV NV,
        Path β 1 1 A (Y.check r) wL NL ∧ Path 0 1 1 (Z.ack r v) (Z.expiry r v) wV NV ∧
        (1 + ρ) * properTime (Z.ack r v) (Z.expiry r v) wV NV = T ∧
        (1 - ρ) * properTime A (Y.check r) wL NL < T') ∧ ¬ CausalLin Y.m Y.h := by
  have h1 : (0 : ℝ) < 1 - ρ := by linarith
  have h2 : (0 : ℝ) < 1 + ρ := by linarith
  have h : T / (1 + ρ) * slow β < T' / (1 - ρ) := by
    rw [div_mul_eq_mul_div]; exact scale_rule hρ0 hρ1 hT'
  obtain ⟨Y, Z, A, h3, h4⟩ := prop3_3 h0 hβ (div_pos hT h2) h
  refine ⟨Y, Z, A, fun r => ⟨(h3 r).1, fun v hv hl => ?_⟩, h4⟩
  obtain ⟨hA, wL, NL, wV, NV, pL, pV, e1, e2⟩ := (h3 r).2 v hv hl
  refine ⟨hA, wL, NL, wV, NV, pL, pV, by rw [e1]; field_simp, ?_⟩
  rw [lt_div_iff₀ h1] at e2; linarith

end Flat
end RaftLease
