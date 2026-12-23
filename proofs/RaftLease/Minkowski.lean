/-
Propositions 2 and 3 of the paper: which timer rule enforces the condition of Theorem 1 in flat
spacetime, and an execution that shows the classical rule is not enough. Units: c = 1.
Written by an AI agent (Claude Code); checked by Lean, not by a person.
-/
import RaftLease.Raft
import Mathlib.MeasureTheory.Integral.IntervalIntegral.Basic
import Mathlib.Analysis.SpecialFunctions.Sqrt

open MeasureTheory

namespace RaftLease

/-- An event of flat spacetime: a time and a position in space `X`. -/
@[ext] structure Mink (X : Type*) where
  t : ℝ
  x : X

variable {X : Type*} [NormedAddCommGroup X]

/-- `p ≤ q` if a signal no faster than light can go from `p` to `q`. -/
instance : PartialOrder (Mink X) where
  le p q := ‖q.x - p.x‖ ≤ q.t - p.t
  le_refl p := by simp
  le_trans p q r h1 h2 := by
    have := norm_sub_le_norm_sub_add_norm_sub r.x q.x p.x
    change ‖r.x - p.x‖ ≤ r.t - p.t
    change ‖q.x - p.x‖ ≤ q.t - p.t at h1
    change ‖r.x - q.x‖ ≤ r.t - q.t at h2
    linarith
  le_antisymm p q h1 h2 := by
    change ‖q.x - p.x‖ ≤ q.t - p.t at h1
    change ‖p.x - q.x‖ ≤ p.t - q.t at h2
    have h3 := norm_nonneg (q.x - p.x)
    have h4 := norm_nonneg (p.x - q.x)
    have ht : p.t = q.t := by linarith
    have hx : ‖q.x - p.x‖ = 0 := by linarith
    exact Mink.ext ht (sub_eq_zero.1 (norm_eq_zero.1 hx)).symm

theorem Mink.le_def {p q : Mink X} : p ≤ q ↔ ‖q.x - p.x‖ ≤ q.t - p.t := Iff.rfl

/-- The Doppler factor for recession at speed `β`. -/
noncomputable def k (β : ℝ) : ℝ := √((1 + β) / (1 - β))

theorem k_pos {β : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) : 0 < k β :=
  Real.sqrt_pos.2 (div_pos (by linarith) (by linarith))

theorem sqrt_le_k_mul {β w : ℝ} (hw : 0 ≤ w) (hwβ : w ≤ β) (h1 : β < 1) :
    √(1 - w ^ 2) ≤ k β * (1 - w) := by
  have hk : k β ^ 2 = (1 + β) / (1 - β) :=
    Real.sq_sqrt (div_nonneg (by linarith) (by linarith))
  apply Real.sqrt_le_iff.2
  refine ⟨mul_nonneg (Real.sqrt_nonneg _) (by linarith), ?_⟩
  rw [mul_pow, hk, div_mul_eq_mul_div, le_div_iff₀ (by linarith)]
  nlinarith [mul_nonneg (sub_nonneg.2 hwβ) (sub_nonneg.2 (hwβ.trans h1.le))]

section Timer
variable [NormedSpace ℝ X]

/-- Part of the path of a voter from `B` to `C`, with velocity `v` as a function of time. The path
may accelerate; `v` only has to be integrable. -/
structure Path (β : ℝ) (B C : Mink X) (v : ℝ → X) : Prop where
  le : B.t ≤ C.t
  int : IntervalIntegrable v volume B.t C.t
  speed : ∀ t ∈ Set.Icc B.t C.t, ‖v t‖ ≤ β
  disp : C.x - B.x = ∫ t in B.t..C.t, v t

/-- Proper time along such a path. -/
noncomputable def properTime (B C : Mink X) (v : ℝ → X) : ℝ :=
  ∫ t in B.t..C.t, √(1 - ‖v t‖ ^ 2)

theorem properTime_integrable {β : ℝ} {B C : Mink X} {v : ℝ → X} (p : Path β B C v) :
    IntervalIntegrable (fun t => √(1 - ‖v t‖ ^ 2)) volume B.t C.t := by
  refine IntervalIntegrable.mono_fun' (g := fun _ => (1 : ℝ)) intervalIntegrable_const ?_ ?_
  · rw [Set.uIoc_of_le p.le]
    exact (Real.continuous_sqrt.comp
      (continuous_const.sub (continuous_norm.pow 2))).comp_aestronglyMeasurable
      p.int.1.aestronglyMeasurable
  · refine Filter.Eventually.of_forall fun t => ?_
    change ‖√(1 - ‖v t‖ ^ 2)‖ ≤ 1
    rw [Real.norm_of_nonneg (Real.sqrt_nonneg _)]
    exact Real.sqrt_le_one.2 (by nlinarith [sq_nonneg ‖v t‖])

/-- The retarded time `t - ‖x‖` grows by at least `1/k` per unit of proper time. -/
theorem properTime_le {β : ℝ} {B C : Mink X} {v : ℝ → X} (h1 : β < 1) (p : Path β B C v) :
    properTime B C v ≤ k β * ((C.t - ‖C.x‖) - (B.t - ‖B.x‖)) := by
  have hn : IntervalIntegrable (fun t => ‖v t‖) volume B.t C.t := p.int.norm
  have hi : IntervalIntegrable (fun t => k β * (1 - ‖v t‖)) volume B.t C.t :=
    (intervalIntegrable_const.sub hn).const_mul _
  have e : ∫ t in B.t..C.t, k β * (1 - ‖v t‖) =
      k β * ((C.t - B.t) - ∫ t in B.t..C.t, ‖v t‖) := by
    rw [intervalIntegral.integral_const_mul,
      intervalIntegral.integral_sub intervalIntegrable_const hn]
    simp
  have hx : ‖C.x‖ - ‖B.x‖ ≤ ∫ t in B.t..C.t, ‖v t‖ := by
    refine (norm_sub_norm_le _ _).trans ?_
    rw [p.disp]
    exact intervalIntegral.norm_integral_le_integral_norm p.le
  calc properTime B C v ≤ ∫ t in B.t..C.t, k β * (1 - ‖v t‖) :=
        intervalIntegral.integral_mono_on p.le (properTime_integrable p) hi
          fun t ht => sqrt_le_k_mul (norm_nonneg _) (p.speed t ht) h1
    _ = _ := e
    _ ≤ _ := mul_le_mul_of_nonneg_left (by linarith) (Real.sqrt_nonneg _)

/-- Proper time is at most coordinate time. -/
theorem properTime_le_coord {β : ℝ} {B C : Mink X} {v : ℝ → X} (p : Path β B C v) :
    properTime B C v ≤ C.t - B.t := by
  have := intervalIntegral.integral_mono_on p.le (properTime_integrable p)
    (intervalIntegrable_const (c := (1 : ℝ)))
    fun t _ => Real.sqrt_le_one.2 (by nlinarith [sq_nonneg ‖v t‖])
  simpa [properTime] using this

/-- **Proposition 2.** In the rest frame of the leader, the heartbeat is sent at the origin and a
read is served at time `s`. The voter's clock runs at most `1 + ρ` times too fast and measures at
least `T` from `B` to `C`; the leader's clock runs at least at rate `1 - ρ` and shows less than `T'`.
Then the read is in the causal past of `C`. -/
theorem prop2 {β ρ T T' s : ℝ} {B C : Mink X} {v : ℝ → X} (h0 : 0 ≤ β) (h1 : β < 1)
    (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1) (hB : (⟨0, 0⟩ : Mink X) ≤ B) (p : Path β B C v)
    (hvoter : T ≤ (1 + ρ) * properTime B C v) (hleader : (1 - ρ) * s < T')
    (hrule : T' ≤ (1 - ρ) / (1 + ρ) * (T / k β)) : (⟨s, 0⟩ : Mink X) ≤ C := by
  have hk := k_pos h0 h1
  have hB' : ‖B.x‖ ≤ B.t := by simpa [Mink.le_def] using hB
  have h2 := properTime_le h1 p
  have h3 : T ≤ (1 + ρ) * (k β * (C.t - ‖C.x‖)) :=
    hvoter.trans (mul_le_mul_of_nonneg_left
      (h2.trans (mul_le_mul_of_nonneg_left (by linarith) hk.le)) (by linarith))
  have h4 : T / k β ≤ (1 + ρ) * (C.t - ‖C.x‖) := by
    rw [div_le_iff₀ hk]; linarith [h3]
  have h5 : (1 - ρ) * s < (1 - ρ) * (C.t - ‖C.x‖) := by
    refine (hleader.trans_le hrule).trans_le ?_
    rw [div_mul_eq_mul_div, div_le_iff₀ (by linarith)]
    nlinarith [mul_le_mul_of_nonneg_left h4 (by linarith : (0 : ℝ) ≤ 1 - ρ)]
  have h6 : s < C.t - ‖C.x‖ := lt_of_mul_lt_mul_left h5 (by linarith)
  simp only [Mink.le_def, sub_zero]
  linarith

/-- **Proposition 3 (1), geometric part.** With the classical rule `s < T' ≤ T` and ideal clocks,
the expiry is never in the causal past of the read. -/
theorem expiry_not_le_read {β T T' s : ℝ} {B C : Mink X} {v : ℝ → X}
    (hB : (⟨0, 0⟩ : Mink X) ≤ B) (p : Path β B C v)
    (hvoter : T ≤ properTime B C v) (hleader : s < T') (hrule : T' ≤ T) :
    ¬ C ≤ (⟨s, 0⟩ : Mink X) := by
  intro h
  have hB' : ‖B.x‖ ≤ B.t := by simpa [Mink.le_def] using hB
  have h' : ‖(0 : X) - C.x‖ ≤ s - C.t := h
  have := properTime_le_coord p
  have := norm_nonneg B.x
  have := norm_nonneg ((0 : X) - C.x)
  linarith

variable {E Srv σ L R V : Type*} [PartialOrder E] [Fintype Srv]

/-- **Theorem 1 with Proposition 2.** `φ r` gives the coordinates of the rest frame of the leader
that served `r`, with the heartbeat at the origin. If the timers obey the rule in those
coordinates, the history is R3-linearizable. -/
theorem raft_timer_rule [Finite R] (Y : RaftExec E Srv σ L R V) {β ρ T T' : ℝ}
    (h0 : 0 ≤ β) (h1 : β < 1) (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1)
    (hrule : T' ≤ (1 - ρ) / (1 + ρ) * (T / k β)) (φ : R → E ≃o Mink X)
    (hread : ∀ r, ∃ s, φ r (Y.served r) = ⟨s, 0⟩ ∧ (1 - ρ) * s < T')
    (hvoter : ∀ r, ∀ w ∈ Y.quorum r, w ≠ Y.ldr r → ∃ B v, (⟨0, 0⟩ : Mink X) ≤ B ∧
      Path β B (φ r (Y.expiry r w)) v ∧ T ≤ (1 + ρ) * properTime B (φ r (Y.expiry r w)) v) :
    R3 Y.m Y.h := by
  refine Y.theorem1 fun r w hw hl => ?_
  obtain ⟨s, hs, hsT⟩ := hread r
  obtain ⟨B, v, hB, p, hT⟩ := hvoter r w hw hl
  rw [← (φ r).le_iff_le, hs]
  exact prop2 h0 h1 hρ0 hρ1 hB p hT hsT hrule

end Timer
end RaftLease
