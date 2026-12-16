namespace Repsilon.Daily

def dayStartHour : Nat := 4

inductive MealGroup where
  | breakfast | lunch | dinner
deriving DecidableEq, Repr

def MealGroup.name : MealGroup → String
  | .breakfast => "breakfast"
  | .lunch => "lunch"
  | .dinner => "dinner"

def mealGroup (hour : Nat) : MealGroup :=
  if dayStartHour ≤ hour ∧ hour < 11 then .breakfast
  else if 11 ≤ hour ∧ hour < 16 then .lunch
  else .dinner

def foodDaysBack (hour : Nat) : Nat := if hour < dayStartHour then 1 else 0

theorem breakfast_is_4_to_11 (h : Nat) : mealGroup h = .breakfast ↔ 4 ≤ h ∧ h < 11 := by
  unfold mealGroup dayStartHour; (repeat' split) <;> simp_all <;> omega

theorem lunch_is_11_to_16 (h : Nat) : mealGroup h = .lunch ↔ 11 ≤ h ∧ h < 16 := by
  unfold mealGroup dayStartHour; (repeat' split) <;> simp_all <;> omega

theorem dinner_is_the_rest (h : Nat) : mealGroup h = .dinner ↔ h < 4 ∨ 16 ≤ h := by
  unfold mealGroup dayStartHour; (repeat' split) <;> simp_all <;> omega

theorem after_midnight_is_last_nights_dinner (h : Nat) (hh : h < dayStartHour) :
    mealGroup h = .dinner ∧ foodDaysBack h = 1 := by
  unfold dayStartHour at hh
  exact ⟨(dinner_is_the_rest h).2 (Or.inl hh), by simp [foodDaysBack, dayStartHour, hh]⟩

theorem a_day_of_food_starts_at_4 (h : Nat) : foodDaysBack h = 0 ↔ dayStartHour ≤ h := by
  unfold foodDaysBack; (repeat' split) <;> simp_all <;> omega

end Repsilon.Daily
