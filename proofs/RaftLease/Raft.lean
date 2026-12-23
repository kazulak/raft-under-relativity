/-
Theorem 1 of the paper: Raft with lease reads is R3-linearizable if every lease read is in the
causal past of the event at which each voter of the lease quorum may vote again.

`RaftExec` lists what is ASSUMED about Raft (standard invariants, not proved here).
`theorem1` is what is PROVED from it.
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

/-- One execution of Raft with lease reads, described by its events. -/
structure RaftExec (E Srv σ L R V : Type*) [PartialOrder E] [Fintype Srv] where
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
  /-- server `v` votes in term `t` at the given event (a candidate votes for itself) -/
  VoteAt : Srv → ℕ → E → Prop
  -- H1: log rules
  inv_le_resp : ∀ o e, h.resp o = some e → h.inv o ≤ e
  term_mono : ∀ i j, i ≤ j → j < n → term i ≤ term j
  client_inj : ∀ i j l, i < n → j < n → client i = some l → client j = some l → i = j
  commit_le : ∀ t K, OnLeader t K → commit t K ≤ n
  leader_worldline : ∀ t a b, OnLeader t a → OnLeader t b → a ≤ b ∨ b ≤ a
  commit_mono : ∀ t a b, OnLeader t a → OnLeader t b → a ≤ b → commit t a ≤ commit t b
  entry_after_inv : ∀ t K i l, OnLeader t K → i < commit t K → client i = some l →
    h.inv (.log l) ≤ K
  log_resp : ∀ l e, h.resp (.log l) = some e → ∃ i, i < n ∧ client i = some l ∧
    h.out (.log l) = m.outL (prefixState m client i) l ∧
    ∃ t K, OnLeader t K ∧ i < commit t K ∧ K ≤ e
  /-- Leader Completeness: entries committed in term `s` come before all entries of later terms -/
  leader_completeness : ∀ s t K i j, OnLeader s K → i < commit s K → s < t →
    j < n → term j = t → i < j
  election : ∀ t e, OnLeader t e → ∃ votes : Finset Srv, Fintype.card Srv < 2 * votes.card ∧
    ∀ v ∈ votes, ∃ a, VoteAt v t a ∧ a ≤ e
  -- H2: how a lease read is served (`R` contains only reads that were served)
  rterm : R → ℕ
  served : R → E
  ldr : R → Srv
  quorum : R → Finset Srv
  served_on : ∀ r, OnLeader (rterm r) (served r)
  inv_served : ∀ r, h.inv (.read r) ≤ served r
  served_resp : ∀ r e, h.resp (.read r) = some e → served r ≤ e
  own_term : ∀ r, ∃ j, j < commit (rterm r) (served r) ∧ term j = rterm r
  no_later_term : ∀ r j, j < commit (rterm r) (served r) → term j ≤ rterm r
  read_out : ∀ r, h.out (.read r) = m.query (prefixState m client (commit (rterm r) (served r))) r
  quorum_majority : ∀ r, Fintype.card Srv < 2 * (quorum r).card
  /-- the serving leader votes in a later term only after it has stopped serving -/
  leader_vote : ∀ r t a, VoteAt (ldr r) t a → rterm r < t → served r < a
  -- H3: voters
  ack : R → Srv → E
  expiry : R → Srv → E
  /-- acknowledging in term `rterm r` excludes an earlier vote in a later term -/
  vote_after_ack : ∀ r v t a, v ∈ quorum r → v ≠ ldr r → VoteAt v t a → rterm r < t → ack r v ≤ a
  /-- no vote in a later term between the acknowledgement and the expiry of the timer -/
  withhold : ∀ r v t a, v ∈ quorum r → v ≠ ldr r → VoteAt v t a → rterm r < t → ack r v ≤ a →
    expiry r v ≤ a

namespace RaftExec
variable [PartialOrder E] [Fintype Srv]

/-- Condition (1) of the paper. -/
def LeaseCausal (X : RaftExec E Srv σ L R V) : Prop :=
  ∀ r, ∀ v ∈ X.quorum r, v ≠ X.ldr r → X.served r ≤ X.expiry r v

/-- Number of entries visible to a read. -/
def pfx (X : RaftExec E Srv σ L R V) (r : R) : ℕ := X.commit (X.rterm r) (X.served r)

theorem majorities_meet [DecidableEq Srv] {A B : Finset Srv} (hA : Fintype.card Srv < 2 * A.card)
    (hB : Fintype.card Srv < 2 * B.card) : ∃ v, v ∈ A ∧ v ∈ B := by
  by_contra hne
  push Not at hne
  have hd : Disjoint A B := Finset.disjoint_left.2 hne
  have := Finset.card_le_univ (A ∪ B)
  rw [Finset.card_union_of_disjoint hd] at this
  omega

variable (X : RaftExec E Srv σ L R V)

/-- A lease read is in the causal past of everything done by a leader of a later term. -/
theorem served_le_later (hc : X.LeaseCausal) {r : R} {t : ℕ} {K : E} (hK : X.OnLeader t K)
    (ht : X.rterm r < t) : X.served r ≤ K := by
  classical
  obtain ⟨votes, hmaj, hv⟩ := X.election t K hK
  obtain ⟨v, hvq, hvv⟩ := majorities_meet (X.quorum_majority r) hmaj
  obtain ⟨a, hva, haK⟩ := hv v hvv
  by_cases hl : v = X.ldr r
  · subst hl; exact (X.leader_vote r t a hva ht).le.trans haK
  · have h1 := X.vote_after_ack r v t a hvq hl hva ht
    exact ((hc r v hvq hl).trans (X.withhold r v t a hvq hl hva ht h1)).trans haK

theorem pfx_le (r : R) : X.pfx r ≤ X.n := X.commit_le _ _ (X.served_on r)

theorem pfx_pos (r : R) : 0 < X.pfx r := by
  obtain ⟨j, hj, _⟩ := X.own_term r
  exact lt_of_le_of_lt (Nat.zero_le _) hj

/-- The last entry visible to a read has the term of the leader that served it. -/
theorem last_term (r : R) : X.term (X.pfx r - 1) = X.rterm r := by
  obtain ⟨j, hj, hjt⟩ := X.own_term r
  have hp := X.pfx_pos r
  have hn := X.pfx_le r
  have hj' : j < X.pfx r := hj
  apply le_antisymm
  · exact X.no_later_term r _ (show X.pfx r - 1 < X.pfx r by omega)
  · rw [← hjt]; exact X.term_mono _ _ (by omega) (by omega)

theorem rterm_le_of_pfx_le {r r' : R} (hp : X.pfx r ≤ X.pfx r') : X.rterm r ≤ X.rterm r' := by
  have := X.pfx_pos r
  have := X.pfx_le r'
  rw [← X.last_term r, ← X.last_term r']
  exact X.term_mono _ _ (by omega) (by omega)

/-- Case 1: both operations are in the log. -/
theorem case_log_log {i j : ℕ} {a b : L} {e : E} (hij : i ≤ j) (hj : j < X.n)
    (ha : X.client i = some a) (hb : X.client j = some b) (he : X.h.resp (.log b) = some e) :
    X.h.inv (.log a) ≤ e := by
  obtain ⟨j', hj', hb', _, t, K, hK, hlt, hKe⟩ := X.log_resp b e he
  obtain rfl := X.client_inj j j' b hj hj' hb hb'
  exact (X.entry_after_inv t K i a hK (by omega) ha).trans hKe

/-- Case 2: a logged operation before a read. -/
theorem case_log_read {i : ℕ} {a : L} {r : R} {e : E} (hi : i < X.pfx r)
    (ha : X.client i = some a) (he : X.h.resp (.read r) = some e) : X.h.inv (.log a) ≤ e :=
  (X.entry_after_inv _ _ i a (X.served_on r) hi ha).trans (X.served_resp r e he)

/-- Case 3: a read before a logged operation. This is where the lease condition is needed. -/
theorem case_read_log (hc : X.LeaseCausal) {j : ℕ} {r : R} {b : L} {e : E} (hr : X.pfx r ≤ j)
    (hj : j < X.n) (hb : X.client j = some b) (he : X.h.resp (.log b) = some e) :
    X.h.inv (.read r) ≤ e := by
  obtain ⟨j', hj', hb', _, s, K, hK, hlt, hKe⟩ := X.log_resp b e he
  obtain rfl := X.client_inj j j' b hj hj' hb hb'
  refine ((X.inv_served r).trans ?_).trans hKe
  rcases lt_trichotomy s (X.rterm r) with hs | hs | hs
  · obtain ⟨i, hi, hit⟩ := X.own_term r
    have hi' : i < X.pfx r := hi
    have := X.leader_completeness s _ K j i hK hlt hs (by omega) hit
    omega
  · subst hs
    rcases X.leader_worldline _ _ _ (X.served_on r) hK with h1 | h1
    · exact h1
    · have := X.commit_mono _ _ _ hK (X.served_on r) h1
      have hr' : X.commit (X.rterm r) (X.served r) ≤ j := hr
      omega
  · exact X.served_le_later hc hK hs

/-- Case 4: two reads at different positions. -/
theorem case_read_read (hc : X.LeaseCausal) {r r' : R} (hp : X.pfx r < X.pfx r') :
    X.served r ≤ X.served r' := by
  rcases (X.rterm_le_of_pfx_le hp.le).lt_or_eq with hs | hs
  · exact X.served_le_later hc (X.served_on r') hs
  · have h' := X.served_on r'
    rw [← hs] at h'
    rcases X.leader_worldline _ _ _ (X.served_on r) h' with h1 | h1
    · exact h1
    · have := X.commit_mono _ _ _ h' (X.served_on r) h1
      simp only [pfx, ← hs] at hp
      omega

/-- Reads at one position, listed in the order in which their leader served them. -/
theorem exists_readsAt [Finite R] (p : ℕ) : ∃ l : List R, l.Nodup ∧ (∀ r, r ∈ l ↔ X.pfx r = p) ∧
    l.Pairwise fun a b => X.served a ≤ X.served b := by
  classical
  have := Fintype.ofFinite R
  obtain ⟨T, hT, hle⟩ := exists_refines (E := E)
  have := hT
  let l0 : List R := (Finset.univ.filter fun r => X.pfx r = p).toList
  let le' : R → R → Bool := fun a b => decide (T (X.served a) (X.served b))
  have hs : (l0.mergeSort le').Pairwise fun a b => le' a b = true := by
    apply List.pairwise_mergeSort
    · intro a b c h1 h2
      simp only [le', decide_eq_true_eq] at *
      exact trans_of T h1 h2
    · intro a b
      simpa [le'] using total_of T (X.served a) (X.served b)
  have hmem : ∀ r, r ∈ l0.mergeSort le' ↔ X.pfx r = p := by
    intro r; rw [(List.mergeSort_perm l0 le').mem_iff]; simp [l0]
  refine ⟨l0.mergeSort le', (List.mergeSort_perm l0 le').nodup_iff.2 (Finset.nodup_toList _),
    hmem, ?_⟩
  refine List.Pairwise.imp_of_mem ?_ hs
  intro a b ha hb hab
  simp only [le', decide_eq_true_eq] at hab
  have hpa := (hmem a).1 ha
  have hpb := (hmem b).1 hb
  have ht : X.rterm a = X.rterm b := by rw [← X.last_term a, ← X.last_term b, hpa, hpb]
  have hb' := X.served_on b
  rw [← ht] at hb'
  rcases X.leader_worldline _ _ _ (X.served_on a) hb' with h1 | h1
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

theorem lin_legal {reads : ℕ → List R} (hreads : ∀ p r, r ∈ reads p → X.pfx r = p) (k : ℕ)
    (hk : k ≤ X.n) : X.m.Legal X.h X.m.init (X.lin reads k) ∧
      X.m.run X.m.init (X.lin reads k) = prefixState X.m X.client k := by
  induction k with
  | zero => simp [lin, Machine.Legal, Machine.run, prefixState]
  | succ k ih =>
    obtain ⟨h1, h2⟩ := ih (by omega)
    have hr := reads_legal X.m X.h (prefixState X.m X.client (k + 1)) (reads (k + 1))
      (fun r hr => by rw [X.read_out r]; have := hreads _ _ hr; simp only [pfx] at this; rw [this])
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

/-- **Theorem 1.** If every lease read is in the causal past of the expiry of every timer in its
quorum, the history has one linearization that is valid for all observers. -/
theorem theorem1 [Finite R] (hc : X.LeaseCausal) : R3 X.m X.h := by
  choose reads hnd hmem hsorted using X.exists_readsAt
  have hrd : ∀ p r, r ∈ reads p → X.pfx r = p := fun p r hr => (hmem p r).1 hr
  apply r3_of_causal (S := X.lin reads X.n) X.inv_le_resp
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
    · have h1 := X.pfx_pos r
      have h2 := X.pfx_le r
      refine List.mem_flatMap.2 ⟨X.pfx r - 1, List.mem_range.2 (by omega),
        (X.mem_chunk).2 (Or.inr ⟨r, (hmem _ r).2 (by omega), rfl⟩)⟩
  · exact (X.lin_legal hrd X.n le_rfl).1
  · -- condition (2)
    rw [Causal, lin, List.pairwise_flatMap]
    constructor
    · intro i hi
      rw [List.mem_range] at hi
      rw [chunk, List.pairwise_append]
      refine ⟨?_, ?_, ?_⟩
      · cases X.client i <;> simp
      · refine List.Pairwise.map _ ?_ (hsorted (i + 1))
        intro a b hab e he
        exact ((X.inv_served a).trans hab).trans (X.served_resp b e he)
      · intro a ha b hb e he
        obtain ⟨l, hl, rfl⟩ := List.mem_map.1 ha
        obtain ⟨r, hr, rfl⟩ := List.mem_map.1 hb
        exact X.case_log_read (by have := hrd _ _ hr; omega) (Option.mem_toList.1 hl) he
    · refine List.Pairwise.imp_of_mem ?_ List.pairwise_lt_range
      intro i j hi hj hij x hx y hy e he
      rw [List.mem_range] at hi hj
      rcases (X.mem_chunk).1 hx with ⟨l, h1, rfl⟩ | ⟨r, h1, rfl⟩ <;>
        rcases (X.mem_chunk).1 hy with ⟨l', h2, rfl⟩ | ⟨r', h2, rfl⟩
      · exact X.case_log_log hij.le hj h1 h2 he
      · exact X.case_log_read (by have := hrd _ _ h2; omega) h1 he
      · exact X.case_read_log hc (by have := hrd _ _ h1; omega) hj h2 he
      · have h3 := hrd _ _ h1
        have h4 := hrd _ _ h2
        exact ((X.inv_served r).trans (X.case_read_read hc (by omega))).trans
          (X.served_resp r' e he)

/-- **Proposition 3 (1), causal part.** If no timer expiry is in the causal past of a read, then no
read misses a write whose response is in the causal past of the read's invocation. -/
theorem not_causally_stale (hc : ∀ r, ∀ v ∈ X.quorum r, v ≠ X.ldr r → ¬ X.expiry r v ≤ X.served r)
    {j : ℕ} {r : R} {b : L} {e : E} (hj : j < X.n) (hb : X.client j = some b)
    (he : X.h.resp (.log b) = some e) (hle : e ≤ X.h.inv (.read r)) : j < X.pfx r := by
  classical
  by_contra hr
  push Not at hr
  obtain ⟨j', hj', hb', _, s, K, hK, hlt, hKe⟩ := X.log_resp b e he
  obtain rfl := X.client_inj j j' b hj hj' hb hb'
  have hKD : K ≤ X.served r := (hKe.trans hle).trans (X.inv_served r)
  rcases lt_trichotomy s (X.rterm r) with hs | hs | hs
  · obtain ⟨i, hi, hit⟩ := X.own_term r
    have hi' : i < X.pfx r := hi
    have := X.pfx_le r
    have := X.leader_completeness s _ K j i hK hlt hs (by omega) hit
    omega
  · subst hs
    have := X.commit_mono _ _ _ hK (X.served_on r) hKD
    have hr' : X.commit (X.rterm r) (X.served r) ≤ j := hr
    omega
  · obtain ⟨votes, hmaj, hv⟩ := X.election s K hK
    obtain ⟨v, hvq, hvv⟩ := majorities_meet (X.quorum_majority r) hmaj
    obtain ⟨a, hva, haK⟩ := hv v hvv
    by_cases hl : v = X.ldr r
    · subst hl
      exact absurd (haK.trans hKD) (X.leader_vote r s a hva hs).not_ge
    · exact hc r v hvq hl (((X.withhold r v s a hvq hl hva hs
        (X.vote_after_ack r v s a hvq hl hva hs)).trans haK).trans hKD)

end RaftExec
end RaftLease
