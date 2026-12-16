import RepsilonProofs.Motion.Curves
import RepsilonProofs.Daily.Cup

namespace Repsilon.Motion

structure Span where
  start : ℕ
  ms : ℕ

def Span.stop (s : Span) : ℕ := s.start + s.ms

def scrimSpan : Span := ⟨0, 220⟩
def tapRings : List Span := [⟨50, 340⟩, ⟨110, 340⟩, ⟨170, 340⟩]
def bloomRings : List Span := [⟨0, 220⟩, ⟨0, 220⟩, ⟨0, 220⟩]
def fallSpans : List Span := [⟨50, 150⟩, ⟨25, 150⟩, ⟨0, 150⟩]
def trackCloseMs : ℕ := 200

def lastStop (spans : List Span) : ℕ := (spans.map Span.stop).foldl max 0

/-- `_Plan.ms`: the latest end of the scrim and the rings. -/
def planMs (rings : List Span) : ℕ := lastStop (scrimSpan :: rings)

/-- `TrackMotion._at`: a span's share of its run at `now` ms, clamped to [0, 1]. -/
def share (s : Span) (now : ℚ) : ℚ := max 0 (min 1 ((now - s.start) / s.ms))

theorem the_tap_plan_lasts_510_ms : planMs tapRings = 510 := by decide

theorem the_bloom_plan_lasts_220_ms : planMs bloomRings = 220 := by decide

theorem the_falls_end_with_the_close : lastStop fallSpans = trackCloseMs := by decide

theorem a_stop_is_at_most_the_last (spans : List Span) (s : Span) (h : s ∈ spans) :
    s.stop ≤ lastStop spans := by
  unfold lastStop
  suffices ∀ a, s.stop ≤ (spans.map Span.stop).foldl max a by exact this 0
  induction spans with
  | nil => simp at h
  | cons x xs ih =>
    intro a
    simp only [List.map_cons, List.foldl_cons]
    rcases List.mem_cons.1 h with rfl | h
    · have : ∀ b, s.stop ≤ b → ∀ l : List ℕ, s.stop ≤ l.foldl max b := fun b hb l => by
        induction l generalizing b with
        | nil => exact hb
        | cons y ys ihy => exact ihy _ (le_max_of_le_left hb)
      exact this _ (le_max_right _ _) _
    · exact ih h _

theorem a_share_stays_in_the_unit_interval (s : Span) (now : ℚ) : 0 ≤ share s now ∧ share s now ≤ 1 :=
  ⟨le_max_left _ _, max_le zero_le_one (min_le_left _ _)⟩

theorem a_share_never_falls (s : Span) : Monotone (share s) := fun a b hab => by
  unfold share
  have : (a - s.start) / (s.ms : ℚ) ≤ (b - s.start) / s.ms :=
    div_le_div_of_nonneg_right (by linarith) (Nat.cast_nonneg _)
  exact max_le_max le_rfl (min_le_min le_rfl this)

theorem a_share_is_whole_from_its_stop (s : Span) (hs : 0 < s.ms) (now : ℚ) (h : (s.stop : ℚ) ≤ now) :
    share s now = 1 := by
  unfold share Span.stop at *
  push_cast at h
  have hm : (0 : ℚ) < s.ms := by exact_mod_cast hs
  rw [min_eq_left ((one_le_div hm).2 (by linarith)), max_eq_right zero_le_one]

theorem every_ring_is_out_when_its_plan_ends (rings : List Span) (hr : ∀ s ∈ rings, 0 < s.ms)
    (s : Span) (h : s ∈ rings) : share s (planMs rings) = 1 :=
  a_share_is_whole_from_its_stop s (hr s h) _
    (by exact_mod_cast a_stop_is_at_most_the_last _ s (List.mem_cons_of_mem _ h))

theorem every_tap_ring_is_out_at_510_ms (s : Span) (h : s ∈ tapRings) : share s 510 = 1 := by
  have := every_ring_is_out_when_its_plan_ends tapRings (by decide) s h
  rwa [the_tap_plan_lasts_510_ms] at this

theorem every_bloom_ring_is_out_at_220_ms (s : Span) (h : s ∈ bloomRings) : share s 220 = 1 := by
  have := every_ring_is_out_when_its_plan_ends bloomRings (by decide) s h
  rwa [the_bloom_plan_lasts_220_ms] at this

theorem the_scrim_is_up_when_either_plan_ends :
    share scrimSpan (planMs tapRings) = 1 ∧ share scrimSpan (planMs bloomRings) = 1 :=
  ⟨a_share_is_whole_from_its_stop _ (by decide) _ (by norm_num [planMs, lastStop, scrimSpan,
      tapRings, Span.stop]),
    a_share_is_whole_from_its_stop _ (by decide) _ (by norm_num [planMs, lastStop, scrimSpan,
      bloomRings, Span.stop])⟩

theorem every_ring_has_fallen_when_the_close_ends (s : Span) (h : s ∈ fallSpans) :
    share s trackCloseMs = 1 := by
  have hs : 0 < s.ms := by revert s; decide
  exact a_share_is_whole_from_its_stop s hs _
    (by rw [← the_falls_end_with_the_close]; exact_mod_cast a_stop_is_at_most_the_last _ s h)

def pourMs : ℕ := 620
def pourLandMs : ℕ := 330
def pourGoalMs : ℕ := 700
def landSettleMs : ℕ := 500
def cupFillMs : ℕ := 200
def drainMs : ℕ := 420

/-- `Pour.burst(lead)`: the drops, the ring and the goal's ring, on a controller of
`lead + pourLand + pourGoal`. -/
def pourRun (lead : ℕ) : ℕ := lead + (pourLandMs + pourGoalMs)
def drops (lead : ℕ) : Span := ⟨lead, pourMs⟩
def ringMove (lead : ℕ) : Span := ⟨lead + pourLandMs, landSettleMs⟩
def goalRing (lead : ℕ) : Span := ⟨lead + pourLandMs, pourGoalMs⟩

theorem a_pour_ends_within_its_run (lead : ℕ) :
    (drops lead).stop ≤ pourRun lead ∧ (ringMove lead).stop ≤ pourRun lead ∧
      (goalRing lead).stop = pourRun lead := by
  refine ⟨?_, ?_, ?_⟩ <;>
    simp only [Span.stop, drops, ringMove, goalRing, pourRun, pourMs, pourLandMs, pourGoalMs, landSettleMs] <;>
    omega

theorem the_drops_land_before_the_ring_moves (lead : ℕ) : (drops lead).start + pourLandMs ≤ (ringMove lead).start ∧
    pourLandMs < pourMs := by
  simp only [drops, ringMove, pourLandMs, pourMs]; omega

theorem the_cup_on_ease_out_quart_stays_between_empty_and_full (start fillT drainT t : ℚ) (hs : 0 ≤ start)
    (hs1 : start ≤ 1) :
    0 ≤ Repsilon.Daily.fillDrain easeOutQuart.transform start fillT drainT t ∧
      Repsilon.Daily.fillDrain easeOutQuart.transform start fillT drainT t ≤ 1 :=
  Repsilon.Daily.the_cup_stays_between_empty_and_full _
    (a_rising_curve_stays_in_the_unit_interval _ (by norm_num [Cubic.rises, easeOutQuart])) _ _ _ _ hs hs1

theorem the_cup_on_ease_out_quart_ends_empty (start t : ℚ) (ht : (cupFillMs + drainMs : ℚ) ≤ t) :
    Repsilon.Daily.fillDrain easeOutQuart.transform start cupFillMs drainMs t = 0 :=
  Repsilon.Daily.the_cup_ends_empty _ (a_curve_is_one_at_one _) _ _ _ _ (by norm_num [drainMs]) ht

def sheetInMs : ℕ := 300
def sheetOutMs : ℕ := 200
def undoFadeInMs : ℕ := 200
def undoFadeOutMs : ℕ := 160
def discloseOutMs : ℕ := 180
def discloseFadeOutMs : ℕ := 120
def digitSlideMs : ℕ := 260
def digitInMs : ℕ := 180
def digitOutMs : ℕ := 120
def routeFadeEnd : ℚ := 2 / 3

/-- Every `Interval` the app builds, by where it sits: begin and end as shares of its controller. -/
def intervals : List (String × ℚ × ℚ) :=
  [("undoIn", 0, (undoFadeInMs : ℚ) / sheetInMs),
    ("undoOut", 1 - (undoFadeOutMs : ℚ) / sheetOutMs, 1),
    ("discloseOut", 1 - (discloseFadeOutMs : ℚ) / discloseOutMs, 1),
    ("routeUnder", 0, routeFadeEnd),
    ("digitIn", 0, (digitInMs : ℚ) / digitSlideMs),
    ("digitOut", 1 - (digitOutMs : ℚ) / digitSlideMs, 1)]

theorem every_interval_sits_inside_its_controller :
    ∀ p ∈ intervals, 0 ≤ p.2.1 ∧ p.2.1 < p.2.2 ∧ p.2.2 ≤ 1 := by
  simp only [intervals, List.mem_cons, List.not_mem_nil, or_false]
  rintro p (rfl | rfl | rfl | rfl | rfl | rfl) <;>
    norm_num [undoFadeInMs, sheetInMs, undoFadeOutMs, sheetOutMs, discloseFadeOutMs, discloseOutMs,
      routeFadeEnd, digitInMs, digitSlideMs, digitOutMs]

theorem the_undo_fade_ends_with_its_slide :
    ((undoFadeInMs : ℚ) / sheetInMs) * sheetInMs = undoFadeInMs ∧
      (1 - (1 - (undoFadeOutMs : ℚ) / sheetOutMs)) * sheetOutMs = undoFadeOutMs := by
  norm_num [undoFadeInMs, sheetInMs, undoFadeOutMs, sheetOutMs]

/-- `Motion.of`: with animations off a duration is zero; `_Aimed.aim` with `on` false rests at once. -/
def motionOf (on : Bool) (ms : ℕ) : ℕ := if on then ms else 0

theorem with_animations_off_every_duration_is_zero (ms : ℕ) : motionOf false ms = 0 := rfl

theorem with_animations_on_every_duration_is_kept (ms : ℕ) : motionOf true ms = ms := rfl

end Repsilon.Motion
