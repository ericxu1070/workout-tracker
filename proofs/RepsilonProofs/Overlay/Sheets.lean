import Mathlib

namespace Repsilon.Overlay

def sheetCloses (down speed : ℚ) : Bool := decide (1 / 2 < down + speed * 0.499)

def sheetBand (pulled : ℚ) : ℚ := if pulled < 0 then pulled / 3 else pulled

structure Slot (α : Type) where
  opened : Option α
  shown : Option α
deriving DecidableEq, Repr

def Slot.show {α : Type} (s : Slot α) (content : Option α) : Slot α :=
  ⟨content, content.orElse fun _ => s.shown⟩

def Slot.run {α : Type} (s : Slot α) (cs : List (Option α)) : Slot α := cs.foldl Slot.show s

theorem past_halfway_at_rest_closes {down : ℚ} (h : 1 / 2 < down) : sheetCloses down 0 = true := by
  simp [sheetCloses]; linarith

theorem short_of_halfway_at_rest_stays {down : ℚ} (h : down ≤ 1 / 2) : sheetCloses down 0 = false := by
  simp [sheetCloses]; linarith

theorem closes_monotone {d d' v v' : ℚ} (hd : d ≤ d') (hv : v ≤ v')
    (h : sheetCloses d v = true) : sheetCloses d' v' = true := by
  simp only [sheetCloses, decide_eq_true_eq] at *; nlinarith

theorem a_flick_up_keeps_it_open {down speed : ℚ} (hd : down ≤ 1 / 2) (hs : speed ≤ 0) :
    sheetCloses down speed = false := by
  simp [sheetCloses]; nlinarith

theorem band_resists_upward {p : ℚ} (h : p < 0) : p < sheetBand p ∧ sheetBand p = p / 3 := by
  simp [sheetBand, h]; linarith

theorem band_follows_downward {p : ℚ} (h : 0 ≤ p) : sheetBand p = p := by
  simp [sheetBand, not_lt.mpr h]

theorem band_monotone {p q : ℚ} (h : p ≤ q) : sheetBand p ≤ sheetBand q := by
  unfold sheetBand; split_ifs <;> linarith

theorem one_sheet_at_a_time {α : Type} (s : Slot α) (x : α) (cs : List (Option α)) :
    (s.run (cs ++ [some x])).opened = some x := by
  simp [Slot.run, List.foldl_append, Slot.show]

theorem closing_returns_to_the_page {α : Type} (s : Slot α) (cs : List (Option α)) :
    (s.run (cs ++ [none])).opened = none := by
  simp [Slot.run, List.foldl_append, Slot.show]

theorem leaving_keeps_its_content {α : Type} (s : Slot α) :
    (s.show none).shown = s.shown := by
  simp [Slot.show]

theorem open_sheet_is_shown {α : Type} (s : Slot α) (c : Option α) (x : α)
    (h : (s.show c).opened = some x) : (s.show c).shown = some x := by
  cases c <;> simp_all [Slot.show]

end Repsilon.Overlay
