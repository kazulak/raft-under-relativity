/-
Relativistic linearizability of finite histories, after Gilbert and Golab (2014) and
Aeini and Golab (2026). Written by an AI agent (Claude Code); checked by Lean, not by a person.
-/
import Mathlib.Order.Extension.Linear
import Mathlib.Data.Fintype.Card
import Mathlib.Data.Finset.Card
import Mathlib.Tactic

namespace RaftLease

/-- An operation is either appended to the log (`L`) or served locally as a lease read (`R`). -/
inductive Op (L R : Type*) where
  | log : L → Op L R
  | read : R → Op L R

/-- A deterministic replicated state machine. Reads do not change the state. -/
structure Machine (σ L R V : Type*) where
  init : σ
  step : σ → L → σ
  outL : σ → L → V
  query : σ → R → V

/-- Invocation event, response event (if any) and returned value of every operation.
`E` is the set of events; its partial order `≤` is physical causality. -/
structure History (E L R V : Type*) where
  inv : Op L R → E
  resp : Op L R → Option E
  out : Op L R → V

variable {E σ L R V : Type*}

/-- State after running a list of operations. -/
def Machine.run (m : Machine σ L R V) : σ → List (Op L R) → σ
  | s, [] => s
  | s, .log l :: t => m.run (m.step s l) t
  | s, .read _ :: t => m.run s t

/-- Every completed operation returned what the sequential machine returns. -/
def Machine.Legal (m : Machine σ L R V) (h : History E L R V) : σ → List (Op L R) → Prop
  | _, [] => True
  | s, .log l :: t =>
      ((h.resp (.log l)).isSome → h.out (.log l) = m.outL s l) ∧ m.Legal h (m.step s l) t
  | s, .read r :: t =>
      ((h.resp (.read r)).isSome → h.out (.read r) = m.query s r) ∧ m.Legal h s t

section
variable [PartialOrder E]

/-- `T` is a total order of all events that refines causality. -/
def Refines (T : E → E → Prop) : Prop := IsLinearOrder E T ∧ ∀ a b, a ≤ b → T a b

/-- `S` is a linearization of `h` for an observer who orders events by `T` (Herlihy and Wing):
no repetition, all completed operations present, legal, and if `a` responds strictly before `b`
is invoked, then `a` comes before `b` in `S`. -/
def Linearizes (m : Machine σ L R V) (h : History E L R V)
    (T : E → E → Prop) (S : List (Op L R)) : Prop :=
  S.Nodup ∧ (∀ o, (h.resp o).isSome → o ∈ S) ∧ m.Legal h m.init S ∧
  ∀ a b e, h.resp a = some e → b ∈ S → T e (h.inv b) → e ≠ h.inv b → [a, b].Sublist S

/-- Linearizable under every total order that refines causality. -/
def R2 (m : Machine σ L R V) (h : History E L R V) : Prop :=
  ∀ T, Refines T → ∃ S, Linearizes m h T S

/-- One linearization that is valid under every total order that refines causality. -/
def R3 (m : Machine σ L R V) (h : History E L R V) : Prop :=
  ∃ S, ∀ T, Refines T → Linearizes m h T S

theorem R3.r2 {m : Machine σ L R V} {h : History E L R V} (H : R3 m h) : R2 m h :=
  fun T hT => H.imp fun _ hS => hS T hT

/-- At least one refining total order exists (Szpilrajn), so `R2` and `R3` are not vacuous. -/
theorem exists_refines : ∃ T : E → E → Prop, Refines T := by
  obtain ⟨s, hs, hle⟩ := extend_partialOrder ((· ≤ ·) : E → E → Prop)
  exact ⟨s, hs, fun a b hab => hle a b hab⟩

/-- If `b` is not in the causal past of `a`, some refining total order puts `a` before `b`. -/
theorem exists_refines_before {a b : E} (hab : ¬ b ≤ a) :
    ∃ T : E → E → Prop, Refines T ∧ T a b := by
  let r : E → E → Prop := fun x y => x ≤ y ∨ (x ≤ a ∧ b ≤ y)
  have : IsPartialOrder E r :=
    { refl := fun x => Or.inl le_rfl
      trans := by
        rintro x y z (h1 | ⟨h1, h2⟩) (h3 | ⟨h3, h4⟩)
        · exact Or.inl (h1.trans h3)
        · exact Or.inr ⟨h1.trans h3, h4⟩
        · exact Or.inr ⟨h1, h2.trans h3⟩
        · exact Or.inr ⟨h1, h4⟩
      antisymm := by
        rintro x y (h1 | ⟨h1, h2⟩) (h3 | ⟨h3, h4⟩)
        · exact le_antisymm h1 h3
        · exact absurd ((h4.trans h1).trans h3) hab
        · exact absurd ((h2.trans h3).trans h1) hab
        · exact absurd (h2.trans h3) hab }
  obtain ⟨s, hs, hle⟩ := extend_partialOrder r
  exact ⟨s, ⟨hs, fun x y hxy => hle x y (Or.inl hxy)⟩, hle a b (Or.inr ⟨le_rfl, le_rfl⟩)⟩

theorem sublist_pair_or {α : Type*} {S : List α} {a b : α} (ha : a ∈ S) (hb : b ∈ S)
    (hne : a ≠ b) : [a, b].Sublist S ∨ [b, a].Sublist S := by
  induction S with
  | nil => simp at ha
  | cons x t ih =>
    rcases List.mem_cons.1 ha with rfl | ha'
    · rcases List.mem_cons.1 hb with rfl | hb'
      · exact absurd rfl hne
      · exact Or.inl (List.Sublist.cons_cons _ (List.singleton_sublist.2 hb'))
    · rcases List.mem_cons.1 hb with rfl | hb'
      · exact Or.inr (List.Sublist.cons_cons _ (List.singleton_sublist.2 ha'))
      · exact (ih ha' hb').imp (fun h => h.cons _) (fun h => h.cons _)

/-- Condition (2) of the paper: whenever `x` precedes `y` in `S`, the invocation of `x` is in the
causal past of the response of `y`. -/
def Causal (h : History E L R V) (S : List (Op L R)) : Prop :=
  S.Pairwise fun x y => ∀ e, h.resp y = some e → h.inv x ≤ e

/-- A legal sequential history that satisfies condition (2) linearizes `h` for every observer. -/
theorem r3_of_causal {m : Machine σ L R V} {h : History E L R V} {S : List (Op L R)}
    (wf : ∀ o e, h.resp o = some e → h.inv o ≤ e) (nd : S.Nodup)
    (all : ∀ o, (h.resp o).isSome → o ∈ S) (leg : m.Legal h m.init S) (hc : Causal h S) :
    R3 m h := by
  refine ⟨S, fun T hT => ⟨nd, all, leg, fun a b e ha hb hT1 hne => ?_⟩⟩
  have := hT.1
  have key : ¬ h.inv b ≤ e := fun hle => hne (antisymm_of T hT1 (hT.2 _ _ hle))
  have hab : a ≠ b := by rintro rfl; exact key (wf _ _ ha)
  rcases sublist_pair_or (all a (by simp [ha])) hb hab with h1 | h1
  · exact h1
  · have := (List.Pairwise.sublist h1 hc)
    simp only [List.pairwise_cons, List.mem_singleton, forall_eq] at this
    exact absurd (this.1 e ha) key

/-- One order that every signal agrees with: if the response of `a` could have been signalled to the
invocation of `b`, then `a` comes before `b`. Weaker than `R2`: nothing is said about operations
that no signal connects. -/
def CausalLin (m : Machine σ L R V) (h : History E L R V) : Prop :=
  ∃ S, Linearizes m h (fun a b => a ≤ b) S

/-- `R3` implies `CausalLin`. -/
theorem R3.causalLin {m : Machine σ L R V} {h : History E L R V} (H : R3 m h) : CausalLin m h := by
  obtain ⟨S, hS⟩ := H
  obtain ⟨T, hT⟩ := exists_refines (E := E)
  obtain ⟨h1, h2, h3, h4⟩ := hS T hT
  exact ⟨S, h1, h2, h3, fun a b e ha hb hab => h4 a b e ha hb (hT.2 _ _ hab)⟩

/-- A legal sequential history is a causal linearization if no operation is listed before one whose
response strictly precedes its invocation. -/
theorem causalLin_of_pairwise {m : Machine σ L R V} {h : History E L R V} {S : List (Op L R)}
    (wf : ∀ o e, h.resp o = some e → h.inv o ≤ e) (nd : S.Nodup)
    (all : ∀ o, (h.resp o).isSome → o ∈ S) (leg : m.Legal h m.init S)
    (hc : S.Pairwise fun x y => ∀ e, h.resp y = some e → e ≤ h.inv x → e = h.inv x) :
    CausalLin m h := by
  refine ⟨S, nd, all, leg, fun a b e ha hb hle hne => ?_⟩
  have hab : a ≠ b := by rintro rfl; exact hne (le_antisymm hle (wf _ _ ha))
  rcases sublist_pair_or (all a (by simp [ha])) hb hab with h1 | h1
  · exact h1
  · have := (List.Pairwise.sublist h1 hc)
    simp only [List.pairwise_cons, List.mem_singleton, forall_eq] at this
    exact absurd (this.1 e ha hle) hne

end
end RaftLease
