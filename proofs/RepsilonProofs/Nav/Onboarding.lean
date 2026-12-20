import Mathlib.Tactic

namespace Repsilon.Nav.Setup

def steps : List String :=
  ["Account", "Level", "Goals", "Time", "Place", "Program"]

def cut : List String := ["Look", "Body", "BodyWeight", "Reminders"]

def moved : List String := ["Days", "StartingWeights", "Finish"]

inductive Mark where
  | shown | finished | skipped | back | left
deriving DecidableEq, Repr

def Mark.name : Mark → String
  | .shown => "shown"
  | .finished => "finished"
  | .skipped => "skipped"
  | .back => "back"
  | .left => "left"

def scr (sc : List ℕ) (i : ℕ) : ℕ := max 1 (sc.getD i 1)

theorem one_le_scr (sc : List ℕ) (i : ℕ) : 1 ≤ scr sc i := le_max_left _ _

structure Flow where
  pos : Option (ℕ × ℕ)
  log : List (ℕ × Mark)
  answers : List (ℕ × ℕ)
  paused : Option ℕ
deriving DecidableEq, Repr

def shownOf (dest from_ : Option (ℕ × ℕ)) : List (ℕ × Mark) :=
  match dest, from_ with
  | some (t, _), some (s, _) => if t = s then [] else [(t, .shown)]
  | some (t, _), none => [(t, .shown)]
  | none, _ => []

def Flow.go (f : Flow) (dest : Option (ℕ × ℕ)) : Flow :=
  { f with pos := dest, log := f.log ++ shownOf dest f.pos }

def Flow.mark (f : Flow) (s : ℕ) (m : Mark) : Flow :=
  { f with log := f.log ++ [(s, m)] }

def Flow.next (sc : List ℕ) (f : Flow) (s q : ℕ) (skip : Bool) : Flow :=
  if f.pos = some (s, q) then
    if q + 1 < scr sc s then f.go (some (s, q + 1))
    else if s + 1 < sc.length then
      (f.mark s (if skip then .skipped else .finished)).go (some (s + 1, 0))
    else
      { (f.mark s (if skip then .skipped else .finished)).go none with paused := none }
  else f

def Flow.back (sc : List ℕ) (f : Flow) : Flow :=
  match f.pos with
  | some (s, q + 1) => (f.mark s .back).go (some (s, q))
  | some (s + 1, 0) => (f.mark (s + 1) .back).go (some (s, scr sc s - 1))
  | _ => f

def Flow.leave (f : Flow) : Flow :=
  match f.pos with
  | some (s, _) => { f with pos := none, log := f.log ++ [(s, .left)], paused := some s }
  | none => f

def Flow.reopen (f : Flow) : Flow :=
  match f.paused with
  | some s => { f.go (some (s, 0)) with paused := none }
  | none => f

def Flow.dismiss (f : Flow) : Flow := { f with paused := none }

def Flow.answer (f : Flow) (a : ℕ) : Flow :=
  match f.pos with
  | some (s, _) => { f with answers := (s, a) :: f.answers }
  | none => f

def resume (saved : Option String) (hasLog : Bool) : Option ℕ :=
  match saved with
  | none => if hasLog then none else some 0
  | some n =>
    if n = "done" ∨ n ∈ cut then none
    else if n ∈ moved then some (steps.length - 1)
    else some ((steps.idxOf? n).getD 0)

def Flow.start (at_ : Option ℕ) (log : List (ℕ × Mark)) (answers : List (ℕ × ℕ))
    (paused : Option ℕ) : Flow :=
  match at_ with
  | some s => ⟨some (s, 0), log ++ [(s, .shown)], answers, paused⟩
  | none => ⟨none, log, answers, paused⟩

def Flow.saved (f : Flow) : String :=
  match f.pos with
  | some (s, _) => steps.getD s "done"
  | none => "done"

def Flow.wf (sc : List ℕ) (f : Flow) : Prop :=
  ∀ s q, f.pos = some (s, q) → s < sc.length ∧ q < scr sc s

theorem go_pos (f : Flow) (dest : Option (ℕ × ℕ)) : (f.go dest).pos = dest := rfl

theorem go_answers (f : Flow) (dest : Option (ℕ × ℕ)) : (f.go dest).answers = f.answers := rfl

theorem next_moves_once (sc : List ℕ) (f : Flow) (s q : ℕ) (k k' : Bool) :
    (f.next sc s q k).next sc s q k' = f.next sc s q k := by
  unfold Flow.next
  by_cases h : f.pos = some (s, q)
  · simp only [h, ite_true]
    split_ifs with h1 h2 <;> simp_all [Flow.go, Flow.mark]
  · simp [h]

theorem next_moves_one_screen (sc : List ℕ) (f : Flow) (s q : ℕ) (k : Bool)
    (h : f.pos = some (s, q)) :
    (f.next sc s q k).pos =
      if q + 1 < scr sc s then some (s, q + 1)
      else if s + 1 < sc.length then some (s + 1, 0) else none := by
  unfold Flow.next
  simp only [h, ite_true]
  split_ifs <;> rfl

theorem back_never_skips (sc : List ℕ) (f : Flow) (s q s' q' : ℕ)
    (h : f.pos = some (s, q)) (h' : (f.back sc).pos = some (s', q')) :
    (s = 0 ∧ q = 0 ∧ s' = 0 ∧ q' = 0) ∨ (s' = s ∧ q' + 1 = q) ∨
      (q = 0 ∧ s' + 1 = s ∧ q' + 1 = scr sc s') := by
  unfold Flow.back at h'
  rw [h] at h'
  rcases q with _ | q
  · rcases s with _ | s
    · simp at h'
      rw [h] at h'
      simp at h'
      left; omega
    · simp only [go_pos, Option.some.injEq, Prod.mk.injEq] at h'
      obtain ⟨e1, e2⟩ := h'
      subst e1
      have := one_le_scr sc s
      right; right; omega
  · simp only [go_pos, Option.some.injEq, Prod.mk.injEq] at h'
    obtain ⟨e1, e2⟩ := h'
    right; left; omega

theorem back_on_the_first_screen_stays (sc : List ℕ) (f : Flow) (h : f.pos = some (0, 0)) :
    f.back sc = f := by
  simp [Flow.back, h]

theorem back_is_marked (sc : List ℕ) (f : Flow) (s q : ℕ) (h : f.pos = some (s, q))
    (moves : s ≠ 0 ∨ q ≠ 0) : (s, Mark.back) ∈ (f.back sc).log := by
  unfold Flow.back
  rw [h]
  rcases q with _ | q
  · rcases s with _ | s
    · omega
    · simp [Flow.go, Flow.mark]
  · simp [Flow.go, Flow.mark]

theorem back_after_next_returns (sc : List ℕ) (f : Flow) (s q : ℕ) (k : Bool)
    (h : f.pos = some (s, q)) (hw : f.wf sc) (more : q + 1 < scr sc s ∨ s + 1 < sc.length) :
    ((f.next sc s q k).back sc).pos = f.pos := by
  obtain ⟨_, hq⟩ := hw s q h
  unfold Flow.next
  simp only [h, ite_true]
  split_ifs with h1 h2 <;> simp [Flow.back, Flow.go, Flow.mark, h] <;> omega

theorem leave_keeps_every_answer (f : Flow) : f.leave.answers = f.answers := by
  unfold Flow.leave; split <;> rfl

theorem next_keeps_every_answer (sc : List ℕ) (f : Flow) (s q : ℕ) (k : Bool) :
    (f.next sc s q k).answers = f.answers := by
  unfold Flow.next; split_ifs <;> rfl

theorem back_keeps_every_answer (sc : List ℕ) (f : Flow) : (f.back sc).answers = f.answers := by
  unfold Flow.back; split <;> rfl

theorem reopen_keeps_every_answer (f : Flow) : f.reopen.answers = f.answers := by
  unfold Flow.reopen; split <;> rfl

theorem dismiss_keeps_every_answer (f : Flow) : f.dismiss.answers = f.answers := rfl

theorem leave_ends_setup (f : Flow) : f.leave.pos = none := by
  unfold Flow.leave; split <;> simp_all

theorem reopen_after_leave_returns (f : Flow) (s q : ℕ) (h : f.pos = some (s, q)) :
    f.leave.reopen.pos = some (s, 0) := by
  simp [Flow.leave, Flow.reopen, Flow.go, h]

theorem dismiss_then_reopen_stays (f : Flow) : f.dismiss.reopen = f.dismiss := by
  simp [Flow.dismiss, Flow.reopen]

theorem resume_restarts_unknown (n : String) (h1 : n ≠ "done") (h2 : n ∉ cut)
    (h3 : n ∉ moved) (h4 : n ∉ steps) : resume (some n) false = some 0 := by
  simp [resume, h1, h2, h3, List.idxOf?_eq_none_iff.mpr h4]

theorem cut_steps_resume_done (n : String) (h : n ∈ cut) (b : Bool) : resume (some n) b = none := by
  simp [resume, h]

theorem moved_steps_resume_on_the_plan (n : String) (h : n ∈ moved) (b : Bool) :
    resume (some n) b = some (steps.idxOf "Program") := by
  simp only [moved, List.mem_cons, List.mem_nil_iff, or_false] at h
  rcases h with rfl | rfl | rfl <;> rfl

theorem resume_lands_on_its_step :
    ∀ i : Fin steps.length, resume (some (steps.get i)) false = some i.val := by
  intro i; fin_cases i <;> rfl

structure Frame where
  screen : ℕ
  scroll : ℕ
  filter : List ℕ
  typed : String
deriving DecidableEq, Repr

abbrev Stack := List Frame

def Stack.push (st : Stack) (f : Frame) : Stack := f :: st

def Stack.back : Stack → Stack
  | _ :: r@(_ :: _) => r
  | s => s

def Stack.edit : Stack → (Frame → Frame) → Stack
  | x :: r, g => g x :: r
  | [], _ => []

theorem back_after_push_restores (st : Stack) (f : Frame) (h : st ≠ []) :
    (st.push f).back = st := by
  rcases st with _ | ⟨x, r⟩
  · exact absurd rfl h
  · rfl

theorem back_twice_after_two_pushes (st : Stack) (a b : Frame) (h : st ≠ []) :
    ((st.push a).push b).back.back = st := by
  rw [back_after_push_restores (st.push a) b (List.cons_ne_nil _ _),
    back_after_push_restores st a h]

theorem edits_above_keep_the_screen_below (st : Stack) (f : Frame) (g : Frame → Frame)
    (h : st ≠ []) : ((st.push f).edit g).back = st := by
  rcases st with _ | ⟨x, r⟩
  · exact absurd rfl h
  · rfl

theorem back_keeps_the_root (x : Frame) : Stack.back [x] = [x] := rfl

theorem back_drops_one_screen (st : Stack) (h : 2 ≤ st.length) :
    (st.back).length + 1 = st.length := by
  rcases st with _ | ⟨x, _ | ⟨y, r⟩⟩ <;> simp_all [Stack.back]

end Repsilon.Nav.Setup
