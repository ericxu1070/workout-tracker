import RepsilonProofs.Water

namespace Repsilon.Daily

open Repsilon

def minutesFromWake (nowSec wakeSec : ℕ) : ℤ :=
  let m := Int.tdiv ((nowSec : ℤ) - wakeSec) 60
  if m < 0 then m + 24 * 60 else m

def expectedIntakeMl (nowSec wakeSec goalMl : ℕ) : ℤ :=
  let m := minutesFromWake nowSec wakeSec
  if m > activeHours * 60 then (if nowSec < wakeSec then 0 else goalMl) else expectedIntake m.toNat goalMl

def intakeDeficitMl (intake nowSec wakeSec goalMl : ℕ) : ℤ := expectedIntakeMl nowSec wakeSec goalMl - intake

def shouldRemind (intake nowSec wakeSec goalMl : ℕ) (lastSec : Option ℕ) : Bool :=
  if minutesFromWake nowSec wakeSec > activeHours * 60 ∨ nowSec < wakeSec then false
  else if intakeDeficitMl intake nowSec wakeSec goalMl ≤ deficitThresholdMl then false
  else match lastSec with
    | some last =>
      let since := Int.tdiv ((nowSec : ℤ) - last) 60
      !(0 ≤ since ∧ since < minReminderIntervalMinutes)
    | none => true

def expectedIntakeMlOver (nowSec wakeSec goalMl hours : ℕ) : ℤ :=
  let m := minutesFromWake nowSec wakeSec
  if m > hours * 60 then (if nowSec < wakeSec then 0 else goalMl) else expectedOver hours m.toNat goalMl

def shouldRemindOver (intake nowSec wakeSec goalMl hours : ℕ) (lastSec : Option ℕ) : Bool :=
  if minutesFromWake nowSec wakeSec > hours * 60 ∨ nowSec < wakeSec then false
  else if expectedIntakeMlOver nowSec wakeSec goalMl hours - intake ≤ deficitThresholdMl then false
  else match lastSec with
    | some last =>
      let since := Int.tdiv ((nowSec : ℤ) - last) 60
      !(0 ≤ since ∧ since < minReminderIntervalMinutes)
    | none => true

theorem expected_ml_over_fourteen_hours (now wake goal : ℕ) :
    expectedIntakeMlOver now wake goal activeHours = expectedIntakeMl now wake goal := rfl

theorem should_remind_over_fourteen_hours (i now wake goal : ℕ) (l : Option ℕ) :
    shouldRemindOver i now wake goal activeHours l = shouldRemind i now wake goal l := rfl

theorem expected_over_lies_between_nothing_and_the_goal (now wake goal hours : ℕ) :
    0 ≤ expectedIntakeMlOver now wake goal hours ∧ expectedIntakeMlOver now wake goal hours ≤ goal := by
  unfold expectedIntakeMlOver
  dsimp only
  split
  · split <;> omega
  · exact expected_over_bounds _ _ _

theorem no_reminder_before_the_usual_first_cup (i now wake goal hours : ℕ) (l : Option ℕ)
    (h : now < wake) : shouldRemindOver i now wake goal hours l = false := by
  simp [shouldRemindOver, h]

theorem the_goal_is_whole_hundreds (w : Option ℚ) (l c : ℚ) : 100 ∣ waterGoal w l c := by
  unfold waterGoal goalMinMl goalMaxMl
  set r := roundHalfUp _ * 100
  rcases le_total r 8000 with h | h
  · rw [min_eq_right h]
    rcases le_total 500 r with h' | h'
    · rw [max_eq_right h']; exact dvd_mul_left _ _
    · rw [max_eq_left h']; norm_num
  · rw [min_eq_left h, max_eq_right (by norm_num)]; norm_num

theorem tdiv_of_sub (now wake : ℕ) :
    Int.tdiv ((now : ℤ) - wake) 60 = if wake ≤ now then ((now : ℤ) - wake) / 60 else -(((wake : ℤ) - now) / 60) := by
  split
  · exact Int.tdiv_eq_ediv_of_nonneg (by omega)
  · rw [show (now : ℤ) - wake = -((wake : ℤ) - now) by ring, Int.neg_tdiv,
      Int.tdiv_eq_ediv_of_nonneg (by omega)]

theorem minutes_from_wake_in_a_day (now wake : ℕ) (hn : now < 86400) (hw : wake < 86400) :
    0 ≤ minutesFromWake now wake ∧ minutesFromWake now wake < 24 * 60 := by
  unfold minutesFromWake
  dsimp only
  rw [tdiv_of_sub]
  split <;> split <;> omega

theorem expected_lies_between_nothing_and_the_goal (now wake goal : ℕ) :
    0 ≤ expectedIntakeMl now wake goal ∧ expectedIntakeMl now wake goal ≤ goal := by
  unfold expectedIntakeMl
  dsimp only
  split
  · split <;> omega
  · exact expected_intake_bounds _ _

theorem no_reminder_before_waking (i now wake goal : ℕ) (l : Option ℕ) (h : now < wake) :
    shouldRemind i now wake goal l = false := by
  simp [shouldRemind, h]

theorem no_reminder_within_the_threshold (i now wake goal : ℕ) (l : Option ℕ)
    (h : intakeDeficitMl i now wake goal ≤ deficitThresholdMl) : shouldRemind i now wake goal l = false := by
  simp [shouldRemind, h]

theorem no_reminder_within_ninety_minutes (i now wake goal last : ℕ) (hl : last ≤ now)
    (h : now < last + 90 * 60) : shouldRemind i now wake goal (some last) = false := by
  have ht := tdiv_of_sub now last
  rw [ite_eq_left hl] at ht
  simp only [shouldRemind, ht, minReminderIntervalMinutes]
  split_ifs <;> simp; omega

end Repsilon.Daily
