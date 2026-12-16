import RepsilonProofs.Constants

namespace Repsilon

variable {M : Type} [DecidableEq M]

def credit (primary secondary : Finset M) (m : M) : ℚ :=
  if m ∈ primary then primaryCredit else if m ∈ secondary then secondaryCredit else 0

theorem credit_values (P S : Finset M) (m : M) :
    credit P S m = 1 ∨ credit P S m = 1 / 2 ∨ credit P S m = 0 := by
  unfold credit primaryCredit secondaryCredit
  split_ifs <;> norm_num

theorem credit_le_one (P S : Finset M) (m : M) : credit P S m ≤ 1 := by
  rcases credit_values P S m with h | h | h <;> rw [h] <;> norm_num

theorem credit_nonneg (P S : Finset M) (m : M) : 0 ≤ credit P S m := by
  rcases credit_values P S m with h | h | h <;> rw [h] <;> norm_num

theorem credit_primary_and_secondary {P S : Finset M} {m : M} (hp : m ∈ P) :
    credit P S m = 1 := by
  simp [credit, hp, primaryCredit]

theorem credit_total (P S : Finset M) :
    ∑ m ∈ P ∪ S, credit P S m = P.card + (S \ P).card / 2 := by
  rw [← Finset.union_sdiff_self_eq_union, Finset.sum_union Finset.disjoint_sdiff]
  have h1 : ∑ m ∈ P, credit P S m = ∑ m ∈ P, (1 : ℚ) :=
    Finset.sum_congr rfl fun m hm => by simp [credit, hm, primaryCredit]
  have h2 : ∑ m ∈ S \ P, credit P S m = ∑ m ∈ S \ P, (1 / 2 : ℚ) :=
    Finset.sum_congr rfl fun m hm => by
      rw [Finset.mem_sdiff] at hm
      simp [credit, hm.1, hm.2, secondaryCredit]
      norm_num
  rw [h1, h2]
  simp
  ring

theorem sets_count_scales (P S : Finset M) (m : M) (n : ℚ) :
    n * credit P S m = if m ∈ P then n else if m ∈ S then n / 2 else 0 := by
  unfold credit primaryCredit secondaryCredit
  split_ifs <;> ring

def groupCredit (P S : Finset M) (group : Finset M) : ℚ :=
  if ∃ m ∈ group, m ∈ P then 1 else if ∃ m ∈ group, m ∈ S then 1 / 2 else 0

theorem groupCredit_is_max (P S group : Finset M) :
    (∀ m ∈ group, credit P S m ≤ groupCredit P S group) ∧
      (groupCredit P S group = 0 ∨ ∃ m ∈ group, credit P S m = groupCredit P S group) := by
  constructor
  · intro m hm
    unfold credit groupCredit primaryCredit secondaryCredit
    by_cases hp : m ∈ P
    · simp [hp, show ∃ m ∈ group, m ∈ P from ⟨m, hm, hp⟩]
    · by_cases hs : m ∈ S
      · simp only [hp, hs, ite_false, ite_true]
        split_ifs with a b
        · norm_num
        · norm_num
        · exact absurd ⟨m, hm, hs⟩ b
      · simp only [hp, hs, ite_false]
        split_ifs <;> norm_num
  · unfold groupCredit
    split_ifs with h1 h2
    · obtain ⟨m, hm, hp⟩ := h1
      exact Or.inr ⟨m, hm, by simp [credit, hp, primaryCredit]⟩
    · obtain ⟨m, hm, hs⟩ := h2
      have hp : m ∉ P := fun hp => h1 ⟨m, hm, hp⟩
      exact Or.inr ⟨m, hm, by simp [credit, hp, hs, secondaryCredit]; norm_num⟩
    · exact Or.inl rfl

theorem groupCredit_le_one (P S group : Finset M) : groupCredit P S group ≤ 1 := by
  unfold groupCredit
  split_ifs <;> norm_num

def stageTotal (reps : List (Option ℕ)) (sets : ℕ) : ℕ :=
  ((reps.take sets).map fun r => r.getD 0).sum

def stagePasses (reps : List (Option ℕ)) (sets target : ℕ) : Prop :=
  sets * target ≤ stageTotal reps sets

theorem stageTotal_logged (reps : List ℕ) (sets : ℕ) :
    stageTotal (reps.map some) sets = (reps.take sets).sum := by
  simp [stageTotal, List.map_take, List.map_map, Function.comp_def]

theorem every_set_at_target_passes (reps : List ℕ) (target : ℕ)
    (h : ∀ r ∈ reps, target ≤ r) :
    stagePasses (reps.map some) reps.length target := by
  unfold stagePasses
  rw [stageTotal_logged, List.take_of_length_le (le_refl _)]
  induction reps with
  | nil => simp
  | cons x xs ih =>
    simp only [List.length_cons, List.sum_cons]
    have hx := h x (by simp)
    have := ih (fun r hr => h r (by simp [hr]))
    nlinarith

theorem stage_passes_iff_surplus (reps : List ℕ) (target : ℕ) :
    reps.length * target ≤ reps.sum ↔
      0 ≤ ((reps.map fun (r : ℕ) => (r : ℤ) - (target : ℤ)).sum) := by
  have key : ((reps.map fun (r : ℕ) => (r : ℤ) - (target : ℤ)).sum) =
      (reps.sum : ℤ) - reps.length * target := by
    induction reps with
    | nil => simp
    | cons y ys ihy =>
      simp only [List.map_cons, List.sum_cons, List.length_cons, ihy]
      push_cast
      ring
  rw [key, sub_nonneg]
  exact_mod_cast Iff.rfl

theorem base_volume_counterexample :
    stagePasses [some 3, some 3, some 3, some 2, some 4] 5 3 ∧ ¬ (∀ r ∈ [3, 3, 3, 2, 4], 3 ≤ r) := by
  refine ⟨?_, by decide⟩
  unfold stagePasses stageTotal
  decide

theorem missing_set_counts_zero :
    stageTotal [some 3, none, some 3] 3 = 6 := by decide

theorem stage_pass_mono_reps {a b : List ℕ} (sets target : ℕ) (h : List.Forall₂ (· ≤ ·) a b)
    (pass : stagePasses (a.map some) sets target) : stagePasses (b.map some) sets target := by
  unfold stagePasses at *
  rw [stageTotal_logged] at *
  exact pass.trans (List.Forall₂.sum_le_sum (List.forall₂_take sets h))

def restSec (reps : ℕ) : ℕ :=
  if reps ≤ waveHeavyUpTo then waveRestHeavy else if reps ≤ waveMidUpTo then waveRestMid else waveRestLight

theorem rest_buckets_cover_once (reps : ℕ) :
    (reps ≤ 5 ∧ restSec reps = 180 ∧ ¬ (5 < reps ∧ reps ≤ 10) ∧ ¬ 10 < reps) ∨
      (¬ reps ≤ 5 ∧ (5 < reps ∧ reps ≤ 10) ∧ restSec reps = 120 ∧ ¬ 10 < reps) ∨
      (¬ reps ≤ 5 ∧ ¬ (5 < reps ∧ reps ≤ 10) ∧ 10 < reps ∧ restSec reps = 90) := by
  unfold restSec waveHeavyUpTo waveMidUpTo waveRestHeavy waveRestMid waveRestLight
  split_ifs <;> omega

theorem rest_antitone {a b : ℕ} (h : a ≤ b) : restSec b ≤ restSec a := by
  unfold restSec waveHeavyUpTo waveMidUpTo waveRestHeavy waveRestMid waveRestLight
  split_ifs <;> omega

theorem tier_rest_matches_acsm :
    3 * 60 ≤ restT1 ∧ restT1 ≤ 5 * 60 ∧ 60 ≤ restT2 ∧ restT2 ≤ 2 * 60 ∧ restT3 < 90 ∧
      restCycle ≤ 90 ∧ restCustom = restT2 := by
  norm_num [restT1, restT2, restT3, restCycle, restCustom]

def sessionsPerWeek (workouts days daysWithMuscle : ℚ) : ℚ := workouts / days * daysWithMuscle

theorem full_body_twice_at_three : 2 ≤ sessionsPerWeek 3 fullBodyDays 3 := by
  norm_num [sessionsPerWeek, fullBodyDays]

theorem upper_lower_twice_at_four : sessionsPerWeek 4 upperLowerDays 2 = 2 := by
  norm_num [sessionsPerWeek, upperLowerDays]

theorem upper_lower_short_at_three : sessionsPerWeek 3 upperLowerDays 2 = 3 / 2 := by
  norm_num [sessionsPerWeek, upperLowerDays]

theorem gzclp_twice_at_four : sessionsPerWeek 4 gzclpDays 2 = 2 := by
  norm_num [sessionsPerWeek, gzclpDays]

theorem ppl_twice_at_six : sessionsPerWeek 6 pplDays 2 = 2 := by
  norm_num [sessionsPerWeek, pplDays]

theorem bro_twice_at_ten : sessionsPerWeek 10 broDays 1 = 2 := by
  norm_num [sessionsPerWeek, broDays]

theorem bro_at_three : sessionsPerWeek 3 broDays 1 = 3 / 5 := by
  norm_num [sessionsPerWeek, broDays]

theorem ten_sets_is_acsm_floor : fullSetsPerWeek = 10 ∧ groupTargetSets = 10 := by
  norm_num [fullSetsPerWeek, groupTargetSets]

end Repsilon
