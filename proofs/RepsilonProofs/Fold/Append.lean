import RepsilonProofs.Fold.Theorems

namespace Repsilon.Fold

theorem any_congr_mem {α : Type} {l : List α} {p q : α → Bool} (h : ∀ a ∈ l, p a = q a) :
    l.any p = l.any q := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.any_cons, h x (List.mem_cons_self ..),
      ih fun a ha => h a (List.mem_cons_of_mem _ ha)]

theorem filterMap_congr_mem {α β : Type} {l : List α} {f g : α → Option β} (h : ∀ a ∈ l, f a = g a) :
    l.filterMap f = l.filterMap g := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.filterMap_cons, h x (List.mem_cons_self ..),
      ih fun a ha => h a (List.mem_cons_of_mem _ ha)]

theorem applyEv_lastSeq (s : St) (t : Nat) (ev : Ev) : (applyEv s t ev).lastSeq = s.lastSeq := by
  cases ev <;> simp only [applyEv] <;> (repeat' split) <;> rfl

theorem applyEv_setSeq (s : St) (n t : Nat) (ev : Ev) :
    applyEv { s with lastSeq := n } t ev = { applyEv s t ev with lastSeq := n } := by
  cases ev <;> simp only [applyEv] <;> (repeat' split) <;> simp_all

theorem seq_lt {es : List Entry} {e x : Entry} (hs : (foldEntries es).lastSeq < e.seq) (hx : x ∈ es) :
    x.seq < e.seq :=
  Nat.lt_of_le_of_lt (le_maxSeq (List.mem_map.mpr ⟨x, hx, rfl⟩)) hs

section
variable {es : List Entry} {e : Entry}

theorem endSeq_append (hn : namesEnded es e = false) (sid : String) :
    endSeq (es ++ [e]) sid = endSeq es sid ∨
      (endSeq es sid = none ∧ endSeq (es ++ [e]) sid = some e.seq) := by
  unfold endSeq
  rw [List.filterMap_append]
  cases hev : e.ev <;> simp only [List.filterMap_cons, List.filterMap_nil, hev, List.append_nil,
    true_or]
  rename_i s _ _ _
  by_cases h : s = sid
  · subst h
    right
    simp only [namesEnded, Ev.named, hev, endSeq] at hn
    simp at hn
    simpa using hn
  · simp [h]

theorem endSeq_none_of_named (hn : namesEnded es e = false) {sid : String} (h : e.ev.named = some sid) :
    endSeq es sid = none := by
  simpa [namesEnded, h] using hn

theorem lateIds_append (hs : (foldEntries es).lastSeq < e.seq) (hn : namesEnded es e = false) :
    lateIds (es ++ [e]) = lateIds es := by
  rw [show lateIds es = lateIds es ++ [] from (List.append_nil _).symm]
  unfold lateIds
  rw [List.filterMap_append]
  congr 1
  · apply filterMap_congr_mem
    intro x hx
    cases hev : x.ev
    case clear k =>
      simp only []
      rcases endSeq_append hn k.sid with h | ⟨h, h'⟩
      · rw [h]
      · rw [h, h']
        have := seq_lt hs hx
        simp [show ¬ e.seq < x.seq by omega]
    all_goals rfl
  · simp only [List.filterMap_cons, List.filterMap_nil]
    cases hev : e.ev
    case clear k =>
      have h0 := endSeq_none_of_named hn (sid := k.sid) (by simp [Ev.named, hev])
      rcases endSeq_append hn k.sid with h | ⟨_, h⟩
      · simp [h, h0]
      · simp [h]
    all_goals simp

theorem named_lift (hn : namesEnded es e = false) {k : SetId} (hk : k ∈ lateIds es)
    {k' : SetId} (h : e.ev.named = some k'.sid) : k'.lift ≠ k.lift := by
  intro heq
  have h1 := endSeq_none_of_named hn h
  obtain ⟨n, hn'⟩ := late_clear_follows_an_end hk
  simp only [SetId.lift, Prod.mk.injEq] at heq
  rw [heq.1, hn'] at h1
  simp at h1

theorem alive_append (hn : namesEnded es e = false) {k : SetId} (hk : (endSeq es k.sid).isSome) :
    alive (es ++ [e]) k = alive es k := by
  unfold alive
  rw [List.filterMap_append, List.filterMap_cons, List.filterMap_nil]
  have hne : ∀ k', e.ev.named = some k'.sid → k' ≠ k := by
    intro k' h heq
    subst heq
    simp [endSeq_none_of_named hn h] at hk
  cases hev : e.ev
  case set k' _ _ => simp [hne k' (by simp [Ev.named, hev])]
  case clear k' => simp [hne k' (by simp [Ev.named, hev])]
  all_goals simp

theorem keptLift_append (hn : namesEnded es e = false) (hs : (foldEntries es).lastSeq < e.seq)
    {k₀ : SetId} (h₀ : k₀ ∈ lateIds es) :
    keptLift (es ++ [e]) k₀.lift = keptLift es k₀.lift := by
  unfold keptLift setIds
  rw [lateIds_append hs hn, List.filterMap_append, List.any_append, List.filterMap_cons,
    List.filterMap_nil]
  obtain ⟨n, hend⟩ := late_clear_follows_an_end h₀
  have hrest : ∀ k ∈ es.filterMap (fun x => match x.ev with
      | .set k .. => some k
      | .clear k => some k
      | _ => none), (k.lift == k₀.lift && alive (es ++ [e]) k == some true && !(lateIds es).contains k)
        = (k.lift == k₀.lift && alive es k == some true && !(lateIds es).contains k) := by
    intro k _
    by_cases hl : k.lift = k₀.lift
    · have : k.sid = k₀.sid := by simp only [SetId.lift, Prod.mk.injEq] at hl; exact hl.1
      rw [alive_append hn (by rw [this, hend]; rfl)]
    · rw [beq_false_of_ne hl]
      simp
  cases hev : e.ev
  case set k _ _ =>
    have := named_lift hn h₀ (k' := k) (by simp [Ev.named, hev])
    simp only [List.any_cons, List.any_nil, Bool.or_false]
    rw [beq_false_of_ne this, Bool.false_and, Bool.false_and, Bool.or_false]
    exact any_congr_mem hrest
  case clear k =>
    have := named_lift hn h₀ (k' := k) (by simp [Ev.named, hev])
    simp only [List.any_cons, List.any_nil, Bool.or_false]
    rw [beq_false_of_ne this, Bool.false_and, Bool.false_and, Bool.or_false]
    exact any_congr_mem hrest
  all_goals
    simp only [List.any_nil, Bool.or_false]
    exact any_congr_mem hrest

theorem survives_append (hn : namesEnded es e = false) (hs : (foldEntries es).lastSeq < e.seq) (x : Entry) :
    survives (es ++ [e]) x = survives es x := by
  unfold survives
  split
  · rw [lateIds_append hs hn]
  · rename_i sid ex tier _ _ _
    unfold goneLift
    rw [lateIds_append hs hn]
    by_cases h : (lateIds es).any (·.lift == (sid, ex, tier)) = true
    · obtain ⟨k₀, hk, hl⟩ := List.any_eq_true.mp h
      have hl : k₀.lift = (sid, ex, tier) := by simpa using hl
      rw [← hl, keptLift_append hn hs hk]
    · simp only [Bool.not_eq_true] at h
      simp [h]
  · rfl

theorem survives_new (hn : namesEnded es e = false) (hs : (foldEntries es).lastSeq < e.seq) :
    survives (es ++ [e]) e = true := by
  rw [survives_append hn hs]
  unfold survives
  split
  · rename_i k _ _ hev
    have h0 := endSeq_none_of_named hn (sid := k.sid) (by simp [Ev.named, hev])
    simp only [Bool.not_eq_true', List.contains_eq_any_beq, List.any_eq_false, beq_iff_eq]
    intro k' hk' heq
    subst heq
    obtain ⟨n, h⟩ := late_clear_follows_an_end hk'
    simp [h] at h0
  · rename_i sid ex tier _ _ hev
    have h0 := endSeq_none_of_named hn (sid := sid) (by simp [Ev.named, hev])
    simp only [goneLift, Bool.not_eq_true', Bool.and_eq_false_imp, List.any_eq_true, beq_iff_eq]
    intro ⟨k', hk', hl⟩
    obtain ⟨n, h⟩ := late_clear_follows_an_end hk'
    simp only [SetId.lift, Prod.mk.injEq] at hl
    rw [hl.1, h0] at h
    simp at h
  · rfl

end

theorem append_is_refold (es : List Entry) (e : Entry) (hs : (foldEntries es).lastSeq < e.seq) :
    appendOne es (foldEntries es) e = foldEntries (es ++ [e]) := by
  unfold appendOne
  split
  · rfl
  · rename_i hn
    simp only [Bool.not_eq_true] at hn
    have hw : withoutDeleted (es ++ [e]) = withoutDeleted es ++ [e] := by
      unfold withoutDeleted
      simp only [List.filter_append, List.filter_cons, survives_new hn hs, ↓reduceIte, List.filter_nil]
      rw [List.filter_congr fun x _ => survives_append hn hs x]
    unfold foldEntries history
    rw [hw, List.foldl_append, List.foldl_cons, List.foldl_nil]
    simp only [apply, applyEv_setSeq, maxSeq, List.map_append, List.map_cons, List.map_nil,
      List.foldl_append, List.foldl_cons, List.foldl_nil]

theorem appended_from (evs : List (Nat × Ev)) (es : List Entry) :
    let r := evs.foldl (fun acc (ts, ev) =>
      let e : Entry := ⟨acc.2.lastSeq + 1, ts, ev⟩
      (acc.1 ++ [e], appendOne acc.1 acc.2 e)) (es, foldEntries es)
    r.2 = foldEntries r.1 := by
  induction evs generalizing es with
  | nil => rfl
  | cons p ps ih =>
    simp only [List.foldl_cons]
    rw [append_is_refold es _ (Nat.lt_succ_self _)]
    exact ih _

theorem appended_is_reloaded (evs : List (Nat × Ev)) :
    (appendAll evs).2 = foldEntries (appendAll evs).1 :=
  appended_from evs []

theorem maxSeq_range' (n : Nat) : maxSeq (List.range' 1 n) = n := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [List.range'_1_concat, maxSeq, List.foldl_append, ← maxSeq, ih]
    simp [Nat.add_comm]

theorem seqs_from (evs : List (Nat × Ev)) (es : List Entry) (h : es.map (·.seq) = List.range' 1 es.length) :
    let r := evs.foldl (fun acc (ts, ev) =>
      let e : Entry := ⟨acc.2.lastSeq + 1, ts, ev⟩
      (acc.1 ++ [e], appendOne acc.1 acc.2 e)) (es, foldEntries es)
    r.1.map (·.seq) = List.range' 1 r.1.length := by
  induction evs generalizing es with
  | nil => exact h
  | cons p ps ih =>
    simp only [List.foldl_cons]
    rw [append_is_refold es _ (Nat.lt_succ_self _)]
    apply ih
    have hl : (foldEntries es).lastSeq = es.length := by
      show maxSeq (es.map (·.seq)) = es.length
      rw [h, maxSeq_range']
    simp only [List.map_append, List.map_cons, List.map_nil, h, hl, List.length_append,
      List.length_cons, List.length_nil]
    rw [List.range'_1_concat, Nat.add_comm]

theorem appended_seq_is_position (evs : List (Nat × Ev)) :
    (appendAll evs).1.map (·.seq) = List.range' 1 (appendAll evs).1.length :=
  seqs_from evs [] rfl

theorem unreadable_start_skips_the_end {s : St} {a : Active} (t : Nat) (dur : Nat) (c : Option Bool)
    (ha : s.active = some a) (hc : a.clock = false) (hne : a.sets ≠ []) :
    applyEv s t (.finish a.sid dur c none) = s := by
  simp [applyEv, ha, hc, hne]

theorem a_clock_end_never_reads_the_start {s : St} {a : Active} (t : Nat) (dur : Nat) (c : Option Bool)
    (ha : s.active = some a) (hc : a.clock = true) (x y : Option Nat) :
    applyEv s t (.finish a.sid dur c x) = applyEv s t (.finish a.sid dur c y) := by
  simp [applyEv, ha, hc]

end Repsilon.Fold
