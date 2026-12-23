/-
Propositions 2 and 3 (1) of the paper: timer rules that enforce the strong and the weak condition.
Units: c = 1. Written by an AI agent (Claude Code); checked by Lean, not by a person.

Spacetime is static: ds² = -N(x)² dt² + dl². `X` is space, with distances measured in light travel
time (dl/N, the optical distance), and `N` is the rate of a clock at rest. Flat spacetime is the
case N = 1 with the usual distance. Rotating bodies and gravitational waves are not covered.
-/
import RaftLease.Raft
import Mathlib.MeasureTheory.Integral.IntervalIntegral.Basic
import Mathlib.Analysis.SpecialFunctions.Sqrt

open MeasureTheory

namespace RaftLease

/-- An event: a time and a position. -/
@[ext] structure Ev (X : Type*) where
  t : ℝ
  x : X

/-- `p ≤ q` if light can go from `p` to `q` in the time available. -/
instance {X : Type*} [MetricSpace X] : PartialOrder (Ev X) where
  le p q := dist p.x q.x ≤ q.t - p.t
  le_refl p := by simp
  le_trans p q r h1 h2 := by
    have := dist_triangle p.x q.x r.x
    change dist p.x r.x ≤ r.t - p.t
    change dist p.x q.x ≤ q.t - p.t at h1
    change dist q.x r.x ≤ r.t - q.t at h2
    linarith
  le_antisymm p q h1 h2 := by
    change dist p.x q.x ≤ q.t - p.t at h1
    change dist q.x p.x ≤ p.t - q.t at h2
    have h3 := dist_nonneg (x := p.x) (y := q.x)
    have h4 := dist_nonneg (x := q.x) (y := p.x)
    exact Ev.ext (by linarith) (dist_eq_zero.1 (by linarith))

theorem Ev.le_def {X : Type*} [MetricSpace X] {p q : Ev X} :
    p ≤ q ↔ dist p.x q.x ≤ q.t - p.t := Iff.rfl

/-- The Doppler factor for recession at speed `β`. -/
noncomputable def k (β : ℝ) : ℝ := √((1 + β) / (1 - β))

/-- The time-dilation factor `1/γ`. -/
noncomputable def slow (β : ℝ) : ℝ := √(1 - β ^ 2)

@[simp] theorem k_zero : k 0 = 1 := by simp [k]

@[simp] theorem slow_zero : slow 0 = 1 := by simp [slow]

theorem k_pos {β : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) : 0 < k β :=
  Real.sqrt_pos.2 (div_pos (by linarith) (by linarith))

theorem slow_pos {β : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) : 0 < slow β :=
  Real.sqrt_pos.2 (by nlinarith)

theorem k_mul_slow {β : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) : k β * slow β = 1 + β := by
  have h : (1 + β) / (1 - β) * (1 - β ^ 2) = (1 + β) ^ 2 := by
    have : (1 : ℝ) - β ≠ 0 := by linarith
    field_simp; ring
  rw [k, slow, ← Real.sqrt_mul (div_nonneg (by linarith) (by linarith)), h,
    Real.sqrt_sq (by linarith)]

theorem k_mul_one_sub {β : ℝ} (h0 : 0 ≤ β) (h1 : β < 1) : k β * (1 - β) = slow β := by
  have hs : slow β ^ 2 = 1 - β ^ 2 := Real.sq_sqrt (by nlinarith)
  have hp := slow_pos h0 h1
  have := k_mul_slow h0 h1
  have h2 : k β * (1 - β) * slow β = slow β * slow β := by nlinarith
  exact mul_right_cancel₀ hp.ne' h2

/-- Doppler factors multiply when collinear velocities are added relativistically. -/
theorem k_comp {a b : ℝ} (ha0 : 0 ≤ a) (ha1 : a < 1) (hb0 : 0 ≤ b) (hb1 : b < 1) :
    k a * k b = k ((a + b) / (1 + a * b)) := by
  have h1 : (0 : ℝ) < 1 + a * b := by positivity
  have h2 : (0 : ℝ) < 1 - a := by linarith
  have h3 : (0 : ℝ) < 1 - b := by linarith
  rw [k, k, k, ← Real.sqrt_mul (by positivity)]
  congr 1
  have h4 : 1 - (a + b) / (1 + a * b) = (1 - a) * (1 - b) / (1 + a * b) := by field_simp; ring
  have h5 : 1 + (a + b) / (1 + a * b) = (1 + a) * (1 + b) / (1 + a * b) := by field_simp; ring
  rw [h4, h5]
  field_simp

theorem sqrt_le_k_mul {β w : ℝ} (hw : 0 ≤ w) (hwβ : w ≤ β) (h1 : β < 1) :
    √(1 - w ^ 2) ≤ k β * (1 - w) := by
  have hk : k β ^ 2 = (1 + β) / (1 - β) :=
    Real.sq_sqrt (div_nonneg (by linarith) (by linarith))
  apply Real.sqrt_le_iff.2
  refine ⟨mul_nonneg (Real.sqrt_nonneg _) (by linarith), ?_⟩
  rw [mul_pow, hk, div_mul_eq_mul_div, le_div_iff₀ (by linarith)]
  nlinarith [mul_nonneg (sub_nonneg.2 hwβ) (sub_nonneg.2 (hwβ.trans h1.le))]

theorem one_add_le_k_mul {β w : ℝ} (hw : 0 ≤ w) (hwβ : w ≤ β) (h1 : β < 1) :
    1 + w ≤ k β * √(1 - w ^ 2) := by
  have h0 : 0 ≤ β := hw.trans hwβ
  have hk : k β ^ 2 = (1 + β) / (1 - β) :=
    Real.sq_sqrt (div_nonneg (by linarith) (by linarith))
  have hs : √(1 - w ^ 2) ^ 2 = 1 - w ^ 2 := Real.sq_sqrt (by nlinarith)
  refine (abs_le_of_sq_le_sq' ?_ (mul_nonneg (Real.sqrt_nonneg _) (Real.sqrt_nonneg _))).2
  change (1 + w) ^ 2 ≤ (k β * √(1 - w ^ 2)) ^ 2
  rw [mul_pow, hk, hs, div_mul_eq_mul_div, le_div_iff₀ (by linarith)]
  nlinarith [mul_nonneg (sub_nonneg.2 hwβ) (add_nonneg zero_le_one hw), mul_nonneg hw hw]

section Paths
variable {X : Type*} [MetricSpace X]

/-- Part of a path from `B` to `C`. `w` is the speed as a fraction of the local speed of light and
`N` is the rate of a resting clock where the path is, both as functions of time `t`. The path may
accelerate. `len` says that the end points are no further apart than the path is long. -/
structure Path (β lo hi : ℝ) (B C : Ev X) (w N : ℝ → ℝ) : Prop where
  le : B.t ≤ C.t
  wint : IntervalIntegrable w volume B.t C.t
  nmeas : AEStronglyMeasurable N (volume.restrict (Set.Ioc B.t C.t))
  speed : ∀ t ∈ Set.Icc B.t C.t, 0 ≤ w t ∧ w t ≤ β
  lapse : ∀ t ∈ Set.Icc B.t C.t, lo ≤ N t ∧ N t ≤ hi
  len : dist B.x C.x ≤ ∫ t in B.t..C.t, w t

/-- Proper time along such a path. -/
noncomputable def properTime (B C : Ev X) (w N : ℝ → ℝ) : ℝ :=
  ∫ t in B.t..C.t, N t * √(1 - w t ^ 2)

variable {β lo hi : ℝ} {B C : Ev X} {w N : ℝ → ℝ}

theorem sqrt_le_one' (w : ℝ) : √(1 - w ^ 2) ≤ 1 := Real.sqrt_le_one.2 (by nlinarith [sq_nonneg w])

theorem Path.integrable (hlo : 0 < lo) (p : Path β lo hi B C w N) :
    IntervalIntegrable (fun t => N t * √(1 - w t ^ 2)) volume B.t C.t := by
  refine IntervalIntegrable.mono_fun' (g := fun _ => hi) intervalIntegrable_const ?_ ?_
  · rw [Set.uIoc_of_le p.le]
    exact p.nmeas.mul ((Real.continuous_sqrt.comp
      (continuous_const.sub (continuous_id.pow 2))).comp_aestronglyMeasurable
      p.wint.1.aestronglyMeasurable)
  · rw [Set.uIoc_of_le p.le]
    refine (ae_restrict_iff' measurableSet_Ioc).2 (Filter.Eventually.of_forall fun t ht => ?_)
    have hN := p.lapse t ⟨ht.1.le, ht.2⟩
    have h0 : 0 ≤ N t := hlo.le.trans hN.1
    change ‖N t * √(1 - w t ^ 2)‖ ≤ hi
    rw [Real.norm_of_nonneg (mul_nonneg h0 (Real.sqrt_nonneg _))]
    calc N t * √(1 - w t ^ 2) ≤ N t * 1 := mul_le_mul_of_nonneg_left (sqrt_le_one' _) h0
      _ ≤ hi := by linarith

/-- Voter side: elapsed time minus distance is at least proper time divided by `hi * k β`. -/
theorem Path.properTime_le (hlo : 0 < lo) (h1 : β < 1) (p : Path β lo hi B C w N) :
    properTime B C w N ≤ hi * k β * ((C.t - B.t) - dist B.x C.x) := by
  have hl := p.lapse B.t (Set.left_mem_Icc.2 p.le)
  have hhi : 0 < hi := hlo.trans_le (hl.1.trans hl.2)
  have hk : 0 ≤ k β := Real.sqrt_nonneg _
  have hi' : IntervalIntegrable (fun t => hi * k β * (1 - w t)) volume B.t C.t :=
    (intervalIntegrable_const.sub p.wint).const_mul _
  have e : ∫ t in B.t..C.t, hi * k β * (1 - w t) =
      hi * k β * ((C.t - B.t) - ∫ t in B.t..C.t, w t) := by
    rw [intervalIntegral.integral_const_mul,
      intervalIntegral.integral_sub intervalIntegrable_const p.wint]
    simp
  calc properTime B C w N ≤ ∫ t in B.t..C.t, hi * k β * (1 - w t) :=
        intervalIntegral.integral_mono_on p.le (p.integrable hlo) hi' fun t ht => by
          have hw := p.speed t ht
          calc N t * √(1 - w t ^ 2) ≤ hi * (k β * (1 - w t)) :=
                mul_le_mul (p.lapse t ht).2 (sqrt_le_k_mul hw.1 hw.2 h1) (Real.sqrt_nonneg _) hhi.le
            _ = _ := by ring
    _ = _ := e
    _ ≤ _ := mul_le_mul_of_nonneg_left (by linarith [p.len]) (mul_nonneg hhi.le hk)

/-- Leader side: elapsed time plus distance is at most `k β / lo` times proper time. -/
theorem Path.le_properTime (hlo : 0 < lo) (h1 : β < 1) (p : Path β lo hi B C w N) :
    lo * ((C.t - B.t) + dist B.x C.x) ≤ k β * properTime B C w N := by
  have e : ∫ t in B.t..C.t, lo * (1 + w t) = lo * ((C.t - B.t) + ∫ t in B.t..C.t, w t) := by
    rw [intervalIntegral.integral_const_mul,
      intervalIntegral.integral_add intervalIntegrable_const p.wint]
    simp
  have h := intervalIntegral.integral_mono_on p.le
    ((intervalIntegrable_const.add p.wint).const_mul lo) ((p.integrable hlo).const_mul (k β))
    fun t ht => by
      have hw := p.speed t ht
      have hN := (p.lapse t ht).1
      calc lo * (1 + w t) ≤ N t * (k β * √(1 - w t ^ 2)) :=
            mul_le_mul hN (one_add_le_k_mul hw.1 hw.2 h1) (by linarith) (hlo.le.trans hN)
        _ = k β * (N t * √(1 - w t ^ 2)) := by ring
  have h' : ∫ t in B.t..C.t, lo * (1 + w t) ≤ k β * properTime B C w N := by
    rw [properTime, ← intervalIntegral.integral_const_mul]
    exact h
  rw [e] at h'
  exact (mul_le_mul_of_nonneg_left (by linarith [p.len]) hlo.le).trans h'

/-- A clock on the path runs at most at the rate `hi`. -/
theorem Path.properTime_le_coord (hlo : 0 < lo) (p : Path β lo hi B C w N) :
    properTime B C w N ≤ hi * (C.t - B.t) := by
  have := intervalIntegral.integral_mono_on p.le (p.integrable hlo)
    (intervalIntegrable_const (c := hi)) fun t ht => by
      have hN := p.lapse t ht
      calc N t * √(1 - w t ^ 2) ≤ N t * 1 :=
            mul_le_mul_of_nonneg_left (sqrt_le_one' _) (hlo.le.trans hN.1)
        _ ≤ hi := by linarith
  simp only [intervalIntegral.integral_const, smul_eq_mul] at this
  unfold properTime
  linarith

/-- A clock on the path runs at least at the rate `lo / γ`. -/
theorem Path.coord_le_properTime (hlo : 0 < lo) (p : Path β lo hi B C w N) :
    lo * slow β * (C.t - B.t) ≤ properTime B C w N := by
  have := intervalIntegral.integral_mono_on p.le (intervalIntegrable_const (c := lo * slow β))
    (p.integrable hlo) fun t ht => by
      have hN := (p.lapse t ht).1
      have hw := p.speed t ht
      exact mul_le_mul hN (Real.sqrt_le_sqrt (by nlinarith)) (Real.sqrt_nonneg _) (hlo.le.trans hN)
  simp only [intervalIntegral.integral_const, smul_eq_mul] at this
  unfold properTime
  linarith

variable {βL βV loL hiL loV hiV ρ T T' : ℝ} {A D : Ev X} {wL NL wV NV : ℝ → ℝ}

/-- **Proposition 2.** The leader goes from the heartbeat `A` to the check `D` at speeds up to `βL`,
a voter goes from the receipt `B` to the expiry `C` at speeds up to `βV`, both with any
acceleration. Clock rates are off by at most `ρ`: the voter's clock shows at least `T` and the
leader's clock shows less than `T'`. If `T'` obeys the rule, `D` is in the causal past of `C`. -/
theorem prop2 (hL0 : 0 ≤ βL) (hL1 : βL < 1) (hV0 : 0 ≤ βV) (hV1 : βV < 1)
    (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1) (hloL : 0 < loL) (hloV : 0 < loV) (hAB : A ≤ B)
    (pL : Path βL loL hiL A D wL NL) (pV : Path βV loV hiV B C wV NV)
    (hvoter : T ≤ (1 + ρ) * properTime B C wV NV) (hleader : (1 - ρ) * properTime A D wL NL < T')
    (hrule : T' ≤ (1 - ρ) / (1 + ρ) * (loL / hiV) * (T / (k βL * k βV))) : D ≤ C := by
  have hkL := k_pos hL0 hL1
  have hkV := k_pos hV0 hV1
  have hl := pV.lapse B.t (Set.left_mem_Icc.2 pV.le)
  have hhi : 0 < hiV := hloV.trans_le (hl.1.trans hl.2)
  have a := pL.le_properTime hloL hL1
  have b := pV.properTime_le hloV hV1
  set S := (D.t - A.t) + dist A.x D.x
  set G := (C.t - B.t) - dist B.x C.x
  have h1 : (0 : ℝ) < 1 - ρ := by linarith
  have h2 : (0 : ℝ) < 1 + ρ := by linarith
  have h3 : T / ((1 + ρ) * hiV * k βV) ≤ G := by
    rw [div_le_iff₀ (by positivity)]
    calc T ≤ (1 + ρ) * properTime B C wV NV := hvoter
      _ ≤ (1 + ρ) * (hiV * k βV * G) := mul_le_mul_of_nonneg_left b h2.le
      _ = _ := by ring
  have h4 : (1 - ρ) * loL * S < (1 - ρ) * loL * G := by
    calc (1 - ρ) * loL * S = (1 - ρ) * (loL * S) := by ring
      _ ≤ (1 - ρ) * (k βL * properTime A D wL NL) := mul_le_mul_of_nonneg_left a h1.le
      _ = k βL * ((1 - ρ) * properTime A D wL NL) := by ring
      _ < k βL * T' := mul_lt_mul_of_pos_left hleader hkL
      _ ≤ k βL * ((1 - ρ) / (1 + ρ) * (loL / hiV) * (T / (k βL * k βV))) :=
          mul_le_mul_of_nonneg_left hrule hkL.le
      _ = (1 - ρ) * loL * (T / ((1 + ρ) * hiV * k βV)) := by field_simp
      _ ≤ (1 - ρ) * loL * G := mul_le_mul_of_nonneg_left h3 (by positivity)
  have h5 : S < G := lt_of_mul_lt_mul_left h4 (by positivity)
  have hAB' : dist A.x B.x ≤ B.t - A.t := hAB
  have t1 := dist_triangle D.x A.x C.x
  have t2 := dist_triangle A.x B.x C.x
  rw [dist_comm D.x A.x] at t1
  rw [Ev.le_def]
  simp only [S, G] at h5
  linarith

/-- **Proposition 3 (1).** For the weaker guarantee the time-dilation factor of the leader is
enough, whatever the voters do: the expiry is not in the causal past of the check. An inertial
leader in flat spacetime has `βL = 0` in its rest frame, and the rule is the classical one. -/
theorem prop3_1 (hL0 : 0 ≤ βL) (hL1 : βL < 1)
    (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1) (hloL : 0 < loL) (hloV : 0 < loV) (hAB : A ≤ B)
    (pL : Path βL loL hiL A D wL NL) (pV : Path βV loV hiV B C wV NV)
    (hvoter : T ≤ (1 + ρ) * properTime B C wV NV) (hleader : (1 - ρ) * properTime A D wL NL < T')
    (hrule : T' ≤ (1 - ρ) / (1 + ρ) * (loL / hiV) * (T * slow βL)) : ¬ C ≤ D := by
  intro hCD
  have hs := slow_pos hL0 hL1
  have hl := pV.lapse B.t (Set.left_mem_Icc.2 pV.le)
  have hhi : 0 < hiV := hloV.trans_le (hl.1.trans hl.2)
  have a := pL.coord_le_properTime hloL
  have b := pV.properTime_le_coord hloV
  have h1 : (0 : ℝ) < 1 - ρ := by linarith
  have h2 : (0 : ℝ) < 1 + ρ := by linarith
  have hAB' : dist A.x B.x ≤ B.t - A.t := hAB
  have hCD' : dist C.x D.x ≤ D.t - C.t := hCD
  have d1 := dist_nonneg (x := A.x) (y := B.x)
  have d2 := dist_nonneg (x := C.x) (y := D.x)
  have h3 : T / ((1 + ρ) * hiV) ≤ C.t - B.t := by
    rw [div_le_iff₀ (by positivity)]
    calc T ≤ (1 + ρ) * properTime B C wV NV := hvoter
      _ ≤ (1 + ρ) * (hiV * (C.t - B.t)) := mul_le_mul_of_nonneg_left b h2.le
      _ = _ := by ring
  have h4 : (1 - ρ) * loL * slow βL * (D.t - A.t) < (1 - ρ) * loL * slow βL * (C.t - B.t) := by
    calc _ = (1 - ρ) * (loL * slow βL * (D.t - A.t)) := by ring
      _ ≤ (1 - ρ) * properTime A D wL NL := mul_le_mul_of_nonneg_left a h1.le
      _ < T' := hleader
      _ ≤ _ := hrule
      _ = (1 - ρ) * loL * slow βL * (T / ((1 + ρ) * hiV)) := by field_simp
      _ ≤ _ := mul_le_mul_of_nonneg_left h3 (by positivity)
  have := lt_of_mul_lt_mul_left h4 (by positivity)
  linarith

end Paths

section Flat
variable {X : Type*} [NormedAddCommGroup X] [NormedSpace ℝ X]

/-- In flat spacetime a path with velocity `v` is a `Path` with speed `‖v‖` and `N = 1`. -/
theorem path_of_velocity {β : ℝ} {B C : Ev X} {v : ℝ → X} (hle : B.t ≤ C.t)
    (hint : IntervalIntegrable v volume B.t C.t) (hv : ∀ t ∈ Set.Icc B.t C.t, ‖v t‖ ≤ β)
    (hdisp : C.x - B.x = ∫ t in B.t..C.t, v t) :
    Path β 1 1 B C (fun t => ‖v t‖) (fun _ => 1) where
  le := hle
  wint := hint.norm
  nmeas := aestronglyMeasurable_const
  speed t ht := ⟨norm_nonneg _, hv t ht⟩
  lapse _ _ := ⟨le_rfl, le_rfl⟩
  len := by
    rw [dist_comm, dist_eq_norm, hdisp]
    exact intervalIntegral.norm_integral_le_integral_norm hle

end Flat

section Raft
variable {E Srv σ L R V X : Type*} [PartialOrder E] [Fintype Srv] [MetricSpace X]
variable {Y : LogExec E σ L R V}

/-- What the clocks guarantee for one read whose leader waited from `A` and one voter that waits
from `B` to `C`, in coordinates of a static spacetime. -/
def Timed (βL βV loL hiV ρ T T' : ℝ) (A D C : Ev X) : Prop :=
  ∃ hiL loV B wL NL wV NV, 0 < loV ∧ A ≤ B ∧
    Path βL loL hiL A D wL NL ∧ Path βV loV hiV B C wV NV ∧
    T ≤ (1 + ρ) * properTime B C wV NV ∧ (1 - ρ) * properTime A D wL NL < T'

variable {βL βV loL hiV ρ T T' : ℝ}

/-- **Theorem 1 with Proposition 2.** `φ r` gives static coordinates for the events around read `r`
(for flat spacetime, any inertial frame). ReadIndex reads need no clock. If the timers obey the
rule, the history is R3-linearizable. -/
theorem raft_timer_rule [Finite R] (Z : Voters (Srv := Srv) Y)
    (hL0 : 0 ≤ βL) (hL1 : βL < 1) (hV0 : 0 ≤ βV) (hV1 : βV < 1) (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1)
    (hlo : 0 < loL) (φ : R → E ↪o Ev X)
    (hrule : T' ≤ (1 - ρ) / (1 + ρ) * (loL / hiV) * (T / (k βL * k βV)))
    (hidx : ∀ r, ¬ Z.Lease r → ∀ v ∈ Z.quorum r, v ≠ Z.ldr r → Y.check r ≤ Z.ack r v)
    (hlease : ∀ r, Z.Lease r → ∀ v ∈ Z.quorum r, v ≠ Z.ldr r →
      ∃ A, Timed βL βV loL hiV ρ T T' A (φ r (Y.check r)) (φ r (Z.expiry r v))) :
    R3 Y.m Y.h := by
  refine Z.theorem1 fun r v hq hl => ?_
  unfold Voters.free
  split_ifs with hL
  · obtain ⟨A, hiL, loV, B, wL, NL, wV, NV, hloV, hAB, pL, pV, hv, hd⟩ := hlease r hL v hq hl
    rw [← (φ r).le_iff_le]
    exact prop2 hL0 hL1 hV0 hV1 hρ0 hρ1 hlo hloV hAB pL pV hv hd hrule
  · exact hidx r hL v hq hl

/-- **Theorem 1 (weak form) with Proposition 3 (1).** With the milder rule, one order agrees with
everything that a signal could reveal. For ReadIndex reads the check strictly precedes every
acknowledgement. -/
theorem raft_timer_rule_weak [Finite R] (Z : Voters (Srv := Srv) Y)
    (hL0 : 0 ≤ βL) (hL1 : βL < 1) (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1)
    (hlo : 0 < loL) (φ : R → E ↪o Ev X)
    (hrule : T' ≤ (1 - ρ) / (1 + ρ) * (loL / hiV) * (T * slow βL))
    (hidx : ∀ r, ¬ Z.Lease r → ∀ v ∈ Z.quorum r, v ≠ Z.ldr r → Y.check r < Z.ack r v)
    (hlease : ∀ r, Z.Lease r → ∀ v ∈ Z.quorum r, v ≠ Z.ldr r →
      ∃ A, Timed βL βV loL hiV ρ T T' A (φ r (Y.check r)) (φ r (Z.expiry r v))) :
    CausalLin Y.m Y.h := by
  refine Z.theorem1_weak fun r v hq hl => ?_
  unfold Voters.free
  split_ifs with hL
  · obtain ⟨A, hiL, loV, B, wL, NL, wV, NV, hloV, hAB, pL, pV, hv, hd⟩ := hlease r hL v hq hl
    rw [← (φ r).le_iff_le]
    exact prop3_1 hL0 hL1 hρ0 hρ1 hlo hloV hAB pL pV hv hd hrule
  · exact (hidx r hL v hq hl).not_ge

/-- **Commit-gated leases.** Voters withhold nothing. Instead a new leader, which holds the entry
that started the lease, waits until its own clock has advanced by `T` since it received that entry
or a later one, before it commits. The same rule is enough. -/
theorem commit_gated_timer_rule [Finite R]
    (hL0 : 0 ≤ βL) (hL1 : βL < 1) (hV0 : 0 ≤ βV) (hV1 : βV < 1) (hρ0 : 0 ≤ ρ) (hρ1 : ρ < 1)
    (hlo : 0 < loL) (φ : R → E ↪o Ev X)
    (hrule : T' ≤ (1 - ρ) / (1 + ρ) * (loL / hiV) * (T / (k βL * k βV)))
    (hwait : ∀ r t K, Y.Acts t K → Y.rterm r < t → ∃ C, C ≤ K ∧
      ∃ A, Timed βL βV loL hiV ρ T T' A (φ r (Y.check r)) (φ r C)) :
    R3 Y.m Y.h := by
  refine Y.gate_R3 fun r t K hK ht => ?_
  obtain ⟨C, hCK, A, hiL, loV, B, wL, NL, wV, NV, hloV, hAB, pL, pV, hv, hd⟩ := hwait r t K hK ht
  refine le_trans ?_ hCK
  rw [← (φ r).le_iff_le]
  exact prop2 hL0 hL1 hV0 hV1 hρ0 hρ1 hlo hloV hAB pL pV hv hd hrule

end Raft
end RaftLease
