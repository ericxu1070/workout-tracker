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
    (hall : logged reps (tier.stages.getD s.stage (0, 0)).1 = true)
    (hfail : total reps (tier.stages.getD s.stage (0, 0)).1 <
      (tier.stages.getD s.stage (0, 0)).1 * (tier.stages.getD s.stage (0, 0)).2)
    (hnext : s.stage + 1 < tier.stages.length) :
    progress tier s reps inc bump = .change "stage_change" { s with stage := s.stage + 1 } := by
  cases tier
  all_goals try exact absurd rfl ht
  all_goals
    unfold progress
    simp only [List.getD_eq_getElem?_getD] at hall hfail
    simpa [hsome, hnext, hall, List.getD_eq_getElem?_getD] using hfail

theorem t1_fail_at_last_stage_asks_for_a_5rm (s : Lift) (reps : List (Option ℕ)) (inc bump : ℤ)
    (hsome : reps.all (·.isNone) = false) (hs : s.stage = 2) (hall : logged reps 10 = true)
    (hfail : total reps 10 < 10) : progress .t1 s reps inc bump = .needsFiveRm := by
  unfold progress
  simp [hsome, hs, hall, Tier.stages, t1Stages]
  omega

theorem t2_fail_at_last_stage_resets (s : Lift) (reps : List (Option ℕ)) (inc bump : ℤ)
    (hsome : reps.all (·.isNone) = false) (hs : s.stage = 2) (hall : logged reps 3 = true)
    (hfail : total reps 3 < 18) :
    progress .t2 s reps inc bump = .change "reset" ⟨s.cycleStart + bump, 0, s.cycleStart + bump⟩ := by
  unfold progress
  simp [hsome, hs, hall, Tier.stages, t2Stages]
  omega

theorem an_unlogged_set_fails_no_stage {tier : Tier} (ht : tier ≠ .t3) (s : Lift)
    (reps : List (Option ℕ)) (inc bump : ℤ)
    (hun : logged reps (tier.stages.getD s.stage (0, 0)).1 = false) :
    progress tier s reps inc bump = .unchanged ∨
      progress tier s reps inc bump = .change "weight_increase" { s with weight := s.weight + inc } := by
  cases tier
  all_goals try exact absurd rfl ht
  all_goals
    unfold progress
    simp only [hun, Bool.not_false, ↓reduceIte]
    split_ifs <;> simp_all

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

theorem plan_keep_never_moves (s : PlanSt) (reps : List (Option ℕ)) (sets bottom : ℕ) (week delta : ℤ)
    (step : ℕ) : planAdvance .keep s reps sets bottom week delta step = none := by
  unfold planAdvance; split_ifs <;> rfl

theorem plan_nothing_logged_moves_nothing (p : Plan) (s : PlanSt) (n sets bottom : ℕ) (week delta : ℤ)
    (step : ℕ) : planAdvance p s (List.replicate n none) sets bottom week delta step = none := by
  simp [planAdvance, List.all_replicate]

theorem plan_load_never_drops {p : Plan} {s s' : PlanSt} {reps : List (Option ℕ)} {sets bottom step : ℕ}
    {week delta : ℤ} {k : String} (hw : 0 ≤ s.weight) (hd : 0 ≤ delta)
    (h : planAdvance p s reps sets bottom week delta step = some (k, s')) : s.weight ≤ s'.weight := by
  unfold planAdvance at h
  split_ifs at h <;> cases p <;> simp only at h <;> (repeat' split_ifs at h) <;> simp at h <;>
    obtain ⟨-, rfl⟩ := h <;> simp <;> omega

theorem plan_load_rises_only_at_full_reps {p : Plan} {s s' : PlanSt} {reps : List (Option ℕ)}
    {sets bottom step : ℕ} {week delta : ℤ} {k : String}
    (h : planAdvance p s reps sets bottom week delta step = some (k, s')) (hr : s'.weight ≠ s.weight) :
    earned reps (sets, s.reps) = true ∨ ∃ top, p = .reps top ∧ earned reps (sets, top) = true := by
  unfold planAdvance at h
  split_ifs at h <;> cases p <;> simp only at h <;> (repeat' split_ifs at h) <;> simp at h <;>
    obtain ⟨-, rfl⟩ := h <;> simp_all

theorem every_n_weeks_waits_n_weeks {n : ℕ} {s s' : PlanSt} {reps : List (Option ℕ)}
    {sets bottom step : ℕ} {week delta : ℤ} {k : String} (hn : 0 < n)
    (h : planAdvance (.weight n) s reps sets bottom week delta step = some (k, s')) :
    s.week + n ≤ week ∧ s'.week = week := by
  simp only [planAdvance] at h
  split_ifs at h with h1 h2
  all_goals simp only [Option.some.injEq, Prod.mk.injEq, reduceCtorEq] at h
  obtain ⟨-, rfl⟩ := h
  exact ⟨h2.2.resolve_left (by omega), rfl⟩

theorem every_n_weeks_adds_once_its_n_weeks_pass {n : ℕ} (s : PlanSt) (reps : List (Option ℕ))
    (sets bottom step : ℕ) (week delta : ℤ) (hsome : reps.all (·.isNone) = false)
    (he : earned reps (sets, s.reps) = true) (hw : s.week + n ≤ week) :
    planAdvance (.weight n) s reps sets bottom week delta step =
      some ("weight_increase", ⟨max 0 (s.weight + delta), s.reps, week⟩) := by
  simp [planAdvance, hsome, he, hw]

theorem two_increases_are_n_weeks_apart {n : ℕ} {s s₁ s₂ : PlanSt} {r₁ r₂ : List (Option ℕ)}
    {sets bottom step : ℕ} {w₁ w₂ delta : ℤ} {k₁ k₂ : String} (hn : 0 < n)
    (h₁ : planAdvance (.weight n) s r₁ sets bottom w₁ delta step = some (k₁, s₁))
    (h₂ : planAdvance (.weight n) s₁ r₂ sets bottom w₂ delta step = some (k₂, s₂)) : w₁ + n ≤ w₂ := by
  have a := every_n_weeks_waits_n_weeks hn h₁
  have b := every_n_weeks_waits_n_weeks hn h₂
  rw [a.2] at b
  exact b.1

theorem double_adds_weight_only_at_the_top {top : ℕ} {s s' : PlanSt} {reps : List (Option ℕ)}
    {sets bottom step : ℕ} {week delta : ℤ} {k : String}
    (h : planAdvance (.reps top) s reps sets bottom week delta step = some (k, s'))
    (hr : s'.weight ≠ s.weight) : earned reps (sets, top) = true := by
  simp only [planAdvance] at h
  split_ifs at h with h1 h2 h3
  all_goals simp only [Option.some.injEq, Prod.mk.injEq, reduceCtorEq] at h
  · exact h2.1
  · obtain ⟨-, rfl⟩ := h; exact absurd rfl hr

theorem double_with_nothing_to_add_holds_at_the_top {top : ℕ} {s s' : PlanSt}
    {reps : List (Option ℕ)} {sets bottom step : ℕ} {week : ℤ} {k : String}
    (h : planAdvance (.reps top) s reps sets bottom week 0 step = some (k, s')) :
    s'.weight = s.weight ∧ s.reps ≤ s'.reps ∧ s'.reps ≤ top := by
  simp only [planAdvance] at h
  split_ifs at h with h1 h2 h3
  all_goals simp only [Option.some.injEq, Prod.mk.injEq, reduceCtorEq] at h
  · exact absurd rfl h2.2
  · obtain ⟨-, rfl⟩ := h; exact ⟨rfl, le_min h3.1.le (by omega), min_le_left _ _⟩

theorem double_keeps_reps_in_range {top : ℕ} {s s' : PlanSt} {reps : List (Option ℕ)}
    {sets bottom step : ℕ} {week delta : ℤ} {k : String} (hb : bottom ≤ top)
    (hs : bottom ≤ s.reps ∧ s.reps ≤ top)
    (h : planAdvance (.reps top) s reps sets bottom week delta step = some (k, s')) :
    bottom ≤ s'.reps ∧ s'.reps ≤ top := by
  simp only [planAdvance] at h
  split_ifs at h
  all_goals simp only [Option.some.injEq, Prod.mk.injEq, reduceCtorEq] at h
  all_goals obtain ⟨-, rfl⟩ := h
  · exact ⟨le_refl _, hb⟩
  · exact ⟨le_min (by omega) (by omega), min_le_left _ _⟩

theorem week_of_a_monday_starts_its_week (k : ℤ) : weekOf (4 + 7 * k) = k + 1 ∧ weekOf (3 + 7 * k) = k := by
  unfold weekOf; omega

end Repsilon.Program
