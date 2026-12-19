import RepsilonProofs.Epley

namespace Repsilon

def activityMl (liftSec cardioSec : ℚ) : ℚ :=
  (liftSec * liftMlPerHour + cardioSec * cardioMlPerHour) / 3600

def baseMl : Option ℚ → ℚ
  | some lb => lb * kgPerLb * mlPerKg
  | none => defaultGoalMl

def waterGoal (lb : Option ℚ) (liftSec cardioSec : ℚ) : ℤ :=
  max goalMinMl (min goalMaxMl
    (roundHalfUp ((baseMl lb + min (activityMl liftSec cardioSec) maxActivityMl) / 100) * 100))

theorem water_goal_bounds (lb : Option ℚ) (l c : ℚ) :
    goalMinMl ≤ waterGoal lb l c ∧ waterGoal lb l c ≤ goalMaxMl := by
  unfold waterGoal
  exact ⟨le_max_left _ _, max_le (by norm_num [goalMinMl, goalMaxMl]) (min_le_left _ _)⟩

theorem water_goal_at_least_floor (lb : Option ℚ) (l c : ℚ) : 500 ≤ waterGoal lb l c :=
  (water_goal_bounds lb l c).1

theorem activity_capped (l c : ℚ) : min (activityMl l c) maxActivityMl ≤ 2000 := by
  unfold maxActivityMl
  exact min_le_right _ _

theorem water_goal_mono_weight {a b : ℚ} (h : a ≤ b) (l c : ℚ) :
    waterGoal (some a) l c ≤ waterGoal (some b) l c := by
  have hb : baseMl (some a) ≤ baseMl (some b) := by
    simp only [baseMl, kgPerLb, mlPerKg]
    nlinarith
  unfold waterGoal
  apply max_le_max le_rfl
  apply min_le_min le_rfl
  have := roundHalfUp_mono (x := (baseMl (some a) + min (activityMl l c) maxActivityMl) / 100)
    (y := (baseMl (some b) + min (activityMl l c) maxActivityMl) / 100) (by linarith)
  linarith

theorem water_goal_mono_activity (lb : Option ℚ) {l l' c c' : ℚ} (hl : l ≤ l') (hc : c ≤ c') :
    waterGoal lb l c ≤ waterGoal lb l' c' := by
  unfold waterGoal
  apply max_le_max le_rfl
  apply min_le_min le_rfl
  have : activityMl l c ≤ activityMl l' c' := by
    unfold activityMl liftMlPerHour cardioMlPerHour
    apply div_le_div_of_nonneg_right _ (by norm_num)
    linarith
  have := roundHalfUp_mono (x := (baseMl lb + min (activityMl l c) maxActivityMl) / 100)
    (y := (baseMl lb + min (activityMl l' c') maxActivityMl) / 100)
    (by linarith [min_le_min_right maxActivityMl this])
  linarith

theorem water_goal_180_lb_rest_day : waterGoal (some 180) 0 0 = 2400 := by
  unfold waterGoal
  have : roundHalfUp ((baseMl (some 180) + min (activityMl 0 0) maxActivityMl) / 100) = 24 := by
    apply roundHalfUp_eq
    norm_num [baseMl, activityMl, kgPerLb, mlPerKg, maxActivityMl, abs_lt]
  rw [this]
  norm_num [goalMinMl, goalMaxMl]

theorem water_goal_no_weigh_in_rest_day : waterGoal none 0 0 = 2500 := by
  unfold waterGoal
  have : roundHalfUp ((baseMl none + min (activityMl 0 0) maxActivityMl) / 100) = 25 := by
    apply roundHalfUp_eq
    norm_num [baseMl, activityMl, defaultGoalMl, maxActivityMl, abs_lt]
  rw [this]
  norm_num [goalMinMl, goalMaxMl]

theorem kg_per_lb_is_exact : kgPerLb = 45359237 / 100000000 := by norm_num [kgPerLb]

def expectedIntake (minutes goal : ℕ) : ℤ :=
  if activeHours * 60 < minutes then goal else roundHalfUp ((minutes : ℚ) / (activeHours * 60) * goal)

theorem expected_intake_bounds (m g : ℕ) : 0 ≤ expectedIntake m g ∧ expectedIntake m g ≤ g := by
  unfold expectedIntake activeHours roundHalfUp
  split_ifs with h
  · exact ⟨by positivity, le_rfl⟩
  · push Not at h
    have hm : (m : ℚ) ≤ 840 := by exact_mod_cast h
    constructor
    · exact Int.floor_nonneg.mpr (by positivity)
    · apply Int.floor_le_iff.mpr
      have : (m : ℚ) / (14 * 60) * g ≤ g := by
        have : (m : ℚ) / (14 * 60) ≤ 1 := by rw [div_le_one (by norm_num)]; linarith
        nlinarith [(Nat.cast_nonneg g : (0 : ℚ) ≤ g)]
      push_cast
      linarith

theorem expected_intake_mono {a b : ℕ} (h : a ≤ b) (g : ℕ) :
    expectedIntake a g ≤ expectedIntake b g := by
  have ha := (expected_intake_bounds a g).2
  by_cases h2 : activeHours * 60 < b
  · have : expectedIntake b g = g := by simp [expectedIntake, h2]
    rw [this]
    exact ha
  · have h1 : ¬ activeHours * 60 < a := by omega
    simp only [expectedIntake, h1, h2, ite_false]
    apply roundHalfUp_mono
    apply mul_le_mul_of_nonneg_right _ (by positivity)
    apply div_le_div_of_nonneg_right (by exact_mod_cast h) (by norm_num [activeHours])

theorem expected_intake_full_at_end (g : ℕ) : expectedIntake (activeHours * 60) g = g := by
  unfold expectedIntake activeHours
  norm_num [roundHalfUp]

theorem expected_intake_nearest_ml (m g : ℕ) (h : m ≤ activeHours * 60) :
    |(expectedIntake m g : ℚ) - m / (activeHours * 60) * g| ≤ 1 / 2 := by
  unfold expectedIntake
  rw [ite_eq_right (by omega)]
  exact roundHalfUp_near _

theorem expected_intake_in_whole_ml (m g : ℕ) (h : m ≤ activeHours * 60) :
    expectedIntake m g = ((2 * m * g + 840 : ℕ) : ℤ) / 1680 := by
  unfold expectedIntake roundHalfUp
  rw [ite_eq_right (by omega)]
  have : (m : ℚ) / (activeHours * 60) * g + 1 / 2 = (((2 * m * g + 840 : ℕ) : ℤ) : ℚ) / ((1680 : ℕ) : ℚ) := by
    unfold activeHours; push_cast; ring
  rw [this, Rat.floor_intCast_div_natCast]
  rfl

def expectedOver (hours minutes goal : ℕ) : ℤ :=
  if hours * 60 < minutes then goal else roundHalfUp ((minutes : ℚ) / (hours * 60) * goal)

theorem expected_over_fourteen_hours (m g : ℕ) : expectedOver activeHours m g = expectedIntake m g := rfl

theorem expected_over_bounds (h m g : ℕ) : 0 ≤ expectedOver h m g ∧ expectedOver h m g ≤ g := by
  unfold expectedOver roundHalfUp
  split_ifs with hm
  · exact ⟨by positivity, le_rfl⟩
  · push Not at hm
    have hq : (m : ℚ) ≤ h * 60 := by exact_mod_cast hm
    have h1 : (m : ℚ) / (h * 60) ≤ 1 := div_le_one_of_le₀ hq (by positivity)
    have h0 : 0 ≤ (m : ℚ) / (h * 60) := by positivity
    constructor
    · exact Int.floor_nonneg.mpr (by positivity)
    · apply Int.floor_le_iff.mpr
      have : (m : ℚ) / (h * 60) * g ≤ g := by
        nlinarith [(Nat.cast_nonneg g : (0 : ℚ) ≤ g)]
      push_cast
      linarith

theorem expected_over_full_at_end (h g : ℕ) (hh : 0 < h) : expectedOver h (h * 60) g = g := by
  unfold expectedOver
  rw [ite_eq_right (lt_irrefl _)]
  have : ((h * 60 : ℕ) : ℚ) / (h * 60) = 1 := by
    push_cast; exact div_self (by positivity)
  rw [this, one_mul]
  unfold roundHalfUp
  rw [Int.floor_eq_iff]
  constructor <;> push_cast <;> linarith

def remindsOnDeficit (deficit : ℤ) : Prop := deficitThresholdMl < deficit

theorem no_reminder_at_exactly_500 : ¬ remindsOnDeficit 500 := by
  norm_num [remindsOnDeficit, deficitThresholdMl]

theorem reminder_at_501 : remindsOnDeficit 501 := by
  norm_num [remindsOnDeficit, deficitThresholdMl]

end Repsilon
