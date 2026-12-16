import RepsilonProofs.Epley

namespace Repsilon.Daily

def defaultGoalMl : ℕ := 2500
def deficitThresholdMl : ℤ := 500
def minReminderIntervalMinutes : ℤ := 90
def activeHours : ℕ := 14
def mlPerKg : ℚ := 30
def liftMlPerHour : ℚ := 500
def cardioMlPerHour : ℚ := 1000
def maxActivityMl : ℚ := 2000
def goalMinMl : ℤ := 500
def goalMaxMl : ℤ := 8000
def kgPerLb : ℚ := 45359237 / 100000000

def recommendedMl (weightLb : Option ℚ) (liftSec cardioSec : ℕ) : ℤ :=
  let base := (weightLb.map (· * kgPerLb * mlPerKg)).getD (defaultGoalMl : ℚ)
  let activity := ((liftSec : ℚ) * liftMlPerHour + cardioSec * cardioMlPerHour) / 3600
  max goalMinMl (min goalMaxMl (roundHalfUp ((base + min activity maxActivityMl) / 100) * 100))

def minutesFromWake (nowSec wakeSec : ℕ) : ℤ :=
  let m := Int.tdiv ((nowSec : ℤ) - wakeSec) 60
  if m < 0 then m + 24 * 60 else m

def expectedIntakeMl (nowSec wakeSec goalMl : ℕ) : ℤ :=
  let total : ℤ := activeHours * 60
  let m := minutesFromWake nowSec wakeSec
  if m > total then (if nowSec < wakeSec then 0 else goalMl) else m * goalMl / total

def intakeDeficitMl (intake nowSec wakeSec goalMl : ℕ) : ℤ := expectedIntakeMl nowSec wakeSec goalMl - intake

def shouldRemind (intake nowSec wakeSec goalMl : ℕ) (lastSec : Option ℕ) : Bool :=
  if minutesFromWake nowSec wakeSec > activeHours * 60 ∨ nowSec < wakeSec then false
  else if intakeDeficitMl intake nowSec wakeSec goalMl ≤ deficitThresholdMl then false
  else match lastSec with
    | some last =>
      let since := Int.tdiv ((nowSec : ℤ) - last) 60
      !(0 ≤ since ∧ since < minReminderIntervalMinutes)
    | none => true

theorem the_goal_is_a_clamped_hundred (w : Option ℚ) (l c : ℕ) :
    goalMinMl ≤ recommendedMl w l c ∧ recommendedMl w l c ≤ goalMaxMl ∧ 100 ∣ recommendedMl w l c := by
  unfold recommendedMl goalMinMl goalMaxMl
  dsimp only
  refine ⟨le_max_left _ _, max_le (by norm_num) (min_le_left _ _), ?_⟩
  set r := roundHalfUp _ * 100
  rcases le_total r 8000 with h | h
  · rw [min_eq_right h]
    rcases le_total 500 r with h' | h'
    · rw [max_eq_right h']; exact dvd_mul_left _ _
    · rw [max_eq_left h']; norm_num
  · rw [min_eq_left h, max_eq_right (by norm_num)]; norm_num

theorem activity_adds_at_most_two_litres (w : ℚ) (l c : ℕ) :
    recommendedMl (some w) l c ≤ recommendedMl (some w) 0 0 + 2000 := by
  unfold recommendedMl
  simp only [Option.map_some, Option.getD_some, Nat.cast_zero, zero_mul, add_zero, zero_div]
  have hmin : min (((l : ℚ) * liftMlPerHour + c * cardioMlPerHour) / 3600) maxActivityMl ≤ 2000 :=
    min_le_right _ _
  have h0 : min (0 : ℚ) maxActivityMl = 0 := by simp [maxActivityMl]
  rw [h0, add_zero]
  set b := w * kgPerLb * mlPerKg
  have hr : roundHalfUp ((b + min (((l : ℚ) * liftMlPerHour + c * cardioMlPerHour) / 3600) maxActivityMl) / 100) ≤
      roundHalfUp (b / 100) + 20 := by
    have := roundHalfUp_mono (x := (b + min (((l : ℚ) * liftMlPerHour + c * cardioMlPerHour) / 3600) maxActivityMl) / 100)
      (y := b / 100 + 20) (by linarith)
    unfold roundHalfUp at this ⊢
    rw [show b / 100 + 20 + 1 / 2 = (b / 100 + 1 / 2) + (20 : ℤ) by push_cast; ring, Int.floor_add_intCast] at this
    exact this
  simp only [goalMinMl, goalMaxMl]
  omega

theorem tdiv_of_sub (now wake : ℕ) :
    Int.tdiv ((now : ℤ) - wake) 60 = if wake ≤ now then ((now : ℤ) - wake) / 60 else -(((wake : ℤ) - now) / 60) := by
  split
  · exact Int.tdiv_eq_ediv_of_nonneg (by omega)
  · rw [show (now : ℤ) - wake = -((wake : ℤ) - now) by ring, Int.neg_tdiv,
      Int.tdiv_eq_ediv_of_nonneg (by omega)]

theorem minutes_from_wake_in_a_day (now wake : ℕ) (hw : wake < 86400) :
    0 ≤ minutesFromWake now wake ∧ minutesFromWake now wake < 24 * 60 ∨ 86400 ≤ now := by
  unfold minutesFromWake
  dsimp only
  rw [tdiv_of_sub]
  by_cases h : now < 86400
  · left; split <;> split <;> omega
  · right; omega

theorem expected_lies_between_nothing_and_the_goal (now wake goal : ℕ) (hn : now < 86400) (hw : wake < 86400) :
    0 ≤ expectedIntakeMl now wake goal ∧ expectedIntakeMl now wake goal ≤ goal := by
  have hm := (minutes_from_wake_in_a_day now wake hw).resolve_right (by omega)
  unfold expectedIntakeMl activeHours
  dsimp only
  split
  · split <;> omega
  · rename_i h
    push Not at h
    constructor
    · exact Int.ediv_nonneg (mul_nonneg hm.1 (by omega)) (by norm_num)
    · rw [Int.ediv_le_iff_le_mul (by norm_num)]
      have : minutesFromWake now wake * goal ≤ (14 * 60 : ℤ) * goal :=
        mul_le_mul_of_nonneg_right (by push_cast at h; omega) (by omega)
      push_cast at this ⊢
      nlinarith

theorem no_reminder_before_waking (i now wake goal : ℕ) (l : Option ℕ) (h : now < wake) :
    shouldRemind i now wake goal l = false := by
  simp [shouldRemind, h]

theorem no_reminder_within_the_threshold (i now wake goal : ℕ) (l : Option ℕ)
    (h : intakeDeficitMl i now wake goal ≤ deficitThresholdMl) : shouldRemind i now wake goal l = false := by
  unfold shouldRemind; split <;> simp [h]

theorem no_reminder_within_ninety_minutes (i now wake goal last : ℕ) (hl : last ≤ now)
    (h : now < last + 90 * 60) : shouldRemind i now wake goal (some last) = false := by
  have ht := tdiv_of_sub now last
  rw [if_pos hl] at ht
  simp only [shouldRemind, ht, minReminderIntervalMinutes]
  split_ifs <;> simp <;> omega

end Repsilon.Daily
