import RepsilonProofs.Fold.Model

namespace Repsilon.Fold

theorem fold_reads_only_decoded_lines (ls : List Line) :
    { foldLines ls with lastSeq := 0 } = { foldEntries (ls.filterMap Line.decode) with lastSeq := 0 } := rfl

theorem fold_skips_unreadable_line {xs ys : List Line} {b : Line} (h : b.decode = none) :
    { foldLines (xs ++ b :: ys) with lastSeq := 0 } = { foldLines (xs ++ ys) with lastSeq := 0 } := by
  simp [foldLines, List.filterMap_append, h]

theorem fold_skips_unknown_type (xs ys : List Line) (seq ts : Nat) :
    { foldLines (xs ++ .unknownType seq ts :: ys) with lastSeq := 0 } =
      { foldLines (xs ++ ys) with lastSeq := 0 } :=
  fold_skips_unreadable_line rfl

theorem unknown_field_ignored (e : Entry) : (Line.ok e true).decode = (Line.ok e false).decode := rfl

theorem fold_skips_seqless_line {xs ys : List Line} {b : Line} (h : b.decode = none) (hs : b.seq? = none) :
    foldLines (xs ++ b :: ys) = foldLines (xs ++ ys) := by
  simp [foldLines, List.filterMap_append, h, hs]

theorem fold_ignores_torn_or_blank (xs ys : List Line) :
    foldLines (xs ++ .blank :: ys) = foldLines (xs ++ ys) ∧
    foldLines (xs ++ .garbage :: ys) = foldLines (xs ++ ys) ∧
    foldLines (xs ++ .notObject :: ys) = foldLines (xs ++ ys) :=
  ⟨fold_skips_seqless_line rfl rfl, fold_skips_seqless_line rfl rfl, fold_skips_seqless_line rfl rfl⟩

theorem le_maxSeq_of_le {ns : List Nat} {m n : Nat} (h : n ≤ m) : n ≤ ns.foldl max m := by
  induction ns generalizing m with
  | nil => exact h
  | cons x xs ih => exact ih (Nat.le_trans h (Nat.le_max_left _ _))

theorem le_maxSeq {ns : List Nat} {n : Nat} (h : n ∈ ns) : n ≤ maxSeq ns := by
  unfold maxSeq
  generalize 0 = m
  induction ns generalizing m with
  | nil => simp at h
  | cons x xs ih =>
    rw [List.foldl_cons]
    rcases List.mem_cons.mp h with rfl | h
    · exact le_maxSeq_of_le (Nat.le_max_right _ _)
    · exact ih h _

theorem every_seq_is_counted {ls : List Line} {l : Line} (hl : l ∈ ls) {n : Nat} (h : l.seq? = some n) :
    n ≤ (foldLines ls).lastSeq :=
  le_maxSeq (List.mem_filterMap.mpr ⟨l, hl, h⟩)

theorem erase_put_new {α β : Type} [DecidableEq α] (m : List (α × β)) (k : α) (v : β)
    (h : lookup m k = none) : erase (put m k v) k = m := by
  have hk : ∀ p ∈ m, p.1 ≠ k := by
    intro p hp hpk
    simp only [lookup, Option.map_eq_none_iff, List.find?_eq_none] at h
    exact h p hp (by simp [hpk])
  have hany : m.any (·.1 == k) = false := by
    simp only [List.any_eq_false, beq_iff_eq]
    exact fun p hp => hk p hp
  simp only [put, hany, erase]
  simp only [Bool.false_eq_true, ↓reduceIte, List.filter_append, List.filter_cons, bne_self_eq_false,
    List.filter_nil, List.append_nil]
  rw [List.filter_eq_self]
  intro p hp
  simpa using hk p hp

theorem undo_of_a_new_set {s : St} {a : Active} {k : SetId} (r t t' : Nat) (top : Bool)
    (ha : s.active = some a) (hsid : a.sid = k.sid) (hv : validTier k.tier = true)
    (hnew : lookup a.sets k = none) :
    applyEv (applyEv s t (.set k r top)) t' (.clear k) = s := by
  simp only [applyEv, ha, hsid, hv, and_self, ↓reduceIte, Bool.not_true, Bool.false_eq_true]
  rw [erase_put_new _ _ _ hnew]
  cases s; cases a; simp_all

theorem late_clear_drops_only (es : List Entry) (e : Entry) (he : e ∈ es)
    (hgone : e ∉ withoutDeleted es) :
    (∃ k r top, e.ev = .set k r top ∧ k ∈ lateIds es) ∨
    (∃ sid ex tier st w, e.ev = .prog (some sid) ex tier st w ∧ goneLift es (sid, ex, tier) = true) := by
  have hs : survives es e = false := by
    simp only [withoutDeleted, List.mem_filter, not_and] at hgone
    simpa using hgone he
  unfold survives at hs
  split at hs
  · left; rename_i k r top heq; exact ⟨k, r, top, heq, by simpa using hs⟩
  · right; rename_i sid ex tier st w heq; exact ⟨sid, ex, tier, st, w, heq, by simpa using hs⟩
  · simp at hs

theorem without_deleted_keeps_order (es : List Entry) : (withoutDeleted es).Sublist es :=
  List.filter_sublist

theorem late_clear_follows_an_end {es : List Entry} {k : SetId} (h : k ∈ lateIds es) :
    ∃ n, endSeq es k.sid = some n := by
  simp only [lateIds, List.mem_filterMap] at h
  obtain ⟨e, _, he⟩ := h
  split at he
  · rename_i k' _
    split at he
    · rename_i n hn
      split at he
      · simp at he; subst he; exact ⟨n, hn⟩
      · simp at he
    · simp at he
  · simp at he

theorem water_touches_only_water (s : St) (t : Nat) (id : String) (ml : Nat) :
    let s' := applyEv s t (.water id ml)
    s'.active = s.active ∧ s'.sessions = s.sessions ∧ s'.next = s.next ∧ s'.gz = s.gz ∧
    s'.oneOffs = s.oneOffs := by
  simp [applyEv]

theorem one_off_touches_only_one_offs (s : St) (t : Nat) (id ex : String) (i r : Nat) :
    let s' := applyEv s t (.oneOff id ex i r)
    s'.active = s.active ∧ s'.sessions = s.sessions ∧ s'.next = s.next ∧ s'.gz = s.gz ∧
    s'.water = s.water := by
  simp [applyEv]

theorem rotation_returns_after_four (d : String) (h : d ∈ gzDays) :
    ((((advanced d).bind advanced).bind advanced).bind advanced) = some d := by
  simp only [gzDays, List.mem_cons, List.not_mem_nil, or_false] at h
  rcases h with rfl | rfl | rfl | rfl <;> rfl

theorem advanced_is_a_day (d : String) (h : d ∈ gzDays) : ∃ d', advanced d = some d' ∧ d' ∈ gzDays := by
  simp only [gzDays, List.mem_cons, List.not_mem_nil, or_false] at h
  rcases h with rfl | rfl | rfl | rfl <;> exact ⟨_, rfl, by decide⟩

def isWater : Ev → Bool
  | .water .. => true
  | .waterClear .. => true
  | _ => false

def strip (s : St) : St := { s with water := [], lastSeq := 0 }

theorem strip_applyEv (s : St) (t : Nat) (e : Ev) (h : isWater e = false) :
    strip (applyEv s t e) = applyEv (strip s) t e := by
  cases e <;> simp only [isWater] at h <;> simp only [applyEv, strip] <;> (repeat' split) <;> simp_all

theorem strip_water (s : St) (t : Nat) (e : Ev) (h : isWater e = true) :
    strip (applyEv s t e) = strip s := by
  cases e <;> simp [isWater] at h <;> simp [applyEv, strip]

theorem strip_apply {a b : St} (e : Entry) (h : strip a = strip b) :
    strip (apply a e) = strip (apply b e) := by
  unfold apply
  cases hw : isWater e.ev
  · rw [strip_applyEv _ _ _ hw, strip_applyEv _ _ _ hw]
    simp only [strip] at h ⊢
    congr 1
  · rw [strip_water _ _ _ hw, strip_water _ _ _ hw]
    simp only [strip] at h ⊢
    simpa using h

theorem strip_foldl {a b : St} (l : List Entry) (h : strip a = strip b) :
    strip (l.foldl apply a) = strip (l.foldl apply b) := by
  induction l generalizing a b with
  | nil => simpa
  | cons e l ih => exact ih (strip_apply e h)

section
variable {xs ys : List Entry} {w : Entry} (hw : isWater w.ev = true)
include hw

theorem endSeq_insert (sid : String) : endSeq (xs ++ w :: ys) sid = endSeq (xs ++ ys) sid := by
  cases hev : w.ev <;> simp [isWater, hev] at hw <;> simp [endSeq, List.filterMap_append, hev]

theorem lateIds_insert : lateIds (xs ++ w :: ys) = lateIds (xs ++ ys) := by
  unfold lateIds
  simp only [endSeq_insert hw]
  cases hev : w.ev <;> simp [isWater, hev] at hw <;> simp [List.filterMap_append, hev]

theorem alive_insert (k : SetId) : alive (xs ++ w :: ys) k = alive (xs ++ ys) k := by
  cases hev : w.ev <;> simp [isWater, hev] at hw <;> simp [alive, List.filterMap_append, hev]

theorem setIds_insert : setIds (xs ++ w :: ys) = setIds (xs ++ ys) := by
  cases hev : w.ev <;> simp [isWater, hev] at hw <;> simp [setIds, List.filterMap_append, hev]

theorem survives_insert (e : Entry) : survives (xs ++ w :: ys) e = survives (xs ++ ys) e := by
  simp only [survives, goneLift, keptLift, lateIds_insert hw, setIds_insert hw, alive_insert hw]

theorem withoutDeleted_insert :
    withoutDeleted (xs ++ w :: ys) =
      (xs.filter (survives (xs ++ ys))) ++ w :: ys.filter (survives (xs ++ ys)) := by
  have hs : survives (xs ++ ys) w = true := by
    cases hev : w.ev <;> simp [isWater, hev] at hw <;> simp [survives, hev]
  have : survives (xs ++ w :: ys) = survives (xs ++ ys) := funext (survives_insert hw)
  simp [withoutDeleted, this, List.filter_append, hs]

end

theorem water_line_leaves_the_rest {xs ys : List Entry} {w : Entry} (hw : isWater w.ev = true) :
    strip (foldEntries (xs ++ w :: ys)) = strip (foldEntries (xs ++ ys)) := by
  unfold foldEntries history
  simp only [strip]
  rw [withoutDeleted_insert hw]
  have : withoutDeleted (xs ++ ys) =
      xs.filter (survives (xs ++ ys)) ++ ys.filter (survives (xs ++ ys)) := by
    simp [withoutDeleted, List.filter_append]
  rw [this, List.foldl_append, List.foldl_append, List.foldl_cons]
  apply strip_foldl
  unfold apply
  rw [strip_water _ _ _ hw]
  simp [strip]

end Repsilon.Fold
