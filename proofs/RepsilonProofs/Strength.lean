import RepsilonProofs.Epley

namespace Repsilon

def rirOfRpe (rpe : ℚ) : ℚ := max (rpeMax - rpe) 0

def rirForSet (rpe : Option ℚ) (toFailure : Bool) : ℚ :=
  match rpe with
  | some r => rirOfRpe r
  | none => if toFailure then 0 else defaultRir

def e1rmWithRir (load : ℚ) (reps : ℕ) (rir : ℚ) : ℚ :=
  if reps > e1rmMaxReps ∨ reps = 0 ∨ load ≤ 0 then 0
  else if (reps : ℚ) + rir ≤ 1 then load
  else load * (1 + ((reps : ℚ) + rir) / epleyDivisor)

def suggestExact (e1rm : ℚ) (reps : ℕ) (targetRir : ℚ) : ℚ :=
  if (reps : ℚ) + targetRir ≤ 1 then e1rm else e1rm / (1 + ((reps : ℚ) + targetRir) / epleyDivisor)

def updateEma (current observation alpha : ℚ) : ℚ := current + alpha * (observation - current)

def rank (percentile : ℚ) : ℤ := max rankMin (min rankMax ⌊percentile * 100⌋)

theorem rpe_table :
    rirOfRpe 10 = 0 ∧ rirOfRpe 9.5 = 0.5 ∧ rirOfRpe 9 = 1 ∧ rirOfRpe 8.5 = 1.5 ∧
      rirOfRpe 8 = 2 ∧ rirOfRpe 7 = 3 ∧ rirOfRpe 6 = 4 ∧ rirOfRpe 5 = 5 := by
  norm_num [rirOfRpe, rpeMax]

theorem rpe_plus_rir {rpe : ℚ} (h : rpe ≤ 10) : rpe + rirOfRpe rpe = 10 := by
  unfold rirOfRpe rpeMax
  rw [max_eq_left (by linarith)]
  ring

theorem rir_nonneg (rpe : ℚ) : 0 ≤ rirOfRpe rpe := le_max_right _ _

theorem rir_antitone {a b : ℚ} (h : a ≤ b) : rirOfRpe b ≤ rirOfRpe a := by
  unfold rirOfRpe
  exact max_le_max (by linarith) le_rfl

theorem rir_default_fixed_set : rirForSet none false = 2 := rfl

theorem rir_default_failure : rirForSet none true = 0 := rfl

theorem target_rir_inside_acsm :
    2 ≤ targetRirMain ∧ targetRirMain ≤ 3 ∧ 2 ≤ targetRirAccessory ∧ targetRirAccessory ≤ 3 := by
  norm_num [targetRirMain, targetRirAccessory]

theorem e1rmWithRir_zero_rir {load : ℚ} {reps : ℕ} (h1 : 1 ≤ reps) (h12 : reps ≤ e1rmMaxReps)
    (hl : 0 < load) : e1rmWithRir load reps 0 = epleyExact load reps := by
  unfold e1rmWithRir epleyExact cappedReps
  have hn : ¬ (reps > e1rmMaxReps ∨ reps = 0 ∨ load ≤ 0) := by
    push Not
    exact ⟨h12, by omega, hl⟩
  simp only [hn, ite_false, min_eq_left h12]
  by_cases h : reps ≤ 1
  · have : reps = 1 := by omega
    subst this
    norm_num
  · have hq : ¬ ((reps : ℚ) ≤ 1) := by
      push Not
      have : (2 : ℚ) ≤ reps := by exact_mod_cast (by omega : 2 ≤ reps)
      linarith
    simp only [hq, h, ite_false, add_zero]

theorem e1rmWithRir_mono_reps {load rir : ℚ} (hl : 0 < load) (hr : 0 ≤ rir) {a b : ℕ}
    (ha : 1 ≤ a) (hab : a ≤ b) (hb : b ≤ e1rmMaxReps) :
    e1rmWithRir load a rir ≤ e1rmWithRir load b rir := by
  unfold e1rmWithRir
  have hna : ¬ (a > e1rmMaxReps ∨ a = 0 ∨ load ≤ 0) := by
    push Not
    exact ⟨by omega, by omega, hl⟩
  have hnb : ¬ (b > e1rmMaxReps ∨ b = 0 ∨ load ≤ 0) := by
    push Not
    exact ⟨hb, by omega, hl⟩
  simp only [hna, hnb, ite_false]
  have hab' : (a : ℚ) ≤ b := by exact_mod_cast hab
  unfold epleyDivisor
  split_ifs with h1 h2 h2
  · exact le_refl _
  · nlinarith
  · linarith
  · apply mul_le_mul_of_nonneg_left _ hl.le
    linarith [div_le_div_of_nonneg_right (by linarith : (a : ℚ) + rir ≤ b + rir)
      (by norm_num : (0 : ℚ) ≤ 30)]

theorem e1rm_more_reps_than_cap_ignored (load rir : ℚ) {reps : ℕ} (h : e1rmMaxReps < reps) :
    e1rmWithRir load reps rir = 0 := by
  unfold e1rmWithRir
  simp [h]

theorem suggest_inverts_e1rm {load rir : ℚ} {reps : ℕ} (hl : 0 < load) (hr : 0 ≤ rir)
    (h1 : 1 ≤ reps) (h12 : reps ≤ e1rmMaxReps) :
    suggestExact (e1rmWithRir load reps rir) reps rir = load := by
  unfold suggestExact e1rmWithRir
  have hn : ¬ (reps > e1rmMaxReps ∨ reps = 0 ∨ load ≤ 0) := by
    push Not
    exact ⟨h12, by omega, hl⟩
  simp only [hn, ite_false]
  split_ifs with h
  · rfl
  · have : 0 < 1 + ((reps : ℚ) + rir) / epleyDivisor := by
      unfold epleyDivisor
      have : (0 : ℚ) ≤ reps := by positivity
      positivity
    exact mul_div_cancel_right₀ load this.ne'

theorem ema_between {c o a : ℚ} (h0 : 0 ≤ a) (h1 : a ≤ 1) :
    min c o ≤ updateEma c o a ∧ updateEma c o a ≤ max c o := by
  unfold updateEma
  rcases le_total c o with h | h
  · rw [min_eq_left h, max_eq_right h]
    constructor <;> nlinarith
  · rw [min_eq_right h, max_eq_left h]
    constructor <;> nlinarith

theorem ema_rates_are_weights :
    0 ≤ emaUp ∧ emaUp ≤ 1 ∧ 0 ≤ emaDown ∧ emaDown ≤ 1 ∧ 0 ≤ emaManual ∧ emaManual ≤ 1 := by
  norm_num [emaUp, emaDown, emaManual]

theorem ema_moves_toward {c o a : ℚ} (h0 : 0 < a) (h1 : a ≤ 1) (h : c ≠ o) :
    |updateEma c o a - o| < |c - o| := by
  unfold updateEma
  have : c + a * (o - c) - o = (1 - a) * (c - o) := by ring
  rw [this, abs_mul, abs_of_nonneg (by linarith)]
  have : 0 < |c - o| := abs_pos.mpr (sub_ne_zero.mpr h)
  nlinarith

theorem ema_up_faster_than_down : emaDown < emaUp := by norm_num [emaUp, emaDown]

theorem rank_bounds (p : ℚ) : rankMin ≤ rank p ∧ rank p ≤ rankMax := by
  unfold rank
  refine ⟨le_max_left _ _, max_le (by norm_num [rankMin, rankMax]) (min_le_left _ _)⟩

theorem suggestion_capped (suggested capped plan step : ℤ) (shown : plan + step ≤ min suggested capped) :
    min suggested capped ≤ suggested ∧ plan + step ≤ min suggested capped :=
  ⟨min_le_left _ _, shown⟩

end Repsilon
