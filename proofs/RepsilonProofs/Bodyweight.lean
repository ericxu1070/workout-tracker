import RepsilonProofs.Epley

namespace Repsilon

structure Segments where
  head : ℚ
  trunk : ℚ
  upperArm : ℚ
  forearm : ℚ
  hand : ℚ
  thigh : ℚ
  shank : ℚ
  foot : ℚ

def deLevaFemale : Segments := ⟨6.68 / 100, 42.57 / 100, 2.55 / 100, 1.38 / 100, 0.56 / 100,
  14.78 / 100, 4.81 / 100, 1.29 / 100⟩

def deLevaMale : Segments := ⟨6.94 / 100, 43.46 / 100, 2.71 / 100, 1.62 / 100, 0.61 / 100,
  14.16 / 100, 4.33 / 100, 1.37 / 100⟩

def Segments.total (s : Segments) : ℚ :=
  s.head + s.trunk + 2 * (s.upperArm + s.forearm + s.hand + s.thigh + s.shank + s.foot)

def pistolShare (s : Segments) : ℚ := 1 - (s.shank + s.foot)

def squatShare (s : Segments) : ℚ := 1 - 2 * (s.shank + s.foot)

def dipShare (s : Segments) : ℚ := 1 - 2 * (s.forearm + s.hand)

def roundHundredth (x : ℚ) : ℚ := roundHalfUp (x * 100) / 100

def fromDeLeva (share : Segments → ℚ) : ℚ :=
  roundHundredth ((share deLevaFemale + share deLevaMale) / 2)

theorem deLeva_male_sums_to_body : deLevaMale.total = 1 := by
  norm_num [Segments.total, deLevaMale]

theorem deLeva_female_sums_to_body : deLevaFemale.total = 0.9999 := by
  norm_num [Segments.total, deLevaFemale]

theorem deLeva_shares :
    pistolShare deLevaFemale = 0.939 ∧ pistolShare deLevaMale = 0.943 ∧
      squatShare deLevaFemale = 0.878 ∧ squatShare deLevaMale = 0.886 ∧
      dipShare deLevaFemale = 0.9612 ∧ dipShare deLevaMale = 0.9554 := by
  norm_num [pistolShare, squatShare, dipShare, deLevaFemale, deLevaMale]

theorem pistol_from_deLeva :
    fromDeLeva pistolShare = pistolFactor ∧
      pistolShare deLevaFemale ≤ pistolFactor ∧ pistolFactor ≤ pistolShare deLevaMale := by
  refine ⟨?_, by norm_num [pistolShare, deLevaFemale, pistolFactor],
    by norm_num [pistolShare, deLevaMale, pistolFactor]⟩
  unfold fromDeLeva roundHundredth
  rw [roundHalfUp_eq (m := 94)]
  · norm_num [pistolFactor]
  · norm_num [pistolShare, deLevaFemale, deLevaMale, abs_lt]

theorem squat_from_deLeva :
    fromDeLeva squatShare = squatFactor ∧
      squatShare deLevaFemale ≤ squatFactor ∧ squatFactor ≤ squatShare deLevaMale := by
  refine ⟨?_, by norm_num [squatShare, deLevaFemale, squatFactor],
    by norm_num [squatShare, deLevaMale, squatFactor]⟩
  unfold fromDeLeva roundHundredth
  rw [roundHalfUp_eq (m := 88)]
  · norm_num [squatFactor]
  · norm_num [squatShare, deLevaFemale, deLevaMale, abs_lt]

theorem dip_from_deLeva :
    fromDeLeva dipShare = dipFactor ∧
      dipShare deLevaMale ≤ dipFactor ∧ dipFactor ≤ dipShare deLevaFemale := by
  refine ⟨?_, by norm_num [dipShare, deLevaMale, dipFactor],
    by norm_num [dipShare, deLevaFemale, dipFactor]⟩
  unfold fromDeLeva roundHundredth
  rw [roundHalfUp_eq (m := 96)]
  · norm_num [dipFactor]
  · norm_num [dipShare, deLevaFemale, deLevaMale, abs_lt]

theorem ring_dip_is_dip : ringDipFactor = dipFactor := by norm_num [ringDipFactor, dipFactor]

theorem old_pistol_was_below_both_sexes : (0.8 : ℚ) < pistolShare deLevaFemale := by
  norm_num [pistolShare, deLevaFemale]

theorem old_dip_was_below_both_sexes : (0.95 : ℚ) < dipShare deLevaMale := by
  norm_num [dipShare, deLevaMale]

def wurmRegular : ℚ := 0.64
def wurmBentKnee : ℚ := 0.49
def wurmHands30 : ℚ := 0.55
def wurmHands61 : ℚ := 0.41
def wurmFeet30 : ℚ := 0.70
def wurmFeet61 : ℚ := 0.74

theorem push_up_is_measured : pushUpFactor = wurmRegular := by norm_num [pushUpFactor, wurmRegular]

theorem knee_push_up_is_measured : kneePushUpFactor = wurmBentKnee := by
  norm_num [kneePushUpFactor, wurmBentKnee]

theorem incline_is_midpoint : inclinePushUpFactor = (wurmHands30 + wurmHands61) / 2 := by
  norm_num [inclinePushUpFactor, wurmHands30, wurmHands61]

theorem decline_is_midpoint : declinePushUpFactor = (wurmFeet30 + wurmFeet61) / 2 := by
  norm_num [declinePushUpFactor, wurmFeet30, wurmFeet61]

theorem old_decline_was_above_both_heights : wurmFeet61 < 0.75 := by norm_num [wurmFeet61]

theorem push_up_ladder_rises :
    inclinePushUpFactor ≤ kneePushUpFactor ∧ kneePushUpFactor ≤ pushUpFactor ∧
      pushUpFactor ≤ diamondPushUpFactor ∧ diamondPushUpFactor ≤ archerPushUpFactor ∧
      archerPushUpFactor ≤ oneArmPushUpFactor := by
  norm_num [inclinePushUpFactor, kneePushUpFactor, pushUpFactor, diamondPushUpFactor,
    archerPushUpFactor, oneArmPushUpFactor]

theorem incline_and_knee_depend_on_bench :
    wurmHands61 < wurmBentKnee ∧ wurmBentKnee < wurmHands30 := by
  norm_num [wurmHands61, wurmBentKnee, wurmHands30]

theorem dip_ladder_rises : benchDipFactor ≤ dipFactor ∧ dipFactor ≤ ringDipFactor := by
  norm_num [benchDipFactor, dipFactor, ringDipFactor]

theorem pistol_loads_one_leg_more : squatFactor / 2 < pistolFactor := by
  norm_num [squatFactor, pistolFactor]

theorem hanging_is_whole_body : pullUpFactor = 1 := rfl

def vuralFlatHeld : ℚ := 0.6949
def vuralFlatMoving : ℚ := 0.7338
def vuralAt21Degrees : ℚ := 0.58

def roundTenth (x : ℚ) : ℚ := roundHalfUp (x * 10) / 10

theorem inverted_row_is_measured :
    roundTenth vuralFlatHeld = invertedRowFactor ∧ roundTenth vuralFlatMoving = invertedRowFactor ∧
      vuralFlatHeld ≤ invertedRowFactor ∧ invertedRowFactor ≤ vuralFlatMoving := by
  refine ⟨?_, ?_, by norm_num [vuralFlatHeld, invertedRowFactor],
    by norm_num [vuralFlatMoving, invertedRowFactor]⟩
  · unfold roundTenth
    rw [roundHalfUp_eq (m := 7)]
    · norm_num [invertedRowFactor]
    · norm_num [vuralFlatHeld, abs_lt]
  · unfold roundTenth
    rw [roundHalfUp_eq (m := 7)]
    · norm_num [invertedRowFactor]
    · norm_num [vuralFlatMoving, abs_lt]

theorem old_inverted_row_was_below_every_angle : (0.5 : ℚ) < vuralAt21Degrees := by
  norm_num [vuralAt21Degrees]

theorem inverted_row_under_pull_up : invertedRowFactor < pullUpFactor := by
  norm_num [invertedRowFactor, pullUpFactor]

def arakawaBodyN : ℚ := 666
def arakawaFrontLowN : ℚ := 364
def arakawaFrontHighN : ℚ := 427

theorem split_squat_is_front_foot :
    arakawaFrontLowN / arakawaBodyN ≤ bulgarianSplitSquatFactor ∧
      bulgarianSplitSquatFactor ≤ arakawaFrontHighN / arakawaBodyN := by
  norm_num [arakawaFrontLowN, arakawaFrontHighN, arakawaBodyN, bulgarianSplitSquatFactor]

theorem old_split_squat_was_above_front_foot : arakawaFrontHighN / arakawaBodyN < 0.84 := by
  norm_num [arakawaFrontHighN, arakawaBodyN]

theorem squat_ladder_rises_per_leg :
    squatFactor / 2 < bulgarianSplitSquatFactor ∧ bulgarianSplitSquatFactor < pistolFactor := by
  norm_num [squatFactor, bulgarianSplitSquatFactor, pistolFactor]

def effectiveLoad (factor bodyweight added : ℚ) (assisted : Bool) : ℚ :=
  factor * bodyweight + if assisted then -|added| else added

theorem effective_load_gives_back_added (factor bw : ℚ) (m : ℤ) :
    round5 (effectiveLoad factor bw (5 * m) false - factor * bw) = 5 * m := by
  unfold effectiveLoad round5
  simp only [Bool.false_eq_true, ite_false, add_sub_cancel_left]
  rw [roundHalfUp_eq (m := m)]
  · ring
  · norm_num

theorem old_pistol_e1rm_rise : (0.94 : ℚ) / 0.8 - 1 = 0.175 := by norm_num

end Repsilon
