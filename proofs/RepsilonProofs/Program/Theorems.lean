import RepsilonProofs.Program.Model

namespace Repsilon.Program

theorem progress_keeps_stage_in_range {tier : Tier} {s s' : Lift} {reps : List (Option ℕ)}
    {inc bump : ℤ} {k : String} (h : s.stage < tier.stages.length)
    (hp : progress tier s reps inc bump = .change k s') : s'.stage < tier.stages.length := by
  cases tier <;> unfold progress at hp <;> simp only at hp <;> (repeat' split at hp) <;>
    cases hp <;> simp_all [Tier.stages, t1Stages, t2Stages, t3Stages]

theorem pass_iff_reps_reach_the_scheme {tier : Tier} (ht : tier ≠ .t3) (s : Lift)
    (reps : List (Option ℕ)) (inc bump : ℤ) (hsome : reps.all (·.isNone) = false) :
    progress tier s reps inc bump = .change "weight_increase" { s with weight := s.weight + inc } ↔
      (tier.stages.getD s.stage (0, 0)).1 * (tier.stages.getD s.stage (0, 0)).2 ≤
        total reps (tier.stages.getD s.stage (0, 0)).1 := by
  cases tier
  all_goals try exact absurd rfl ht
  all_goals
    unfold progress
    simp only [hsome, Bool.false_eq_true, ↓reduceIte]
    split_ifs <;> simp_all

theorem fail_moves_one_stage {tier : Tier} (ht : tier ≠ .t3) (s : Lift) (reps : List (Option ℕ))
    (inc bump : ℤ) (hsome : reps.all (·.isNone) = false)
    (hfail : total reps (tier.stages.getD s.stage (0, 0)).1 <
      (tier.stages.getD s.stage (0, 0)).1 * (tier.stages.getD s.stage (0, 0)).2)
    (hnext : s.stage + 1 < tier.stages.length) :
    progress tier s reps inc bump = .change "stage_change" { s with stage := s.stage + 1 } := by
  cases tier
  all_goals try exact absurd rfl ht
  all_goals
    unfold progress
    simpa [hsome, hnext, List.getD_eq_getElem?_getD] using hfail

theorem t1_fail_at_last_stage_asks_for_a_5rm (s : Lift) (reps : List (Option ℕ)) (inc bump : ℤ)
    (hsome : reps.all (·.isNone) = false) (hs : s.stage = 2)
    (hfail : total reps 10 < 10) : progress .t1 s reps inc bump = .needsFiveRm := by
  unfold progress
  simp [hsome, hs, Tier.stages, t1Stages]
  omega

theorem t2_fail_at_last_stage_resets (s : Lift) (reps : List (Option ℕ)) (inc bump : ℤ)
    (hsome : reps.all (·.isNone) = false) (hs : s.stage = 2) (hfail : total reps 3 < 18) :
    progress .t2 s reps inc bump = .change "reset" ⟨s.cycleStart + bump, 0, s.cycleStart + bump⟩ := by
  unfold progress
  simp [hsome, hs, Tier.stages, t2Stages]
  omega

theorem t3_bumps_iff_last_set_reaches_25 (s : Lift) (reps : List (Option ℕ)) (inc bump : ℤ)
    (hsome : reps.all (·.isNone) = false) (hs : s.stage = 0) (last : ℕ) (hl : reps[2]? = some (some last)) :
    (progress .t3 s reps inc bump = .change "weight_increase" { s with weight := s.weight + 5 }) ↔
      25 ≤ last := by
  unfold progress
  simp [hsome, hs, Tier.stages, t3Stages, hl, t3BumpReps, t3Increment]

theorem nothing_logged_changes_nothing (tier : Tier) (s : Lift) (inc bump : ℤ) (n : ℕ) :
    progress tier s (List.replicate n none) inc bump = .unchanged := by
  simp [progress, List.all_replicate]

theorem manual_edit_on_the_plates (s : Lift) (w : ℤ) :
    0 ≤ (manualEdit s w).weight ∧ 5 ∣ (manualEdit s w).weight := by
  simp only [manualEdit, round5]
  refine ⟨le_max_left _ _, ?_⟩
  rcases le_total 0 (roundHalfUp ((w : ℚ) / 5) * 5) with h | h
  · rw [max_eq_right h]; exact Dvd.intro_left _ rfl
  · rw [max_eq_left h]; exact dvd_zero 5

theorem advance_keeps_week_in_range {s s' : CycleSt} {reps : List (Option ℕ)} {bump : ℤ}
    {weeks : List (ℕ × ℕ)} {k : String} (hw : 0 < weeks.length)
    (h : advance s reps bump weeks = some (k, s')) : s'.week < weeks.length := by
  unfold advance at h
  split_ifs at h with h1 h2 h3 <;> simp at h <;> obtain ⟨-, rfl⟩ := h <;> simpa

theorem three_weeks_then_the_cycle_turns (base : ℤ) (reps : List (Option ℕ)) (bump : ℤ)
    (hsome : reps.all (·.isNone) = false) :
    advance ⟨base, 0⟩ reps bump (cycleWave) = some ("week_advance", ⟨base, 1⟩) ∧
    advance ⟨base, 1⟩ reps bump (cycleWave) = some ("week_advance", ⟨base, 2⟩) ∧
    (advance ⟨base, 2⟩ reps bump (cycleWave)).map (·.2.week) = some 0 := by
  simp [advance, hsome, cycleWave]
  split_ifs <;> simp

theorem cycle_up_bumps_once (base : ℤ) (reps : List (Option ℕ)) (bump : ℤ) (hb : 0 ≤ base)
    (hp : 0 ≤ bump) (hsome : reps.all (·.isNone) = false) (he : earned reps (3, 8) = true) :
    advance ⟨base, 2⟩ reps bump cycleWave = some ("cycle_up", ⟨base + bump, 0⟩) := by
  simp [advance, hsome, cycleWave, he]
  omega

theorem cycle_weight_never_negative (s : CycleSt) (step : ℤ) : 0 ≤ cycleWeight s step :=
  le_max_left _ _

theorem rest_falls_as_reps_rise {a b : ℕ} (h : a ≤ b) : restSec b ≤ restSec a := by
  by_cases h1 : b ≤ 5 <;> by_cases h2 : b ≤ 10 <;> by_cases h3 : a ≤ 5 <;> by_cases h4 : a ≤ 10 <;>
    simp [restSec, waveHeavyUpTo, waveMidUpTo, waveRestHeavy, waveRestMid, waveRestLight, h1, h2, h3, h4] <;>
    omega

end Repsilon.Program
