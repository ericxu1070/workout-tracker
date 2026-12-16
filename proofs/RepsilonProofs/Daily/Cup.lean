import RepsilonProofs.Epley

namespace Repsilon.Daily

def loggedPour (fill : ℚ) (cupMl : ℕ) : Option ℤ :=
  if 1 / 10 ≤ fill then some (roundHalfUp (fill * cupMl)) else none

theorem a_short_pour_logs_nothing (fill : ℚ) (c : ℕ) (h : fill < 1 / 10) : loggedPour fill c = none := by
  unfold loggedPour; exact ite_eq_right (not_le.2 h)

theorem a_pour_logs_at_most_the_cup (fill : ℚ) (c : ℕ) (h : fill ≤ 1) (ml : ℤ)
    (hm : loggedPour fill c = some ml) : ml ≤ c := by
  unfold loggedPour at hm
  split at hm
  · rename_i h1
    cases hm
    have := roundHalfUp_mono (x := fill * c) (y := (c : ℤ)) (by
      push_cast; nlinarith [(Nat.cast_nonneg c : (0 : ℚ) ≤ c)])
    unfold roundHalfUp at this ⊢
    have hc : ⌊((c : ℤ) : ℚ) + 1 / 2⌋ = c := by
      rw [Int.floor_eq_iff]; constructor <;> push_cast <;> linarith
    rw [hc] at this; exact this
  · cases hm

theorem a_fuller_pour_logs_no_less (f g : ℚ) (c : ℕ) (hf : 1 / 10 ≤ f) (hfg : f ≤ g) :
    ∃ a b, loggedPour f c = some a ∧ loggedPour g c = some b ∧ a ≤ b := by
  refine ⟨_, _, ite_eq_left hf, ite_eq_left (hf.trans hfg), roundHalfUp_mono ?_⟩
  exact mul_le_mul_of_nonneg_right hfg (Nat.cast_nonneg c)

def fillDrain (ease : ℚ → ℚ) (start fillT drainT t : ℚ) : ℚ :=
  if t < fillT then start + (1 - start) * ease (t / fillT)
  else (if 0 < fillT then 1 else start) * (1 - ease (min ((t - fillT) / drainT) 1))

theorem the_cup_stays_between_empty_and_full (ease : ℚ → ℚ) (he : ∀ x, 0 ≤ ease x ∧ ease x ≤ 1)
    (start fillT drainT t : ℚ) (hs : 0 ≤ start) (hs1 : start ≤ 1) :
    0 ≤ fillDrain ease start fillT drainT t ∧ fillDrain ease start fillT drainT t ≤ 1 := by
  unfold fillDrain
  split
  · obtain ⟨h0, h1⟩ := he (t / fillT)
    constructor <;> nlinarith
  · obtain ⟨h0, h1⟩ := he (min ((t - fillT) / drainT) 1)
    split <;> constructor <;> nlinarith

theorem the_cup_ends_empty (ease : ℚ → ℚ) (h1 : ease 1 = 1) (start fillT drainT t : ℚ)
    (hd : 0 < drainT) (ht : fillT + drainT ≤ t) : fillDrain ease start fillT drainT t = 0 := by
  unfold fillDrain
  rw [ite_eq_right (by linarith), min_eq_right ((one_le_div hd).2 (by linarith)), h1]
  ring

theorem the_drain_starts_where_the_fill_ends (ease : ℚ → ℚ) (h0 : ease 0 = 0) (h1 : ease 1 = 1)
    (start fillT drainT : ℚ) (hf : 0 < fillT) :
    start + (1 - start) * ease (fillT / fillT) = fillDrain ease start fillT drainT fillT := by
  unfold fillDrain
  rw [ite_eq_right (lt_irrefl _), ite_eq_left hf, div_self hf.ne', h1, sub_self, zero_div,
    min_eq_left zero_le_one, h0]
  ring

end Repsilon.Daily
