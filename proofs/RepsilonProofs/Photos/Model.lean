import Mathlib.Tactic

namespace Repsilon.Photos

def guide {α : Type} (shots : List α) : Option α := shots.getLast?

theorem a_first_photo_has_no_guide {α : Type} : guide ([] : List α) = none := rfl

theorem the_guide_is_the_last_photo {α : Type} (shots : List α) (x : α) :
    guide (shots ++ [x]) = some x := by
  simp [guide]

theorem the_guide_is_a_photo_of_the_category {α : Type} (shots : List α) (x : α)
    (h : guide shots = some x) : x ∈ shots := by
  simpa [guide] using List.mem_of_getLast? h

def guideIn {α : Type} (shots : List (α × Option ℕ)) (g : Option ℕ) : Option α :=
  guide ((shots.filter (·.2 == g)).map (·.1))

theorem a_new_group_has_no_guide {α : Type} (shots : List (α × Option ℕ)) (g : Option ℕ)
    (h : ∀ s ∈ shots, s.2 ≠ g) : guideIn shots g = none := by
  have : shots.filter (·.2 == g) = [] := List.filter_eq_nil_iff.mpr (by simpa using h)
  simp [guideIn, this, guide]

theorem the_guide_is_the_last_photo_of_its_group {α : Type} (shots : List (α × Option ℕ))
    (x : α) (g : Option ℕ) : guideIn (shots ++ [(x, g)]) g = some x := by
  simp [guideIn, guide]

theorem another_groups_photo_never_guides {α : Type} (shots : List (α × Option ℕ))
    (x : α) (g h : Option ℕ) (hg : h ≠ g) : guideIn (shots ++ [(x, h)]) g = guideIn shots g := by
  simp [guideIn, hg]

theorem an_ungrouped_photo_never_guides_a_group {α : Type} (shots : List (α × Option ℕ))
    (x : α) (g : ℕ) : guideIn (shots ++ [(x, none)]) (some g) = guideIn shots (some g) :=
  another_groups_photo_never_guides shots x (some g) none (by simp)

def thumb {α : Type} (chosen : Option α) (shots : List α) : Option α := chosen.or (guide shots)

theorem a_chosen_thumbnail_shows_whatever_it_is {α : Type} (c : α) (shots : List α) :
    thumb (some c) shots = some c := rfl

theorem without_a_choice_the_newest_photo_shows {α : Type} (shots : List α) (x : α) :
    thumb none (shots ++ [x]) = some x := by
  simp [thumb, guide]

theorem no_photo_and_no_choice_show_nothing {α : Type} : thumb (none : Option α) [] = none := rfl

def ghostOpacity : ℚ := 3 / 20
def outlineOpacity : ℚ := 1 / 2

theorem the_ghost_is_faint_and_its_outline_stronger :
    0 < ghostOpacity ∧ ghostOpacity < outlineOpacity ∧ outlineOpacity < 1 := by
  norm_num [ghostOpacity, outlineOpacity]

def selfTimers : List ℕ := [0, 3, 5, 10]

def item (s : ℕ) : String := if s = 0 then "Off" else s!"{s} s"

def chip (s : ℕ) : String := if s = 0 then "Timer off" else s!"{s} s timer"

structure Cam where
  timer : ℕ := 0
  count : Option ℕ := none
deriving DecidableEq, Repr

inductive Ev where
  | pick (s : ℕ) | shutter | second
deriving DecidableEq, Repr

def Cam.step (c : Cam) : Ev → Cam × ℕ
  | .pick s => ({ timer := s, count := none }, 0)
  | .shutter =>
    match c.count with
    | some _ => ({ c with count := none }, 0)
    | none => if c.timer = 0 then (c, 1) else ({ c with count := some c.timer }, 0)
  | .second =>
    match c.count with
    | some n => if 1 < n then ({ c with count := some (n - 1) }, 0) else ({ c with count := none }, 1)
    | none => (c, 0)

def Cam.run (c : Cam) : List Ev → Cam × ℕ
  | [] => (c, 0)
  | e :: es => ((c.step e).1.run es).1 |> fun d => (d, (c.step e).2 + ((c.step e).1.run es).2)

theorem each_action_shoots_at_most_once (c : Cam) (e : Ev) : (c.step e).2 ≤ 1 := by
  cases e <;> simp only [Cam.step] <;> (try split) <;> (try split_ifs) <;> simp

def Cam.ok (c : Cam) : Prop := ∀ n, c.count = some n → 0 < n ∧ n ≤ c.timer

theorem the_count_stays_within_the_timer (c : Cam) (e : Ev) (h : c.ok) : (c.step e).1.ok := by
  intro n hn
  have hc := h
  unfold Cam.ok at hc
  cases e <;> cases hk : c.count <;> simp only [Cam.step, hk] at hn ⊢
  · simp at hn
  · simp at hn
  · split_ifs at hn ⊢ with ht
    · simp_all
    · simp at hn ⊢; omega
  · simp at hn
  · simp_all
  · rename_i m
    have := hc m hk
    split_ifs at hn ⊢
    simp at hn ⊢
    omega

theorem a_stop_or_a_pick_never_shoots (c : Cam) (s : ℕ) (h : c.count.isSome) :
    (c.step .shutter) = ({ c with count := none }, 0) ∧ (c.step (.pick s)).2 = 0 := by
  obtain ⟨n, hn⟩ := Option.isSome_iff_exists.mp h
  simp [Cam.step, hn]

theorem a_countdown_shoots_once_after_its_seconds (t : ℕ) (ht : t ∈ selfTimers) (h0 : t ≠ 0) :
    let c : Cam := { timer := t }
    (c.run (.shutter :: List.replicate (t - 1) .second)).2 = 0 ∧
      (c.run (.shutter :: List.replicate t .second)).2 = 1 ∧
      (c.run (.shutter :: List.replicate t .second)).1 = c := by
  simp only [selfTimers, List.mem_cons, List.not_mem_nil, or_false] at ht
  rcases ht with rfl | rfl | rfl | rfl <;> first | exact absurd rfl h0 | decide

theorem no_timer_shoots_at_once (c : Cam) (h : c.timer = 0) (hc : c.count = none) :
    c.step .shutter = (c, 1) := by
  simp [Cam.step, h, hc]

def slotMs (k : ℕ) : ℕ := (Nat.sqrt (40000 * 2 ^ (8 - k)) + 1) / 2

def stops : List ℕ := List.range 9

theorem the_stops_hold_from_1600_to_100_ms :
    stops.map slotMs = [1600, 1131, 800, 566, 400, 283, 200, 141, 100] := by
  decide +kernel

theorem slower_left_and_faster_right (k : ℕ) (h : k < 8) : slotMs (k + 1) < slotMs k := by
  interval_cases k <;> decide +kernel

theorem every_two_stops_halve_the_hold (k : ℕ) (h : k ≤ 6) :
    (2 * slotMs (k + 2) : ℤ) - slotMs k ∈ ({-1, 0, 1} : Set ℤ) ∧
      (Even k → 2 * slotMs (k + 2) = slotMs k) := by
  interval_cases k <;> simp [slotMs, Nat.sqrt] <;> decide +kernel

theorem slotMs_is_the_nearest_ms (k : ℕ) (h : k ≤ 8) :
    |(slotMs k : ℝ) - 400 * (2 : ℝ) ^ (((4 : ℝ) - k) / 2)| ≤ 1 / 2 := by
  set n := 40000 * 2 ^ (8 - k) with hn
  have hv : 2 * (400 * (2 : ℝ) ^ (((4 : ℝ) - k) / 2)) = Real.sqrt n := by
    rw [hn, Nat.cast_mul, Nat.cast_pow, Real.sqrt_mul (by norm_num),
      show ((40000 : ℕ) : ℝ) = 200 ^ 2 by norm_num, Real.sqrt_sq (by norm_num),
      Real.sqrt_eq_rpow, ← Real.rpow_natCast, ← Real.rpow_mul (by norm_num)]
    rw [show (((8 - k : ℕ) : ℝ)) = 8 - k by rw [Nat.cast_sub h]; norm_num]
    rw [show ((8 : ℝ) - k) * (1 / 2) = 2 + ((4 : ℝ) - k) / 2 by ring,
      Real.rpow_add (by norm_num)]
    norm_num
    ring
  set s := Nat.sqrt n
  have h1 : (s : ℝ) ≤ Real.sqrt n := by
    rw [Real.le_sqrt (by positivity) (by positivity)]
    exact_mod_cast Nat.sqrt_le' n
  have h2 : Real.sqrt n < s + 1 := by
    rw [Real.sqrt_lt' (by positivity)]
    exact_mod_cast Nat.lt_succ_sqrt' n
  have hs : slotMs k = (s + 1) / 2 := rfl
  rw [abs_le, hs]
  rcases Nat.even_or_odd s with ⟨m, hm⟩ | ⟨m, hm⟩
  · rw [hm, show (m + m + 1) / 2 = m by omega]
    have : ((s : ℕ) : ℝ) = 2 * m := by rw [hm]; push_cast; ring
    constructor <;> linarith
  · rw [hm, show (2 * m + 1 + 1) / 2 = m + 1 by omega]
    have : ((s : ℕ) : ℝ) = 2 * m + 1 := by rw [hm]; push_cast; ring
    push_cast
    constructor <;> linarith

def centis (ms : ℕ) : ℕ := (ms + 5) / 10

theorem no_two_stops_round_to_the_same_hundredth :
    (stops.map fun k => centis (slotMs k)).Nodup := by
  decide +kernel

def seconds (ms : ℕ) : String :=
  let c := centis ms
  let frac := if c % 10 = 0 then s!"{c % 100 / 10}" else s!"{c % 100 / 10}{c % 10}"
  if c % 100 = 0 then s!"{c / 100} s" else s!"{c / 100}.{frac} s"

def nameMax : ℕ := 24

def trim (s : List Char) : List Char :=
  ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

def key (s : List Char) : List Char := (trim s).map Char.toLower

def taken (names : List (ℕ × List Char)) (id : Option ℕ) (name : List Char) : Bool :=
  names.any fun c => some c.1 != id && c.2.map Char.toLower == key name

def canSave (names : List (ℕ × List Char)) (id : Option ℕ) (name : List Char) : Bool :=
  !(trim name).isEmpty && !taken names id name

theorem a_name_is_taken_whatever_its_case_and_spaces (names : List (ℕ × List Char)) (c : ℕ × List Char)
    (hc : c ∈ names) (id : Option ℕ) (hid : some c.1 ≠ id) (name : List Char)
    (h : key name = c.2.map Char.toLower) :
    canSave names id name = false := by
  simp only [canSave, taken, Bool.and_eq_false_iff, Bool.not_eq_false', List.any_eq_true]
  right
  exact ⟨c, hc, by simp [hid, h]⟩

theorem a_category_keeps_its_own_name (names : List (ℕ × List Char)) (id : ℕ)
    (h : ∀ c ∈ names, c.1 ≠ id → c.2.map Char.toLower ≠ key n) :
    taken names (some id) n = false := by
  simp only [taken, List.any_eq_false]
  intro c hc
  by_cases hi : c.1 = id
  · simp [hi]
  · simp [hi, h c hc hi]

structure Album where
  cats : List (ℕ × List Char) := []
deriving DecidableEq, Repr

inductive Op where
  | create (name : List Char) | delete (id : ℕ) | move (src dst : ℕ) | rename (id : ℕ) (name : List Char)
deriving DecidableEq, Repr

def Album.next (a : Album) : ℕ := (a.cats.map (·.1)).foldr max 0 + 1

def Album.step (a : Album) : Op → Album
  | .create n => { cats := a.cats ++ [(a.next, trim n)] }
  | .delete id => { cats := a.cats.filter (·.1 != id) }
  | .move s d => { cats := (a.cats.eraseIdx s).insertIdx d (a.cats.getD s (0, [])) }
  | .rename id n => { cats := a.cats.map fun c => if c.1 = id then (id, trim n) else c }

theorem an_album_starts_with_no_group : ({} : Album).cats = [] := rfl

theorem a_deleted_group_is_gone (a : Album) (id : ℕ) :
    id ∉ (a.step (.delete id)).cats.map (·.1) := by
  simp [Album.step]

theorem le_foldr_max (l : List ℕ) (x : ℕ) (h : x ∈ l) : x ≤ l.foldr max 0 := by
  induction l with
  | nil => simp at h
  | cons y ys ih =>
    simp only [List.foldr_cons, List.mem_cons] at h ⊢
    rcases h with rfl | h
    · exact le_max_left _ _
    · exact le_trans (ih h) (le_max_right _ _)

def Album.good (a : Album) : Prop := (a.cats.map (·.1)).Nodup

theorem a_new_category_gets_a_new_id (a : Album) : a.next ∉ a.cats.map (·.1) := by
  intro h
  have := le_foldr_max _ _ h
  simp only [Album.next] at this
  omega

theorem no_two_groups_share_an_id (a : Album) (o : Op) (h : a.good)
    (hm : ∀ s d, o = .move s d → False) : (a.step o).good := by
  cases o with
  | create n =>
    simp only [Album.good, Album.step, List.map_append, List.map_cons, List.map_nil]
    exact List.nodup_append.mpr ⟨h, List.nodup_singleton _,
      fun x hx y hy => by simp at hy; subst hy; rintro rfl; exact a_new_category_gets_a_new_id a hx⟩
  | delete id =>
    exact List.Nodup.sublist (List.Sublist.map _ List.filter_sublist) h
  | move s d => exact absurd rfl (hm s d)
  | rename id n =>
    simp only [Album.good, Album.step, List.map_map] at h ⊢
    convert h using 2
    funext c
    simp only [Function.comp]
    split_ifs with hc <;> simp [hc]

def version : ℕ := 2

def oldBody : ℕ × List Char := (1, "Body".toList)

def migrate (v : ℕ) (cats : List (ℕ × List Char)) (photos : ℕ → ℕ) : List (ℕ × List Char) :=
  if v < version then cats.filter fun c => !(c == oldBody && photos c.1 == 0) else cats

theorem a_group_with_photos_stays (v : ℕ) (cats : List (ℕ × List Char)) (photos : ℕ → ℕ)
    (c : ℕ × List Char) (hc : c ∈ cats) (hp : 0 < photos c.1) : c ∈ migrate v cats photos := by
  unfold migrate
  split_ifs
  · simp only [List.mem_filter]
    exact ⟨hc, by simp [Nat.pos_iff_ne_zero.mp hp]⟩
  · exact hc

theorem a_saved_album_is_untouched (v : ℕ) (hv : version ≤ v) (cats : List (ℕ × List Char))
    (photos : ℕ → ℕ) : migrate v cats photos = cats := by
  simp [migrate, show ¬ v < version by omega]

theorem only_the_old_empty_body_goes (v : ℕ) (cats : List (ℕ × List Char)) (photos : ℕ → ℕ)
    (c : ℕ × List Char) (hc : c ∈ cats) (hg : c ∉ migrate v cats photos) :
    v < version ∧ c = oldBody ∧ photos 1 = 0 := by
  unfold migrate at hg
  split_ifs at hg with hv
  · refine ⟨hv, ?_⟩
    by_contra hne
    apply hg
    simp only [List.mem_filter, hc, true_and]
    by_cases h1 : c = oldBody
    · subst h1
      have : photos 1 ≠ 0 := fun h0 => hne ⟨rfl, h0⟩
      simp [oldBody, this]
    · simp [h1]
  · exact absurd hc hg

end Repsilon.Photos
