/-
Raft with reads that skip the log. Three layers:

* `LogExec` lists what is ASSUMED about the log and about reads (H1, H2). `Gate` is the one property
  that reads need: every read is checked in the causal past of every commit by a later leader.
  `LogExec.gate_R3` and `LogExec.weakGate_causalLin` are PROVED from it.
* `Voters` lists what is ASSUMED about elections and voters (H3). It covers lease reads and ReadIndex
  reads, in any mixture. `Voters.theorem1` is Theorem 1 of the paper.
* `Gate` itself can also be enforced by a new leader that waits before it commits
  (see `commit_gated_timer_rule` in `Spacetime.lean`).

Written by an AI agent (Claude Code); checked by Lean, not by a person.
-/
import RaftLease.History

namespace RaftLease

variable {E Srv σ L R V : Type*}

/-- State after the first `i` committed entries. Entries without a client operation are no-ops. -/
def prefixState (m : Machine σ L R V) (client : ℕ → Option L) : ℕ → σ
  | 0 => m.init
  | i + 1 => match client i with
    | some l => m.step (prefixState m client i) l
    | none => prefixState m client i

/-- One execution of Raft with reads that skip the log, described by its events. `R` contains only
the reads that were served. -/
structure LogExec (E σ L R V : Type*) [PartialOrder E] where
  m : Machine σ L R V
  h : History E L R V
  /-- length of the committed log, and the term and client operation of each entry -/
  n : ℕ
  term : ℕ → ℕ
  client : ℕ → Option L
  /-- `OnLeader t e`: event `e` happens at the leader of term `t` while it is leader -/
  OnLeader : ℕ → E → Prop
  /-- number of log entries that the leader of term `t` knows to be committed at `e` -/
  commit : ℕ → E → ℕ
  -- H1: log rules
  inv_le_resp : ∀ o e, h.resp o = some e → h.inv o ≤ e
  term_mono : ∀ i j, i ≤ j → j < n → term i ≤ term j
  /-- each client operation is in the committed log at most once (duplicates are filtered) -/
  client_inj : ∀ i j l, i < n → j < n → client i = some l → client j = some l → i = j
  commit_le : ∀ t K, OnLeader t K → commit t K ≤ n
  leader_worldline : ∀ t a b, OnLeader t a → OnLeader t b → a ≤ b ∨ b ≤ a
  commit_mono : ∀ t a b, OnLeader t a → OnLeader t b → a ≤ b → commit t a ≤ commit t b
  entry_after_inv : ∀ t K i l, OnLeader t K → i < commit t K → client i = some l →
    h.inv (.log l) ≤ K
  /-- A logged operation is answered after some leader committed its entry. A leader commits only by
  counting replicas of an entry of its own term, so an entry of that term is committed as well. -/
  log_resp : ∀ l e, h.resp (.log l) = some e → ∃ i, i < n ∧ client i = some l ∧
    h.out (.log l) = m.outL (prefixState m client i) l ∧
    ∃ t K, OnLeader t K ∧ i < commit t K ∧ (∃ j, j < commit t K ∧ term j = t) ∧ K ≤ e
  /-- Leader Completeness: entries committed in term `s` come before all entries of later terms -/
  leader_completeness : ∀ s t K i j, OnLeader s K → i < commit s K → s < t →
    j < n → term j = t → i < j
  -- H2: how a read is served
  rterm : R → ℕ
  /-- the event at which the leader looks up its commit index (and, for a lease read, its clock) -/
  check : R → E
  /-- the event at which it queries the state machine -/
  query : R → E
  /-- number of log entries applied to the state machine at `query` -/
  seen : R → ℕ
  check_on : ∀ r, OnLeader (rterm r) (check r)
  query_on : ∀ r, OnLeader (rterm r) (query r)
  inv_check : ∀ r, h.inv (.read r) ≤ check r
  check_query : ∀ r, check r ≤ query r
  query_resp : ∀ r e, h.resp (.read r) = some e → query r ≤ e
  own_term : ∀ r, ∃ j, j < commit (rterm r) (check r) ∧ term j = rterm r
  no_later_term : ∀ r j, j < commit (rterm r) (query r) → term j ≤ rterm r
  seen_ge : ∀ r, commit (rterm r) (check r) ≤ seen r
  seen_le : ∀ r, seen r ≤ commit (rterm r) (query r)
  read_out : ∀ r, h.out (.read r) = m.query (prefixState m client (seen r)) r

namespace LogExec
variable [PartialOrder E] (X : LogExec E σ L R V)

/-- At `K` the leader of term `t` has committed an entry of its own term. -/
def Acts (t : ℕ) (K : E) : Prop := X.OnLeader t K ∧ ∃ j, j < X.commit t K ∧ X.term j = t

/-- Every read is checked in the causal past of everything that a later leader does once it has
committed an entry of its own term. -/
def Gate : Prop := ∀ r t K, X.Acts t K → X.rterm r < t → X.check r ≤ K

/-- No later leader has committed an entry of its own term in the causal past of a check. -/
def WeakGate : Prop := ∀ r t K, X.Acts t K → X.rterm r < t → ¬ K ≤ X.check r

theorem seen_le_n (r : R) : X.seen r ≤ X.n :=
  (X.seen_le r).trans (X.commit_le _ _ (X.query_on r))

theorem own_seen (r : R) : ∃ j, j < X.seen r ∧ X.term j = X.rterm r := by
  obtain ⟨j, hj, h⟩ := X.own_term r
  exact ⟨j, hj.trans_le (X.seen_ge r), h⟩

theorem seen_pos (r : R) : 0 < X.seen r := by
  obtain ⟨j, hj, _⟩ := X.own_seen r
  omega

theorem acts_check (r : R) : X.Acts (X.rterm r) (X.check r) := ⟨X.check_on r, X.own_term r⟩

/-- The last entry visible to a read has the term of the leader that served it. -/
theorem last_term (r : R) : X.term (X.seen r - 1) = X.rterm r := by
  obtain ⟨j, hj, hjt⟩ := X.own_seen r
  have hn := X.seen_le_n r
  have hq := X.seen_le r
  apply le_antisymm
  · exact X.no_later_term r _ (by omega)
  · rw [← hjt]; exact X.term_mono _ _ (by omega) (by omega)

theorem rterm_le_of_seen_le {r r' : R} (hp : X.seen r ≤ X.seen r') : X.rterm r ≤ X.rterm r' := by
  have := X.seen_pos r
  have := X.seen_le_n r'
  rw [← X.last_term r, ← X.last_term r']
  exact X.term_mono _ _ (by omega) (by omega)

/-- On one leader, an event that knows fewer entries than the other comes first. -/
theorem before_of_commit_lt {t : ℕ} {a b : E} (ha : X.OnLeader t a) (hb : X.OnLeader t b)
    (h : X.commit t a < X.commit t b) : a ≤ b := by
  rcases X.leader_worldline _ _ _ ha hb with h1 | h1
  · exact h1
  · exact absurd (X.commit_mono _ _ _ hb ha h1) (by omega)

/-- Case 1: both operations are in the log. -/
theorem case_log_log {i j : ℕ} {a b : L} {e : E} (hij : i ≤ j) (hj : j < X.n)
    (ha : X.client i = some a) (hb : X.client j = some b) (he : X.h.resp (.log b) = some e) :
    X.h.inv (.log a) ≤ e := by
  obtain ⟨j', hj', hb', _, t, K, hK, hlt, _, hKe⟩ := X.log_resp b e he
  obtain rfl := X.client_inj j j' b hj hj' hb hb'
  exact (X.entry_after_inv t K i a hK (by omega) ha).trans hKe

/-- Case 2: a logged operation before a read. -/
theorem case_log_read {i : ℕ} {a : L} {r : R} {e : E} (hi : i < X.seen r)
    (ha : X.client i = some a) (he : X.h.resp (.read r) = some e) : X.h.inv (.log a) ≤ e :=
  (X.entry_after_inv _ _ i a (X.query_on r) (hi.trans_le (X.seen_le r)) ha).trans
    (X.query_resp r e he)

/-- Case 3: a read before a logged operation. The operation was committed at some `K` that comes
after the check on the same worldline, or belongs to a later leader. -/
theorem case_read_log {j : ℕ} {r : R} {b : L} {e : E} (hr : X.seen r ≤ j)
    (hj : j < X.n) (hb : X.client j = some b) (he : X.h.resp (.log b) = some e) :
    ∃ s K, X.Acts s K ∧ K ≤ e ∧ ((s = X.rterm r ∧ X.check r ≤ K ∧ ¬ K ≤ X.check r) ∨
      X.rterm r < s) := by
  obtain ⟨j', hj', hb', _, s, K, hK, hlt, hown, hKe⟩ := X.log_resp b e he
  obtain rfl := X.client_inj j j' b hj hj' hb hb'
  refine ⟨s, K, ⟨hK, hown⟩, hKe, ?_⟩
  have hc := X.seen_ge r
  rcases lt_trichotomy s (X.rterm r) with hs | hs | hs
  · obtain ⟨i, hi, hit⟩ := X.own_seen r
    have := X.leader_completeness s _ K j i hK hlt hs (by have := X.seen_le_n r; omega) hit
    omega
  · subst hs
    refine Or.inl ⟨rfl, X.before_of_commit_lt (X.check_on r) hK (by omega), fun h => ?_⟩
    have := X.commit_mono _ _ _ hK (X.check_on r) h
    omega
  · exact Or.inr hs

/-- Reads at one position, listed in the order in which their leader checked them. -/
theorem exists_readsAt [Finite R] (p : ℕ) : ∃ l : List R, l.Nodup ∧ (∀ r, r ∈ l ↔ X.seen r = p) ∧
    l.Pairwise fun a b => X.check a ≤ X.check b := by
  classical
  have := Fintype.ofFinite R
  obtain ⟨T, hT, hle⟩ := exists_refines (E := E)
  have := hT
  let l0 : List R := (Finset.univ.filter fun r => X.seen r = p).toList
  let le' : R → R → Bool := fun a b => decide (T (X.check a) (X.check b))
  have hs : (l0.mergeSort le').Pairwise fun a b => le' a b = true := by
    apply List.pairwise_mergeSort
    · intro a b c h1 h2
      simp only [le', decide_eq_true_eq] at *
      exact trans_of T h1 h2
    · intro a b
      simpa [le'] using total_of T (X.check a) (X.check b)
  have hmem : ∀ r, r ∈ l0.mergeSort le' ↔ X.seen r = p := by
    intro r; rw [(List.mergeSort_perm l0 le').mem_iff]; simp [l0]
  refine ⟨l0.mergeSort le', (List.mergeSort_perm l0 le').nodup_iff.2 (Finset.nodup_toList _),
    hmem, ?_⟩
  refine List.Pairwise.imp_of_mem ?_ hs
  intro a b ha hb hab
  simp only [le', decide_eq_true_eq] at hab
  have hpa := (hmem a).1 ha
  have hpb := (hmem b).1 hb
  have ht : X.rterm a = X.rterm b := by rw [← X.last_term a, ← X.last_term b, hpa, hpb]
  have hb' := X.check_on b
  rw [← ht] at hb'
  rcases X.leader_worldline _ _ _ (X.check_on a) hb' with h1 | h1
  · exact h1
  · exact (antisymm_of T hab (hle _ _ h1)).le

section Linearization
variable (reads : ℕ → List R)

/-- Entry `i` of the log, followed by the reads that see exactly the entries up to `i`. -/
def chunk (i : ℕ) : List (Op L R) :=
  (X.client i).toList.map Op.log ++ (reads (i + 1)).map Op.read

def lin (k : ℕ) : List (Op L R) := (List.range k).flatMap (X.chunk reads)

variable {reads}

theorem mem_chunk {i : ℕ} {o : Op L R} : o ∈ X.chunk reads i ↔
    (∃ l, X.client i = some l ∧ o = .log l) ∨ (∃ r ∈ reads (i + 1), o = .read r) := by
  simp only [chunk, List.mem_append, List.mem_map, Option.mem_toList]
  constructor
  · rintro (⟨l, h, rfl⟩ | ⟨r, h, rfl⟩)
    · exact Or.inl ⟨l, h, rfl⟩
    · exact Or.inr ⟨r, h, rfl⟩
  · rintro (⟨l, h, rfl⟩ | ⟨r, h, rfl⟩)
    · exact Or.inl ⟨l, h, rfl⟩
    · exact Or.inr ⟨r, h, rfl⟩

end Linearization

theorem run_append (m : Machine σ L R V) (s : σ) (A B : List (Op L R)) :
    m.run s (A ++ B) = m.run (m.run s A) B := by
  induction A generalizing s with
  | nil => rfl
  | cons x t ih => cases x <;> simp [Machine.run, ih]

omit [PartialOrder E] in
theorem legal_append (m : Machine σ L R V) (h : History E L R V) (s : σ) (A B : List (Op L R)) :
    m.Legal h s (A ++ B) ↔ m.Legal h s A ∧ m.Legal h (m.run s A) B := by
  induction A generalizing s with
  | nil => simp [Machine.Legal, Machine.run]
  | cons x t ih => cases x <;> simp [Machine.Legal, Machine.run, ih, and_assoc]

omit [PartialOrder E] in
theorem reads_legal (m : Machine σ L R V) (h : History E L R V) (s : σ) (rs : List R)
    (hr : ∀ r ∈ rs, h.out (.read r) = m.query s r) :
    m.Legal h s (rs.map Op.read) ∧ m.run s (rs.map Op.read) = s := by
  induction rs with
  | nil => simp [Machine.Legal, Machine.run]
  | cons r t ih =>
    have := ih fun x hx => hr x (List.mem_cons_of_mem _ hx)
    exact ⟨⟨fun _ => hr r List.mem_cons_self, this.1⟩, this.2⟩

theorem lin_legal {reads : ℕ → List R} (hreads : ∀ p r, r ∈ reads p → X.seen r = p) (k : ℕ)
    (hk : k ≤ X.n) : X.m.Legal X.h X.m.init (X.lin reads k) ∧
      X.m.run X.m.init (X.lin reads k) = prefixState X.m X.client k := by
  induction k with
  | zero => simp [lin, Machine.Legal, Machine.run, prefixState]
  | succ k ih =>
    obtain ⟨h1, h2⟩ := ih (by omega)
    have hr := reads_legal X.m X.h (prefixState X.m X.client (k + 1)) (reads (k + 1))
      (fun r hr => by rw [X.read_out r]; have := hreads _ _ hr; rw [this])
    have e : X.lin reads (k + 1) = X.lin reads k ++ X.chunk reads k := by
      simp [lin, List.range_succ]
    rw [e, legal_append, run_append, h2]
    cases hcl : X.client k with
    | none =>
      have hp : prefixState X.m X.client (k + 1) = prefixState X.m X.client k := by
        simp [prefixState, hcl]
      rw [hp] at hr
      simp only [chunk, hcl, Option.toList_none, List.map_nil, List.nil_append, hp]
      exact ⟨⟨h1, hr.1⟩, hr.2⟩
    | some l =>
      have hp : prefixState X.m X.client (k + 1) = X.m.step (prefixState X.m X.client k) l := by
        simp [prefixState, hcl]
      rw [hp] at hr
      simp only [chunk, hcl, Option.toList_some, List.map_cons, List.map_nil, List.cons_append,
        List.nil_append, hp, Machine.Legal, Machine.run]
      refine ⟨⟨h1, fun hs => ?_, hr.1⟩, hr.2⟩
      obtain ⟨e, he⟩ := Option.isSome_iff_exists.1 hs
      obtain ⟨j, hj, hjl, hout, _⟩ := X.log_resp l e he
      obtain rfl := X.client_inj k j l (by omega) hj hcl hjl
      exact hout

/-- The order used by both theorems: log order, with every read after the last entry it saw. It is
a legal sequential history with every completed operation, and pairs of operations in it fall into
the four cases above. -/
theorem exists_lin [Finite R] (P : Op L R → Op L R → Prop)
    (ll : ∀ i j a b, i < j → j < X.n → X.client i = some a → X.client j = some b →
      P (.log a) (.log b))
    (lr : ∀ i a r, i < X.seen r → X.client i = some a → P (.log a) (.read r))
    (rl : ∀ j r b, X.seen r ≤ j → j < X.n → X.client j = some b → P (.read r) (.log b))
    (rr : ∀ r r', X.seen r < X.seen r' → P (.read r) (.read r'))
    (same : ∀ r r', X.seen r = X.seen r' → X.check r ≤ X.check r' → P (.read r) (.read r')) :
    ∃ S : List (Op L R), S.Nodup ∧ (∀ o, (X.h.resp o).isSome → o ∈ S) ∧
      X.m.Legal X.h X.m.init S ∧ S.Pairwise P := by
  choose reads hnd hmem hsorted using X.exists_readsAt
  have hrd : ∀ p r, r ∈ reads p → X.seen r = p := fun p r hr => (hmem p r).1 hr
  refine ⟨X.lin reads X.n, ?_, ?_, (X.lin_legal hrd X.n le_rfl).1, ?_⟩
  · -- no repetition
    rw [lin, List.Nodup, List.pairwise_flatMap]
    constructor
    · intro i _
      rw [chunk, List.pairwise_append]
      refine ⟨?_, ?_, ?_⟩
      · cases X.client i <;> simp
      · exact List.Pairwise.map _ (fun a b hab h => hab (by injection h)) (hnd (i + 1))
      · intro a ha b hb
        obtain ⟨l, _, rfl⟩ := List.mem_map.1 ha
        obtain ⟨r, _, rfl⟩ := List.mem_map.1 hb
        simp
    · refine List.Pairwise.imp_of_mem ?_ List.pairwise_lt_range
      intro i j hi hj hij x hx y hy hxy
      subst hxy
      rw [List.mem_range] at hi hj
      rcases (X.mem_chunk).1 hx with ⟨l, h1, rfl⟩ | ⟨r, h1, rfl⟩ <;>
        rcases (X.mem_chunk).1 hy with ⟨l', h2, h3⟩ | ⟨r', h2, h3⟩
      · injection h3 with h3; subst h3
        exact absurd (X.client_inj i j l hi hj h1 h2) (by omega)
      · cases h3
      · cases h3
      · injection h3 with h3; subst h3
        have := hrd _ _ h1; have := hrd _ _ h2; omega
  · -- every completed operation is present
    rintro (l | r) ho
    · obtain ⟨e, he⟩ := Option.isSome_iff_exists.1 ho
      obtain ⟨i, hi, hil, _⟩ := X.log_resp l e he
      exact List.mem_flatMap.2 ⟨i, List.mem_range.2 hi, (X.mem_chunk).2 (Or.inl ⟨l, hil, rfl⟩)⟩
    · have h1 := X.seen_pos r
      have h2 := X.seen_le_n r
      refine List.mem_flatMap.2 ⟨X.seen r - 1, List.mem_range.2 (by omega),
        (X.mem_chunk).2 (Or.inr ⟨r, (hmem _ r).2 (by omega), rfl⟩)⟩
  · -- pairs
    rw [lin, List.pairwise_flatMap]
    constructor
    · intro i hi
      rw [List.mem_range] at hi
      rw [chunk, List.pairwise_append]
      refine ⟨?_, ?_, ?_⟩
      · cases X.client i <;> simp
      · refine List.Pairwise.map _ (fun a b hab => hab) (List.Pairwise.imp_of_mem ?_ (hsorted (i + 1)))
        intro a b ha hb hab
        exact same a b ((hrd _ _ ha).trans (hrd _ _ hb).symm) hab
      · intro a ha b hb
        obtain ⟨l, hl, rfl⟩ := List.mem_map.1 ha
        obtain ⟨r, hr, rfl⟩ := List.mem_map.1 hb
        exact lr i l r (by have := hrd _ _ hr; omega) (Option.mem_toList.1 hl)
    · refine List.Pairwise.imp_of_mem ?_ List.pairwise_lt_range
      intro i j hi hj hij x hx y hy
      rw [List.mem_range] at hi hj
      rcases (X.mem_chunk).1 hx with ⟨l, h1, rfl⟩ | ⟨r, h1, rfl⟩ <;>
        rcases (X.mem_chunk).1 hy with ⟨l', h2, rfl⟩ | ⟨r', h2, rfl⟩
      · exact ll i j l l' hij hj h1 h2
      · exact lr i l r' (by have := hrd _ _ h2; omega) h1
      · exact rl j r l' (by have := hrd _ _ h1; omega) hj h2
      · exact rr r r' (by have := hrd _ _ h1; have := hrd _ _ h2; omega)

/-- **General theorem, strong form.** If every read is checked in the causal past of every commit by
a later leader, the history has one linearization that is valid for all observers. -/
theorem gate_R3 [Finite R] (hg : X.Gate) : R3 X.m X.h := by
  obtain ⟨S, hnd, hall, hleg, hP⟩ := X.exists_lin
    (fun x y => ∀ e, X.h.resp y = some e → X.h.inv x ≤ e)
    (fun i j a b hij hj ha hb e he => X.case_log_log hij.le hj ha hb he)
    (fun i a r hi ha e he => X.case_log_read hi ha he)
    (fun j r b hr hj hb e he => by
      obtain ⟨s, K, hK, hKe, ⟨_, h, _⟩ | h⟩ := X.case_read_log hr hj hb he
      · exact ((X.inv_check r).trans h).trans hKe
      · exact ((X.inv_check r).trans (hg r s K hK h)).trans hKe)
    (fun r r' hp e he => by
      refine ((X.inv_check r).trans ?_).trans (X.query_resp r' e he)
      rcases (X.rterm_le_of_seen_le hp.le).lt_or_eq with hs | hs
      · exact (hg r _ _ (X.acts_check r') hs).trans (X.check_query r')
      · have h' := X.query_on r'
        rw [← hs] at h'
        refine X.before_of_commit_lt (X.check_on r) h' ?_
        have h1 := X.seen_ge r
        have h2 := X.seen_le r'
        rw [← hs] at h2
        omega)
    (fun r r' _ hle e he =>
      (((X.inv_check r).trans hle).trans (X.check_query r')).trans (X.query_resp r' e he))
  exact r3_of_causal X.inv_le_resp hnd hall hleg hP

/-- **General theorem, weak form.** If no commit by a later leader is in the causal past of a check,
one order agrees with everything that a signal could reveal, for reads and writes alike. -/
theorem weakGate_causalLin [Finite R] (hg : X.WeakGate) : CausalLin X.m X.h := by
  obtain ⟨S, hnd, hall, hleg, hP⟩ := X.exists_lin
    (fun x y => ∀ e, X.h.resp y = some e → e ≤ X.h.inv x → e = X.h.inv x)
    (fun i j a b hij hj ha hb e he hle => le_antisymm hle (X.case_log_log hij.le hj ha hb he))
    (fun i a r hi ha e he hle => le_antisymm hle (X.case_log_read hi ha he))
    (fun j r b hr hj hb e he hle => by
      exfalso
      obtain ⟨s, K, hK, hKe, ⟨_, _, h⟩ | h⟩ := X.case_read_log hr hj hb he
      · exact h ((hKe.trans hle).trans (X.inv_check r))
      · exact hg r s K hK h ((hKe.trans hle).trans (X.inv_check r)))
    (fun r r' hp e he hle => by
      exfalso
      have hD : X.query r' ≤ X.check r := ((X.query_resp r' e he).trans hle).trans (X.inv_check r)
      rcases (X.rterm_le_of_seen_le hp.le).lt_or_eq with hs | hs
      · exact hg r _ _ (X.acts_check r') hs ((X.check_query r').trans hD)
      · have h' := X.query_on r'
        rw [← hs] at h'
        have h0 := X.commit_mono _ _ _ h' (X.check_on r) hD
        have h1 := X.seen_ge r
        have h2 := X.seen_le r'
        rw [← hs] at h2
        omega)
    (fun r r' _ hle e he h => le_antisymm h
      ((((X.inv_check r).trans hle).trans (X.check_query r')).trans (X.query_resp r' e he)))
  exact causalLin_of_pairwise X.inv_le_resp hnd hall hleg hP

end LogExec

/-- H3: elections, and voters that wait after they acknowledge a leader. A read is either a lease
read (`Lease r`) or a ReadIndex read. -/
structure Voters [PartialOrder E] [Fintype Srv] (X : LogExec E σ L R V) where
  /-- server `v` votes in term `t` at the given event (a candidate votes for itself) -/
  VoteAt : Srv → ℕ → E → Prop
  election : ∀ t e, X.OnLeader t e → ∃ votes : Finset Srv, Fintype.card Srv < 2 * votes.card ∧
    ∀ v ∈ votes, ∃ a, VoteAt v t a ∧ a ≤ e
  ldr : R → Srv
  /-- a majority that acknowledged the leader in its term, for the round that the read relies on -/
  quorum : R → Finset Srv
  quorum_majority : ∀ r, Fintype.card Srv < 2 * (quorum r).card
  /-- the serving leader votes in a later term only after it has stopped serving -/
  leader_vote : ∀ r t a, VoteAt (ldr r) t a → X.rterm r < t → X.check r < a
  ack : R → Srv → E
  /-- acknowledging in term `rterm r` excludes an earlier vote in a later term -/
  vote_after_ack : ∀ r v t a, v ∈ quorum r → v ≠ ldr r → VoteAt v t a → X.rterm r < t →
    ack r v ≤ a
  Lease : R → Prop
  expiry : R → Srv → E
  /-- lease reads only: no vote in a later term between the acknowledgement and the expiry -/
  withhold : ∀ r, Lease r → ∀ v t a, v ∈ quorum r → v ≠ ldr r → VoteAt v t a → X.rterm r < t →
    ack r v ≤ a → expiry r v ≤ a

namespace Voters
variable [PartialOrder E] [Fintype Srv] {X : LogExec E σ L R V} (Y : Voters (Srv := Srv) X)

/-- From when on voter `v` may help a later leader, as far as read `r` can tell. -/
noncomputable def free (r : R) (v : Srv) : E := by
  classical exact if Y.Lease r then Y.expiry r v else Y.ack r v

theorem free_le_vote {r : R} {v : Srv} {t : ℕ} {a : E} (hq : v ∈ Y.quorum r) (hl : v ≠ Y.ldr r)
    (hv : Y.VoteAt v t a) (ht : X.rterm r < t) : Y.free r v ≤ a := by
  have h := Y.vote_after_ack r v t a hq hl hv ht
  unfold free
  split_ifs with hL
  · exact Y.withhold r hL v t a hq hl hv ht h
  · exact h

/-- Condition (1) of the paper. For a ReadIndex read `free` is the acknowledgement, and the check
comes before the heartbeat that is acknowledged, so the condition holds by construction. -/
def LeaseCausal : Prop := ∀ r, ∀ v ∈ Y.quorum r, v ≠ Y.ldr r → X.check r ≤ Y.free r v

/-- The weaker condition: no voter is free again in the causal past of the check. -/
def NotRevealed : Prop := ∀ r, ∀ v ∈ Y.quorum r, v ≠ Y.ldr r → ¬ Y.free r v ≤ X.check r

theorem majorities_meet [DecidableEq Srv] {A B : Finset Srv} (hA : Fintype.card Srv < 2 * A.card)
    (hB : Fintype.card Srv < 2 * B.card) : ∃ v, v ∈ A ∧ v ∈ B := by
  by_contra hne
  push Not at hne
  have hd : Disjoint A B := Finset.disjoint_left.2 hne
  have := Finset.card_le_univ (A ∪ B)
  rw [Finset.card_union_of_disjoint hd] at this
  omega

/-- A later leader has the vote of some member of the read's quorum. -/
theorem common_voter {r : R} {t : ℕ} {K : E} (hK : X.OnLeader t K) (ht : X.rterm r < t) :
    (X.check r < K) ∨ ∃ v ∈ Y.quorum r, v ≠ Y.ldr r ∧ Y.free r v ≤ K := by
  classical
  obtain ⟨votes, hmaj, hv⟩ := Y.election t K hK
  obtain ⟨v, hvq, hvv⟩ := majorities_meet (Y.quorum_majority r) hmaj
  obtain ⟨a, hva, haK⟩ := hv v hvv
  by_cases hl : v = Y.ldr r
  · subst hl; exact Or.inl ((Y.leader_vote r t a hva ht).trans_le haK)
  · exact Or.inr ⟨v, hvq, hl, (Y.free_le_vote hvq hl hva ht).trans haK⟩

theorem gate (hc : Y.LeaseCausal) : X.Gate := fun r t K hK ht => by
  rcases Y.common_voter hK.1 ht with h | ⟨v, hq, hl, h⟩
  · exact h.le
  · exact (hc r v hq hl).trans h

theorem weakGate (hc : Y.NotRevealed) : X.WeakGate := fun r t K hK ht hle => by
  rcases Y.common_voter hK.1 ht with h | ⟨v, hq, hl, h⟩
  · exact h.not_ge hle
  · exact hc r v hq hl (h.trans hle)

/-- **Theorem 1.** If every lease read is in the causal past of the expiry of every timer in its
quorum, the history has one linearization that is valid for all observers. -/
theorem theorem1 [Finite R] (hc : Y.LeaseCausal) : R3 X.m X.h := X.gate_R3 (Y.gate hc)

/-- **Theorem 1, weak form.** If no timer expiry is in the causal past of a lease read, one order
agrees with everything that a signal could reveal. -/
theorem theorem1_weak [Finite R] (hc : Y.NotRevealed) : CausalLin X.m X.h :=
  X.weakGate_causalLin (Y.weakGate hc)

/-- **Theorem 1 with fewer voters.** The proof needs less than condition (1): every majority must
contain the serving leader or a voter of the quorum that satisfies it. -/
theorem theorem1_majority [Finite R] (hc : ∀ r, ∀ M : Finset Srv, Fintype.card Srv < 2 * M.card →
    Y.ldr r ∈ M ∨ ∃ v ∈ M, v ∈ Y.quorum r ∧ v ≠ Y.ldr r ∧ X.check r ≤ Y.free r v) : R3 X.m X.h :=
  X.gate_R3 fun r t K hK ht => by
    obtain ⟨votes, hmaj, hv⟩ := Y.election t K hK.1
    rcases hc r votes hmaj with hl | ⟨v, hvv, hq, hl, h⟩
    · obtain ⟨a, ha, haK⟩ := hv _ hl
      exact ((Y.leader_vote r t a ha ht).trans_le haK).le
    · obtain ⟨a, ha, haK⟩ := hv v hvv
      exact (h.trans (Y.free_le_vote hq hl ha ht)).trans haK

include Y in
/-- With two servers a later leader needs the old leader's own vote, so no lease condition is needed. -/
theorem two_servers [Finite R] (h2 : Fintype.card Srv = 2) : R3 X.m X.h :=
  Y.theorem1_majority fun r M hM => by
    have : M = Finset.univ := Finset.eq_univ_of_card _ (by have := Finset.card_le_univ M; omega)
    exact Or.inl (this ▸ Finset.mem_univ _)

end Voters
end RaftLease
