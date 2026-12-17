import RepsilonProofs.Epley

namespace Repsilon.Program

inductive Tier where
  | t1 | t2 | t3
deriving DecidableEq, Repr

def Tier.stages : Tier → List (ℕ × ℕ)
  | .t1 => t1Stages
  | .t2 => t2Stages
  | .t3 => t3Stages

def Tier.id : Tier → String
  | .t1 => "t1"
  | .t2 => "t2"
  | .t3 => "t3"

structure Lift where
  weight : ℤ
  stage : ℕ
  cycleStart : ℤ
deriving DecidableEq, Repr

inductive Outcome where
  | unchanged
  | change (kind : String) (next : Lift)
  | needsFiveRm
deriving DecidableEq, Repr

def total (reps : List (Option ℕ)) (n : ℕ) : ℕ := ((reps.take n).map (·.getD 0)).sum

def logged (reps : List (Option ℕ)) (n : ℕ) : Bool :=
  (reps.take n).length == n && (reps.take n).all (·.isSome)

def progress (tier : Tier) (s : Lift) (reps : List (Option ℕ)) (inc bump : ℤ) : Outcome :=
  if reps.all (·.isNone) then .unchanged else
  let scheme := tier.stages.getD s.stage (0, 0)
  match tier with
  | .t3 =>
      match reps[scheme.1 - 1]? with
      | some (some last) =>
          if t3BumpReps ≤ last then .change "weight_increase" { s with weight := s.weight + t3Increment }
          else .unchanged
      | _ => .unchanged
  | _ =>
      if scheme.1 * scheme.2 ≤ total reps scheme.1 then
        .change "weight_increase" { s with weight := s.weight + inc }
      else if !logged reps scheme.1 then .unchanged
      else if s.stage + 1 < tier.stages.length then
        .change "stage_change" { s with stage := s.stage + 1 }
      else if tier = .t1 then .needsFiveRm
      else .change "reset" ⟨s.cycleStart + bump, 0, s.cycleStart + bump⟩

def manualEdit (s : Lift) (w : ℤ) : Lift :=
  let w' := max 0 (round5 w)
  { s with weight := w',
           cycleStart := if s.stage = 0 ∧ s.weight = s.cycleStart then w' else s.cycleStart }

structure CycleSt where
  base : ℤ
  week : ℕ
deriving DecidableEq, Repr

def earned (reps : List (Option ℕ)) (heavy : ℕ × ℕ) : Bool :=
  heavy.1 ≤ reps.length && (reps.take heavy.1).all fun r => match r with
    | some x => decide (heavy.2 ≤ x)
    | none => false

def advance (s : CycleSt) (reps : List (Option ℕ)) (bump : ℤ) (weeks : List (ℕ × ℕ)) :
    Option (String × CycleSt) :=
  if reps.all (·.isNone) then none
  else if s.week + 1 < weeks.length then some ("week_advance", ⟨s.base, s.week + 1⟩)
  else if earned reps (weeks.getLastD (0, 0)) then some ("cycle_up", ⟨max 0 (s.base + bump), 0⟩)
  else some ("cycle_repeat", ⟨s.base, 0⟩)

def cycleWeight (s : CycleSt) (step : ℤ) : ℤ := max 0 (s.base + s.week * step)

def cycleManualEdit (s : CycleSt) (w step : ℤ) : CycleSt :=
  ⟨max 0 (round5 w - s.week * step), s.week⟩

def restSec (reps : ℕ) : ℕ :=
  if reps ≤ waveHeavyUpTo then waveRestHeavy
  else if reps ≤ waveMidUpTo then waveRestMid
  else waveRestLight

inductive Plan where
  | weight (weeks : ℕ)
  | reps (top : ℕ)
  | keep
deriving DecidableEq, Repr

structure PlanSt where
  weight : ℤ
  reps : ℕ
  week : ℤ
deriving DecidableEq, Repr

def Plan.valid : Plan → Bool
  | .weight weeks => weeks ≤ planWeeksMax
  | _ => true

def weekOf (epochDay : ℤ) : ℤ := (epochDay + 3) / 7

def planAdvance (p : Plan) (s : PlanSt) (reps : List (Option ℕ)) (sets bottom : ℕ) (week delta : ℤ)
    (step : ℕ) : Option (String × PlanSt) :=
  if reps.all (·.isNone) then none else
  match p with
  | .weight weeks =>
      if earned reps (sets, s.reps) ∧ (weeks = 0 ∨ s.week + weeks ≤ week) then
        some ("weight_increase", ⟨max 0 (s.weight + delta), s.reps, week⟩)
      else none
  | .reps top =>
      if earned reps (sets, top) ∧ delta ≠ 0 then
        some ("weight_increase", ⟨max 0 (s.weight + delta), bottom, week⟩)
      else if s.reps < top ∧ earned reps (sets, s.reps) then
        some ("stage_change", ⟨s.weight, min top (s.reps + step), s.week⟩)
      else none
  | .keep => none

end Repsilon.Program
