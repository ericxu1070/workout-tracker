import Mathlib.Tactic

namespace Repsilon.Overlay

def undoMs : ℕ := 8000

structure UndoBar where
  now : ℕ
  shown : Option (ℕ × ℕ)
  applied : List ℕ
deriving DecidableEq, Repr

inductive UndoOp where
  | put (id : ℕ) | wait (ms : ℕ) | undo | dismiss
deriving DecidableEq, Repr

def UndoBar.step (b : UndoBar) : UndoOp → UndoBar
  | .put id => { b with shown := some (id, b.now + undoMs) }
  | .wait ms => { b with now := b.now + ms, shown := b.shown.filter fun p => b.now + ms < p.2 }
  | .undo => match b.shown with
    | some (id, _) => { b with shown := none, applied := b.applied ++ [id] }
    | none => b
  | .dismiss => { b with shown := none }

def UndoBar.text (b : UndoBar) : Option ℕ := b.shown.map (·.1)

def UndoBar.run (b : UndoBar) (ops : List UndoOp) : UndoBar := ops.foldl UndoBar.step b

def putIds (ops : List UndoOp) : List ℕ := ops.filterMap fun | .put i => some i | _ => none

theorem step_undo_none {b : UndoBar} (h : b.shown = none) : b.step .undo = b := by
  simp [UndoBar.step, h]

theorem step_undo_some {b : UndoBar} {j u : ℕ} (h : b.shown = some (j, u)) :
    b.step .undo = { b with shown := none, applied := b.applied ++ [j] } := by
  simp [UndoBar.step, h]

theorem the_newest_undo_shows (b : UndoBar) (id : ℕ) : (b.step (.put id)).text = some id := rfl

theorem the_bar_lasts_eight_seconds (b : UndoBar) (id ms : ℕ) :
    ((b.step (.put id)).step (.wait ms)).text = if ms < undoMs then some id else none := by
  simp only [UndoBar.step, UndoBar.text, Option.filter]
  by_cases h : ms < undoMs <;> simp [h] <;> omega

theorem waiting_never_brings_a_bar_back (b : UndoBar) (ms : ℕ) (h : b.text = none) :
    (b.step (.wait ms)).text = none := by
  simp_all [UndoBar.step, UndoBar.text]

theorem undo_clears_the_bar (b : UndoBar) : (b.step .undo).text = none := by
  cases hs : b.shown with
  | none => rw [step_undo_none hs]; simp [UndoBar.text, hs]
  | some p => obtain ⟨j, u⟩ := p; rw [step_undo_some hs]; rfl

theorem dismiss_applies_nothing (b : UndoBar) :
    (b.step .dismiss).text = none ∧ (b.step .dismiss).applied = b.applied := by
  simp [UndoBar.step, UndoBar.text]

theorem undo_applies_only_what_shows (b : UndoBar) :
    (b.step .undo).applied = b.applied ++ b.text.toList := by
  cases hs : b.shown with
  | none => rw [step_undo_none hs]; simp [UndoBar.text, hs]
  | some p => obtain ⟨j, u⟩ := p; rw [step_undo_some hs]; simp [UndoBar.text, hs]

theorem a_second_undo_does_nothing (b : UndoBar) : (b.step .undo).step .undo = b.step .undo := by
  cases hs : b.shown with
  | none => rw [step_undo_none hs, step_undo_none hs]
  | some p =>
    obtain ⟨j, u⟩ := p
    rw [step_undo_some hs]
    exact step_undo_none (b := { b with shown := none, applied := b.applied ++ [j] }) rfl

def UndoBar.sound (b : UndoBar) (ops : List UndoOp) : Prop :=
  b.applied.Nodup ∧ (∀ id, b.text = some id → id ∉ b.applied) ∧ (putIds ops).Nodup ∧
    ∀ i ∈ putIds ops, i ∉ b.applied ∧ b.text ≠ some i

theorem wait_text (b : UndoBar) (ms id : ℕ) (h : (b.step (.wait ms)).text = some id) :
    b.text = some id := by
  simp only [UndoBar.step, UndoBar.text] at h ⊢
  cases hs : b.shown with
  | none => simp [hs] at h
  | some p => simp only [hs, Option.filter] at h; split at h <;> simp_all

theorem step_sound (b : UndoBar) (o : UndoOp) (os : List UndoOp) (h : b.sound (o :: os)) :
    (b.step o).sound os := by
  obtain ⟨h1, h2, h3, h4⟩ := h
  cases o with
  | put j =>
    simp only [putIds, List.filterMap_cons, List.nodup_cons] at h3 h4
    have hj := (h4 j (by simp)).1
    refine ⟨h1, fun id hid => ?_, h3.2, fun i hi => ⟨(h4 i (by simp [putIds] at hi ⊢; exact .inr hi)).1, ?_⟩⟩
    · simp only [UndoBar.step, UndoBar.text, Option.map_some, Option.some.injEq] at hid
      subst hid; exact hj
    · simp only [UndoBar.step, UndoBar.text, Option.map_some, ne_eq, Option.some.injEq]
      rintro rfl; exact h3.1 hi
  | wait ms =>
    simp only [putIds, List.filterMap_cons] at h3 h4
    refine ⟨h1, fun id hid => h2 id (wait_text b ms id hid), h3, fun i hi => ⟨(h4 i hi).1, ?_⟩⟩
    intro he; exact (h4 i hi).2 (wait_text b ms i he)
  | undo =>
    simp only [putIds, List.filterMap_cons] at h3 h4
    cases hj : b.shown with
    | some p =>
      obtain ⟨j, u⟩ := p
      rw [step_undo_some hj]
      have ht : b.text = some j := by simp [UndoBar.text, hj]
      refine ⟨List.nodup_append.2 ⟨h1, List.nodup_singleton _, ?_⟩, by simp [UndoBar.text], h3,
        fun i hi => ⟨?_, by simp [UndoBar.text]⟩⟩
      · intro a ha c hc; simp only [List.mem_singleton] at hc; subst hc; rintro rfl
        exact h2 _ ht ha
      · simp only [List.mem_append, List.mem_singleton, not_or]
        exact ⟨(h4 i hi).1, fun he => (h4 i hi).2 (he ▸ ht)⟩
    | none => rw [step_undo_none hj]; exact ⟨h1, h2, h3, h4⟩
  | dismiss =>
    simp only [putIds, List.filterMap_cons] at h3 h4
    exact ⟨h1, by simp [UndoBar.step, UndoBar.text], h3, fun i hi => ⟨(h4 i hi).1, by simp [UndoBar.step, UndoBar.text]⟩⟩

theorem run_sound (b : UndoBar) (ops : List UndoOp) (h : b.sound ops) : (b.run ops).sound [] := by
  induction ops generalizing b with
  | nil => exact h
  | cons o os ih => exact ih _ (step_sound b o os h)

theorem each_undo_applies_once (ops : List UndoOp) (hids : (putIds ops).Nodup) :
    ((⟨0, none, []⟩ : UndoBar).run ops).applied.Nodup :=
  (run_sound _ ops ⟨List.nodup_nil, by simp [UndoBar.text], hids, by simp [UndoBar.text]⟩).1

end Repsilon.Overlay
