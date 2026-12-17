import Mathlib.Tactic

namespace Repsilon.Menu

def middle : ℕ := 2
def arcCount : ℕ := 5
def count : ℕ := 8

inductive Target where
  | plus | off | on (i : ℕ) | near (i : ℕ) | nudged (i : ℕ)
deriving DecidableEq, Repr

def Target.bubble : Target → Option ℕ
  | .on i | .nudged i => some i
  | _ => none

def Target.keeps (p t : Target) : Bool := t == p || (p.bubble.isSome && t.bubble == p.bubble)

inductive Haptic where
  | tap | tick | release
deriving DecidableEq, Repr

inductive Finger where
  | none | held | press (t : Target) | nudge (t : Target) | drag
deriving DecidableEq, Repr

inductive Event where
  | plus | hold | down (t : Target) | move (t : Target) | up | liftAt (t : Target) | wait
deriving DecidableEq, Repr

structure Track where
  isOpen : Bool := false
  finger : Finger := .none
  pos : Target := .plus
  bloomed : Bool := false
  sub : Bool := false
  captured : Option ℕ := none
  timer : Bool := false
  restAt : Option Target := none
  still : Bool := false
deriving DecidableEq, Repr

def Track.visible (m : Track) (i : ℕ) : Bool := i < arcCount || (m.bloomed && i < count)

def corridor : Target → Bool
  | .on i | .near i | .nudged i => i == middle || (arcCount ≤ i && i < count)
  | _ => false

def Track.caught (m : Track) : Target → Option ℕ
  | .on i | .nudged i => if m.visible i then some i else none
  | .near i => if m.captured == some i && m.visible i then some i else none
  | _ => none

def Track.bloomSubs (tick : Bool) (m : Track) : Track × List Haptic :=
  if m.bloomed || !m.isOpen then (m, [])
  else ({ m with bloomed := true, sub := true }, if tick then [.tick] else [])

def Track.collapse (m : Track) : Track := { m with bloomed := false, sub := m.sub && !m.still }

def Track.rest (t : Target) (m : Track) : Track := { m with restAt := some t, timer := true }

def Track.follow (lift : Bool) (t : Target) (m₀ : Track) : Track × List Haptic :=
  let m₁ := if m₀.bloomed && !corridor t then m₀.collapse else m₀
  let c := m₁.caught t
  let m := { m₁ with pos := t }
  if c == m.captured then
    (if c == some middle && m.restAt != some t then m.rest t else m, [])
  else
    let m := { m with captured := c, timer := false }
    let h : List Haptic := if c.isSome && !lift then [.tick] else []
    if c != some middle then (m, h)
    else if m.sub then ((m.bloomSubs false).1, h)
    else (m.rest t, h)

def Track.close (m : Track) : Track :=
  { m with isOpen := false, finger := .none, timer := false, captured := none, bloomed := false,
           sub := m.sub && !m.still }

def Track.openOn (held : Bool) (m : Track) : Track :=
  { m with isOpen := true, bloomed := false, sub := false, pos := .plus,
           finger := if held then .held else .none }

def Track.pick (i : ℕ) (m : Track) : Track × List ℕ :=
  if m.isOpen then (m.close, [i]) else (m, [])

def Track.tapAt (t : Target) (m : Track) : Track × List Haptic × List ℕ :=
  if !m.isOpen then (m, [], []) else
  match t.bubble with
  | some i =>
    if m.visible i then
      if i == middle && !m.bloomed then ((m.bloomSubs false).1, [.tap], [])
      else ((m.pick i).1, [.tap], (m.pick i).2)
    else (m.close, [], [])
  | none => (m.close, [], [])

def Track.liftAt (t : Target) (m : Track) : Track × List Haptic × List ℕ :=
  match (m.follow true t).1.captured with
  | some i => (((m.follow true t).1.pick i).1, (m.follow true t).2 ++ [.release],
      ((m.follow true t).1.pick i).2)
  | none => ((m.follow true t).1.close, (m.follow true t).2, [])

def Track.liftTapping (p t : Target) (m : Track) : Track × List Haptic × List ℕ :=
  (((m.liftAt t).1.tapAt p).1, (m.liftAt t).2.1 ++ ((m.liftAt t).1.tapAt p).2.1,
    (m.liftAt t).2.2 ++ ((m.liftAt t).1.tapAt p).2.2)

def Track.onPlus (m : Track) : Track × List Haptic × List ℕ :=
  match m.finger with
  | .none => if m.isOpen then (m.close, [], []) else (m.openOn false, [.tap], [])
  | _ => (m, [], [])

def Track.onHold (m : Track) : Track × List Haptic × List ℕ :=
  match m.finger, m.isOpen with
  | .none, false => (m.openOn true, [.tap], [])
  | _, _ => (m, [], [])

def Track.onDown (t : Target) (m : Track) : Track × List Haptic × List ℕ :=
  match m.finger, m.isOpen with
  | .none, true => ({ m with finger := .press t, pos := t }, [], [])
  | _, _ => (m, [], [])

def Track.onMove (t : Target) (m : Track) : Track × List Haptic × List ℕ :=
  match m.finger with
  | .none => (m, [], [])
  | .press p =>
    if t = p then (m, [], [])
    else
      let f := if p.keeps t then Finger.nudge p else .drag
      (({ m with finger := f }.follow false t).1, ({ m with finger := f }.follow false t).2, [])
  | .nudge p =>
    let f := if p.keeps t then Finger.nudge p else .drag
    (({ m with finger := f }.follow false t).1, ({ m with finger := f }.follow false t).2, [])
  | _ => ((m.follow false t).1, (m.follow false t).2, [])

def Track.onUp (m : Track) : Track × List Haptic × List ℕ :=
  match m.finger with
  | .none => (m, [], [])
  | .press t => { m with finger := .none }.tapAt t
  | .nudge p => m.liftTapping p m.pos
  | _ => m.liftAt m.pos

def Track.onLiftAt (t : Target) (m : Track) : Track × List Haptic × List ℕ :=
  match m.finger with
  | .held | .drag => m.liftAt t
  | .nudge p => m.liftTapping p t
  | _ => (m, [], [])

def Track.onWait (m : Track) : Track × List Haptic × List ℕ :=
  let r := if m.timer && m.isOpen then m.bloomSubs true else (m, [])
  ({ r.1 with timer := false, sub := r.1.bloomed }, r.2, [])

def Track.step (m : Track) : Event → Track × List Haptic × List ℕ
  | .plus => m.onPlus
  | .hold => m.onHold
  | .down t => m.onDown t
  | .move t => m.onMove t
  | .up => m.onUp
  | .liftAt t => m.onLiftAt t
  | .wait => m.onWait

structure Run where
  menu : Track
  haptics : List Haptic
  picks : List ℕ
deriving DecidableEq, Repr

def Run.step (r : Run) (e : Event) : Run :=
  let (m, h, p) := r.menu.step e
  ⟨m, r.haptics ++ h, r.picks ++ p⟩

def run (still : Bool) (es : List Event) : Run := es.foldl Run.step ⟨{ still }, [], []⟩

theorem a_tap_opens_with_one_tap_haptic_and_closes_with_none :
    (run false [.plus, .wait, .plus]).haptics = [.tap] := by decide +kernel

theorem a_tap_on_each_bubble_and_on_workout_is_one_tap_haptic :
    let r := run false [.plus, .wait, .plus, .wait, .plus, .wait,
      .down (.on 2), .up, .down (.on 5), .up]
    r.haptics = [.tap, .tap, .tap, .tap] ∧ r.picks = [5] := by decide +kernel

theorem a_rest_on_workout_ticks_once_as_it_catches_and_once_as_it_blooms :
    let r := run false [.hold, .move (.on 2), .wait, .move (.on 5), .move .off, .up]
    r.haptics = [.tap, .tick, .tick, .tick] ∧ r.picks = [] ∧ r.menu.isOpen = false := by decide +kernel

theorem still_a_lift_on_a_caught_bubble_opens_it :
    let r := run true [.hold, .move .off, .move (.on 3), .up]
    r.haptics = [.tap, .tick, .release] ∧ r.picks = [3] := by decide +kernel

theorem workout_s_three_bloom_again_at_once_while_they_still_fall :
    let r := run false [.hold, .move (.on 2), .wait, .move .off, .move (.on 2), .wait, .up]
    r.haptics = [.tap, .tick, .tick, .tick, .release] ∧ r.picks = [2] := by decide +kernel

theorem still_they_wait_for_a_rest_again :
    let r := run true [.hold, .move (.on 2), .wait, .move .off, .move (.on 2), .wait, .up]
    r.haptics = [.tap, .tick, .tick, .tick, .tick, .release] ∧ r.picks = [2] := by decide +kernel

theorem a_catch_holds_past_its_edge_until_it_lets_go :
    (run false [.hold, .move (.on 3), .move (.near 3), .up]).picks = [3] ∧
      (run false [.hold, .move (.near 3), .up]).picks = [] := by decide +kernel

theorem visible_sub (m : Track) (i : ℕ) (h : m.visible i = true) (hs : arcCount ≤ i) :
    m.bloomed = true := by
  simp only [Track.visible, Bool.or_eq_true, decide_eq_true_eq, Bool.and_eq_true] at h
  rcases h with h | h
  · omega
  · exact h.1

theorem caught_visible (m : Track) (t : Target) (i : ℕ) (h : m.caught t = some i) :
    m.visible i = true := by
  cases t with
  | plus => simp [Track.caught] at h
  | off => simp [Track.caught] at h
  | on j =>
    simp only [Track.caught] at h
    split_ifs at h with hv
    · cases h; exact hv
  | nudged j =>
    simp only [Track.caught] at h
    split_ifs at h with hv
    · cases h; exact hv
  | near j =>
    simp only [Track.caught] at h
    split_ifs at h with hv
    · cases h; simp only [Bool.and_eq_true] at hv; exact hv.2

theorem follow_haptics (lift : Bool) (t : Target) (m : Track) :
    (m.follow lift t).2 = if (m.follow lift t).1.captured ≠ m.captured ∧
      (m.follow lift t).1.captured.isSome ∧ lift = false then [.tick] else [] := by
  unfold Track.follow
  simp only [Track.collapse, Track.rest, Track.bloomSubs]
  split_ifs <;> simp_all

theorem bloomSubs_haptics (tick : Bool) (m : Track) : ((m.bloomSubs tick).2).length ≤ 1 := by
  unfold Track.bloomSubs; split_ifs <;> simp

theorem follow_at_most_one (lift : Bool) (t : Target) (m : Track) :
    (m.follow lift t).2.length ≤ 1 := by
  rw [follow_haptics]; split_ifs <;> simp

theorem lift_follow_quiet (t : Target) (m : Track) : (m.follow true t).2 = [] := by
  rw [follow_haptics]; simp

theorem tapAt_at_most_one (t : Target) (m : Track) : (m.tapAt t).2.1.length ≤ 1 := by
  unfold Track.tapAt
  split_ifs
  · simp
  · split
    · split_ifs <;> simp
    · simp

theorem tapAt_picks_visible (t : Target) (m : Track) (i : ℕ) (h : i ∈ (m.tapAt t).2.2) :
    m.visible i = true := by
  unfold Track.tapAt at h
  split_ifs at h
  · simp at h
  · split at h
    · split_ifs at h with hv
      · simp at h
      · simp only [Track.pick] at h
        split_ifs at h
        · simp at h; subst h; exact hv
        · simp at h
      · simp at h
    · simp at h

theorem tapAt_pick_closes (t : Target) (m : Track) (h : (m.tapAt t).2.2 ≠ []) :
    (m.tapAt t).1.isOpen = false := by
  unfold Track.tapAt at h ⊢
  cases ho : m.isOpen
  · simp [ho] at h
  · cases hb : t.bubble
    · simp [Track.close]
    · simp only [ho, hb] at h ⊢
      split_ifs at h ⊢ <;> simp_all [Track.pick, Track.close]

theorem lift_at_most_one (t : Target) (m : Track) : (m.liftAt t).2.1.length ≤ 1 := by
  unfold Track.liftAt
  split <;> simp [lift_follow_quiet]

theorem liftAt_closes (t : Target) (m : Track) : (m.liftAt t).1.isOpen = false := by
  unfold Track.liftAt
  split
  · simp only [Track.pick]; split_ifs <;> simp_all [Track.close]
  · simp [Track.close]

theorem tapAt_closed (t : Target) (m : Track) (h : m.isOpen = false) :
    m.tapAt t = (m, [], []) := by
  simp [Track.tapAt, h]

theorem a_moved_press_lifts_as_a_drag (p t : Target) (m : Track) :
    m.liftTapping p t = m.liftAt t := by
  simp [Track.liftTapping, tapAt_closed _ _ (liftAt_closes t m)]

theorem a_press_moved_within_the_tap_slop_opens_once_with_one_release :
    let r := run false [.plus, .wait, .down (.on 1), .move (.nudged 1), .up]
    let w := run false [.plus, .wait, .down (.on 2), .move (.nudged 2), .move (.on 2), .up]
    r.haptics = [.tap, .tick, .release] ∧ r.picks = [1] ∧
      w.haptics = [.tap, .tick, .release] ∧ w.picks = [2] := by decide +kernel

theorem one_haptic_per_action (m : Track) (e : Event) : (m.step e).2.1.length ≤ 1 := by
  cases e with
  | plus => simp only [Track.step, Track.onPlus]; split <;> (try split_ifs) <;> simp
  | hold => simp only [Track.step, Track.onHold]; split <;> simp
  | down t => simp only [Track.step, Track.onDown]; split <;> simp
  | move t =>
    simp only [Track.step, Track.onMove]
    split <;> (try split_ifs) <;> first | exact follow_at_most_one _ _ _ | simp
  | up =>
    simp only [Track.step, Track.onUp, a_moved_press_lifts_as_a_drag]
    split <;> first | exact tapAt_at_most_one _ _ | exact lift_at_most_one _ _ | simp
  | liftAt t =>
    simp only [Track.step, Track.onLiftAt, a_moved_press_lifts_as_a_drag]
    split <;> first | exact lift_at_most_one _ _ | simp
  | wait =>
    simp only [Track.step, Track.onWait]
    split_ifs
    · exact bloomSubs_haptics _ _
    · simp

theorem opening_is_one_tap (m : Track) (h : m.finger = .none) (ho : m.isOpen = false) :
    (m.step .plus).2.1 = [.tap] ∧ (m.step .plus).1.isOpen = true ∧
      (m.step .hold).2.1 = [.tap] ∧ (m.step .hold).1.isOpen = true := by
  simp [Track.step, Track.onPlus, Track.onHold, h, ho, Track.openOn]

theorem closing_is_quiet (m : Track) (h : m.finger = .none) (ho : m.isOpen = true) :
    (m.step .plus).2.1 = [] ∧ (m.step .plus).1.isOpen = false ∧ (m.step .plus).2.2 = [] := by
  simp [Track.step, Track.onPlus, h, ho, Track.close]

theorem follow_open (lift : Bool) (t : Target) (m : Track) :
    (m.follow lift t).1.isOpen = m.isOpen := by
  unfold Track.follow; simp only [Track.collapse, Track.rest, Track.bloomSubs]
  split_ifs <;> simp_all

theorem lift_picks_what_the_finger_caught (m : Track)
    (hf : m.finger = .held ∨ m.finger = .drag ∨ ∃ p, m.finger = .nudge p) (ho : m.isOpen = true) :
    (m.step .up).1.isOpen = false ∧ (m.step .up).1.finger = .none ∧
      (m.step .up).2.1 = ((m.follow true m.pos).1.captured.map fun _ => Haptic.release).toList ∧
      (m.step .up).2.2 = (m.follow true m.pos).1.captured.toList := by
  have hm : (m.step .up) = m.liftAt m.pos := by
    rcases hf with hf | hf | ⟨p, hf⟩ <;> simp [Track.step, Track.onUp, hf, a_moved_press_lifts_as_a_drag]
  rw [hm]
  unfold Track.liftAt
  have := follow_open true m.pos m
  split <;> simp_all [Track.pick, Track.close, lift_follow_quiet]

theorem collapse_visible (m : Track) (i : ℕ) (h : m.collapse.visible i = true) :
    m.visible i = true := by
  simp_all [Track.collapse, Track.visible]

theorem follow_captured (lift : Bool) (t : Target) (m : Track) :
    (m.follow lift t).1.captured =
      (if m.bloomed && !corridor t then m.collapse else m).caught t := by
  unfold Track.follow
  simp only [Track.rest, Track.bloomSubs]
  split_ifs <;> simp_all

theorem follow_captured_visible (lift : Bool) (t : Target) (m : Track) (i : ℕ)
    (h : (m.follow lift t).1.captured = some i) : m.visible i = true := by
  rw [follow_captured] at h
  have := caught_visible _ _ _ h
  split_ifs at this
  · exact collapse_visible _ _ this
  · exact this

theorem liftAt_picks_visible (t : Target) (m : Track) (i : ℕ) (h : i ∈ (m.liftAt t).2.2) :
    m.visible i = true := by
  unfold Track.liftAt at h
  split at h
  · rename_i j hj
    simp only [Track.pick] at h
    split_ifs at h <;> simp at h
    subst h
    exact follow_captured_visible _ _ _ _ hj
  · simp at h

theorem a_lift_never_ticks (t : Target) (m : Track) : Haptic.tick ∉ (m.liftAt t).2.1 := by
  unfold Track.liftAt
  split <;> simp [lift_follow_quiet]

theorem a_tap_never_releases (t : Target) (m : Track) : Haptic.release ∉ (m.tapAt t).2.1 := by
  unfold Track.tapAt
  split_ifs
  · simp
  · split
    · split_ifs <;> simp
    · simp

theorem picks_only_what_shows (m : Track) (e : Event) (i : ℕ) (h : i ∈ (m.step e).2.2) :
    m.visible i = true := by
  cases e with
  | plus => simp only [Track.step, Track.onPlus] at h; split at h <;> (try split_ifs at h) <;> simp_all
  | hold => simp only [Track.step, Track.onHold] at h; split at h <;> simp_all
  | down t => simp only [Track.step, Track.onDown] at h; split at h <;> simp_all
  | move t =>
    simp only [Track.step, Track.onMove] at h
    split at h <;> (try split_ifs at h) <;> simp_all
  | up =>
    simp only [Track.step, Track.onUp, a_moved_press_lifts_as_a_drag] at h
    split at h
    · simp at h
    · simpa [Track.visible] using tapAt_picks_visible _ _ _ h
    · exact liftAt_picks_visible _ _ _ h
    · exact liftAt_picks_visible _ _ _ h
  | liftAt t =>
    simp only [Track.step, Track.onLiftAt, a_moved_press_lifts_as_a_drag] at h
    split at h <;> first | exact liftAt_picks_visible _ _ _ h | simp at h
  | wait =>
    simp only [Track.step, Track.onWait] at h
    simp at h

theorem subs_are_picked_only_bloomed (m : Track) (e : Event) (i : ℕ) (h : i ∈ (m.step e).2.2)
    (hs : arcCount ≤ i) : m.bloomed = true :=
  visible_sub m i (picks_only_what_shows m e i h) hs

theorem a_pick_closes (m : Track) (e : Event) (h : (m.step e).2.2 ≠ []) :
    (m.step e).1.isOpen = false := by
  cases e with
  | plus => simp only [Track.step, Track.onPlus] at h ⊢; split at h <;> (try split_ifs at h) <;> simp_all
  | hold => simp only [Track.step, Track.onHold] at h ⊢; split at h <;> simp_all
  | down t => simp only [Track.step, Track.onDown] at h ⊢; split at h <;> simp_all
  | move t =>
    simp only [Track.step, Track.onMove] at h ⊢
    split at h <;> (try split_ifs at h) <;> simp_all
  | up =>
    simp only [Track.step, Track.onUp, a_moved_press_lifts_as_a_drag] at h ⊢
    cases hf : m.finger <;> simp only [hf] at h ⊢
    · simp at h
    · exact liftAt_closes _ _
    · exact tapAt_pick_closes _ _ h
    · exact liftAt_closes _ _
    · exact liftAt_closes _ _
  | liftAt t =>
    simp only [Track.step, Track.onLiftAt, a_moved_press_lifts_as_a_drag] at h ⊢
    split <;> first | simp_all; done | exact liftAt_closes _ _
  | wait => simp [Track.step, Track.onWait] at h

theorem follow_tick (lift : Bool) (t : Target) (m : Track) (h : (m.follow lift t).2 = [.tick]) :
    (m.follow lift t).1.captured ≠ m.captured ∧ (m.follow lift t).1.captured.isSome := by
  rw [follow_haptics] at h
  by_cases hc : (m.follow lift t).1.captured ≠ m.captured ∧
    (m.follow lift t).1.captured.isSome ∧ lift = false
  · exact ⟨hc.1, hc.2.1⟩
  · simp [hc] at h

theorem a_tick_on_a_move_is_a_new_catch (m : Track) (t : Target)
    (h : (m.step (.move t)).2.1 = [.tick]) :
    (m.step (.move t)).1.captured ≠ m.captured ∧ (m.step (.move t)).1.captured.isSome := by
  simp only [Track.step, Track.onMove] at h ⊢
  split at h
  · simp at h
  · by_cases hp : t = ‹Target›
    · simp [hp] at h
    · simp only [hp, ↓reduceIte] at h ⊢
      exact follow_tick _ _ _ h
  · exact follow_tick _ _ _ h
  · exact follow_tick _ _ _ h

theorem a_rest_blooms_with_one_tick (m : Track) (h : m.timer = true) (ho : m.isOpen = true)
    (hb : m.bloomed = false) :
    (m.step .wait).2.1 = [.tick] ∧ (m.step .wait).1.bloomed = true := by
  simp [Track.step, Track.onWait, Track.bloomSubs, h, ho, hb]

end Repsilon.Menu
