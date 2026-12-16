import RepsilonProofs.Epley

namespace Repsilon.Stretch

def readyMs : ℕ := 8000
def switchMs : ℕ := 3000

inductive Stage where
  | ready | hold | switchSides
deriving DecidableEq, Repr

structure Span where
  stage : Stage
  side : ℕ
  start : ℕ
  length : ℕ
deriving DecidableEq, Repr

def Span.stop (s : Span) : ℕ := s.start + s.length

def firstSide (holdSec : ℕ) (oneSided : Bool) : ℕ := if oneSided then holdSec - holdSec / 2 else holdSec

def secondSide (holdSec : ℕ) (oneSided : Bool) : ℕ := holdSec - firstSide holdSec oneSided

def sideSpans (f g : ℕ) : List Span :=
  let first : List Span := [⟨.ready, 0, 0, readyMs⟩, ⟨.hold, 0, readyMs, f * 1000⟩]
  if 0 < g then
    first ++ [⟨.switchSides, 1, readyMs + f * 1000, switchMs⟩, ⟨.hold, 1, readyMs + f * 1000 + switchMs, g * 1000⟩]
  else first

def spans (holdSec : ℕ) (oneSided : Bool) : List Span :=
  sideSpans (firstSide holdSec oneSided) (secondSide holdSec oneSided)

def totalMs (holdSec : ℕ) (oneSided : Bool) : ℕ := ((spans holdSec oneSided).getLastD ⟨.ready, 0, 0, 0⟩).stop

def spanAt (holdSec : ℕ) (oneSided : Bool) (ms : ℕ) : Span :=
  ((spans holdSec oneSided).find? (ms < ·.stop)).getD ((spans holdSec oneSided).getLastD ⟨.ready, 0, 0, 0⟩)

def reps (period : ℚ) (lengthMs : ℕ) : ℤ := max (roundHalfUp ((lengthMs : ℚ) / 1000 / period)) 1

def countdown (s : Span) : List (ℕ × ℕ) :=
  ([3, 2, 1].filter fun n => s.start + 1000 + n * 1000 ≤ s.stop).map fun n => (n, s.stop - n * 1000)

inductive Word where
  | name | switch | start | count (n : ℕ)
deriving DecidableEq, Repr

def spoken (holdSec : ℕ) (oneSided : Bool) : List (ℕ × Word) :=
  (0, .name) :: (spans holdSec oneSided).flatMap fun s => match s.stage with
    | .ready => []
    | .switchSides => [(s.start, .switch)]
    | .hold => (s.start, .start) :: (countdown s).map fun (n, t) => (t, .count n)

theorem sides_split_the_hold (h : ℕ) (b : Bool) : firstSide h b + secondSide h b = h := by
  unfold secondSide firstSide; split <;> omega

theorem sides_differ_by_at_most_one (h : ℕ) :
    secondSide h true ≤ firstSide h true ∧ firstSide h true ≤ secondSide h true + 1 := by
  unfold secondSide firstSide; simp; omega

theorem total_is_ready_holds_and_switch (h : ℕ) (b : Bool) :
    totalMs h b = readyMs + h * 1000 + (if 0 < secondSide h b then switchMs else 0) := by
  have hs := sides_split_the_hold h b
  unfold totalMs spans sideSpans
  generalize firstSide h b = f at *
  generalize secondSide h b = g at *
  by_cases hg : 0 < g <;> simp [hg, Span.stop, readyMs, switchMs] <;> omega

theorem side_spans_are_contiguous (f g : ℕ) :
    (sideSpans f g).head?.map (·.start) = some 0 ∧
    ∀ i (hi : i + 1 < (sideSpans f g).length),
      ((sideSpans f g)[i]'(by omega)).stop = ((sideSpans f g)[i + 1]'hi).start := by
  unfold sideSpans
  by_cases hg : 0 < g
  · simp only [hg, ite_true, List.cons_append, List.nil_append]
    refine ⟨rfl, fun i hi => ?_⟩
    simp at hi
    rcases (by omega : i = 0 ∨ i = 1 ∨ i = 2) with rfl | rfl | rfl <;> simp [Span.stop]
  · simp only [hg, ite_false]
    refine ⟨rfl, fun i hi => ?_⟩
    simp at hi
    subst hi; simp [Span.stop]

theorem spans_are_contiguous (h : ℕ) (b : Bool) :
    (spans h b).head?.map (·.start) = some 0 ∧
    ∀ i (hi : i + 1 < (spans h b).length),
      ((spans h b)[i]'(by omega)).stop = ((spans h b)[i + 1]'hi).start :=
  side_spans_are_contiguous _ _

theorem span_at_holds_the_moment (h : ℕ) (b : Bool) (ms : ℕ) (hms : ms < totalMs h b) :
    (spanAt h b ms).start ≤ ms ∧ ms < (spanAt h b ms).stop := by
  unfold spanAt totalMs spans sideSpans at *
  generalize firstSide h b = f at *
  generalize secondSide h b = g at *
  simp only [readyMs, switchMs] at *
  by_cases hg : 0 < g <;> simp only [hg, ite_true, ite_false, List.cons_append, List.nil_append,
    List.getLastD_cons, List.getLastD_nil] at hms ⊢ <;>
  by_cases h1 : ms < 8000 <;> by_cases h2 : ms < 8000 + f * 1000 <;>
    by_cases h3 : ms < 8000 + f * 1000 + 3000 <;>
    by_cases h4 : ms < 8000 + f * 1000 + 3000 + g * 1000 <;>
    simp [List.find?, Span.stop, h1, h2, h3, h4] at hms ⊢ <;> omega

theorem a_paced_hold_has_a_rep (p : ℚ) (l : ℕ) : 1 ≤ reps p l := le_max_right _ _

theorem countdown_inside_the_hold (s : Span) (n t : ℕ) (h : (n, t) ∈ countdown s) :
    s.start + 1000 ≤ t ∧ t < s.stop := by
  simp only [countdown, List.mem_map, List.mem_filter, List.mem_cons, List.mem_nil_iff, or_false] at h
  obtain ⟨m, ⟨hm, hle⟩, he⟩ := h
  simp only [Prod.mk.injEq] at he
  obtain ⟨rfl, rfl⟩ := he
  simp only [decide_eq_true_eq] at hle
  rcases hm with rfl | rfl | rfl <;> omega

end Repsilon.Stretch
