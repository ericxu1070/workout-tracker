import Mathlib.Tactic
import RepsilonProofs.Daily.Meals

namespace Repsilon.Daily

def reminderDays : ℕ := 14
def dayStartMin : ℤ := dayStartHour * 60
def dayMin : ℤ := 24 * 60

def logicalDay (now : ℤ) : ℤ := now / dayMin - if now % dayMin < dayStartMin then 1 else 0

def fireAt (d : ℤ) (minute : ℕ) : ℤ := (if (minute : ℤ) < dayStartMin then d + 1 else d) * dayMin + minute

def slot (now : ℤ) (minute : ℕ) (done : List ℤ) (i : ℕ) : Option ℤ :=
  if now < fireAt (logicalDay now + i) minute ∧ fireAt (logicalDay now + i) minute / dayMin ∉ done
  then some (fireAt (logicalDay now + i) minute) else none

def fixedTimes (now : ℤ) (minute : ℕ) (done : List ℤ) : List ℤ :=
  (List.range reminderDays).filterMap (slot now minute done)

theorem slot_eq_some {now : ℤ} {m : ℕ} {done : List ℤ} {i : ℕ} {t : ℤ} (h : slot now m done i = some t) :
    t = fireAt (logicalDay now + i) m ∧ now < t ∧ t / dayMin ∉ done := by
  unfold slot at h
  by_cases hc : now < fireAt (logicalDay now + i) m ∧ fireAt (logicalDay now + i) m / dayMin ∉ done
  · rw [ite_eq_left hc, Option.some.injEq] at h
    subst h; exact ⟨rfl, hc⟩
  · rw [ite_eq_right hc] at h; exact absurd h (by simp)

theorem fire_at_steps_a_day (d : ℤ) (m : ℕ) : fireAt (d + 1) m = fireAt d m + dayMin := by
  unfold fireAt; split <;> ring

theorem a_time_before_four_fires_the_next_date (d : ℤ) (m : ℕ) (h : m < 240) :
    fireAt d m / dayMin = d + 1 := by
  unfold fireAt dayStartMin dayStartHour dayMin; split <;> omega

theorem a_time_from_four_fires_that_date (d : ℤ) (m : ℕ) (h : 240 ≤ m) (h' : m < 1440) :
    fireAt d m / dayMin = d := by
  unfold fireAt dayStartMin dayStartHour dayMin; split <;> omega

theorem three_fifty_nine_is_yesterday (d : ℤ) : logicalDay (d * dayMin + 239) = d - 1 := by
  unfold logicalDay dayMin dayStartMin dayStartHour; omega

theorem four_is_today (d : ℤ) : logicalDay (d * dayMin + 240) = d := by
  unfold logicalDay dayMin dayStartMin dayStartHour; omega

theorem every_time_is_ahead (now : ℤ) (m : ℕ) (done : List ℤ) : ∀ t ∈ fixedTimes now m done, now < t := by
  intro t ht
  obtain ⟨i, -, hi⟩ := List.mem_filterMap.1 ht
  exact (slot_eq_some hi).2.1

theorem now_exactly_is_not_ahead (now : ℤ) (m : ℕ) (done : List ℤ) : now ∉ fixedTimes now m done :=
  fun h => lt_irrefl _ (every_time_is_ahead now m done now h)

theorem a_done_date_is_quiet (now : ℤ) (m : ℕ) (done : List ℤ) :
    ∀ t ∈ fixedTimes now m done, t / dayMin ∉ done := by
  intro t ht
  obtain ⟨i, -, hi⟩ := List.mem_filterMap.1 ht
  exact (slot_eq_some hi).2.2

theorem fire_at_days_on (d : ℤ) (m k : ℕ) : fireAt (d + k) m = fireAt d m + k * dayMin := by
  induction k with
  | zero => simp
  | succ k ih => push_cast; rw [← add_assoc, fire_at_steps_a_day, ih]; ring

theorem times_rise (now : ℤ) (m : ℕ) (done : List ℤ) : (fixedTimes now m done).Pairwise (· < ·) := by
  unfold fixedTimes
  rw [List.pairwise_filterMap]
  refine List.pairwise_lt_range.imp fun {i j} hij => ?_
  intro a ha b hb
  rw [(slot_eq_some ha).1, (slot_eq_some hb).1, fire_at_days_on, fire_at_days_on]
  have : (i : ℤ) < j := by exact_mod_cast hij
  unfold dayMin; nlinarith

theorem at_most_two_weeks (now : ℤ) (m : ℕ) (done : List ℤ) : (fixedTimes now m done).length ≤ 14 :=
  (List.length_filterMap_le _ _).trans (by simp [reminderDays])

theorem no_date_done_leaves_a_time_each_day (now : ℤ) (m : ℕ) (i : ℕ) (h1 : 1 ≤ i) (h2 : i < 14)
    (hm : m < 1440) : fireAt (logicalDay now + i) m ∈ fixedTimes now m [] := by
  refine List.mem_filterMap.2 ⟨i, List.mem_range.2 (by simp [reminderDays]; omega), ?_⟩
  suffices hlt : now < fireAt (logicalDay now + i) m by simp [slot, hlt]
  rw [fire_at_days_on]
  unfold fireAt logicalDay dayMin dayStartMin dayStartHour
  have : (1 : ℤ) ≤ i := by exact_mod_cast h1
  split <;> split <;> omega

end Repsilon.Daily
