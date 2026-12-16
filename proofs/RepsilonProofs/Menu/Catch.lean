import Mathlib.Tactic

namespace Repsilon.Menu

def letGo : ℤ := 12

structure Spot where
  x : ℤ
  y : ℤ
  edge : ℤ
  shown : Bool
deriving DecidableEq, Repr

def Spot.d2 (s : Spot) (px py : ℤ) : ℤ := (px - s.x) ^ 2 + (py - s.y) ^ 2

def Spot.reaches (s : Spot) (px py : ℤ) : Bool := s.shown && decide (s.d2 px py < s.edge ^ 2)

def nearer (d : ℕ → ℤ) (ok : ℕ → Bool) (best : Option ℕ) (i : ℕ) : Option ℕ :=
  match best with
  | none => if ok i then some i else none
  | some b => if ok i && decide (d i < d b) then some i else some b

def bestOf (d : ℕ → ℤ) (ok : ℕ → Bool) (l : List ℕ) (acc : Option ℕ := none) : Option ℕ :=
  l.foldl (nearer d ok) acc

def caughtBy (ss : List Spot) (held : Option ℕ) (px py : ℤ) : Option ℕ :=
  let d := fun i => (ss.getD i ⟨0, 0, 0, false⟩).d2 px py
  let ok := fun i => (ss.getD i ⟨0, 0, 0, false⟩).reaches px py
  let best := bestOf d ok (List.range ss.length)
  match held with
  | some h =>
    let s := ss.getD h ⟨0, 0, 0, false⟩
    if h < ss.length && s.shown && decide (s.d2 px py < (s.edge + letGo) ^ 2) &&
        (match best with | none => true | some b => decide (d h ≤ d b)) then some h
    else best
  | none => best

theorem bestOf_some (d : ℕ → ℤ) (ok : ℕ → Bool) (l : List ℕ) (acc : Option ℕ) (r : ℕ)
    (hacc : ∀ a, acc = some a → ok a = true)
    (h : bestOf d ok l acc = some r) :
    ok r = true ∧ (acc = some r ∨ r ∈ l) ∧ (∀ j ∈ l, ok j = true → d r ≤ d j) ∧
      ∀ a, acc = some a → d r ≤ d a := by
  induction l generalizing acc with
  | nil =>
    simp only [bestOf, List.foldl_nil] at h
    subst h
    exact ⟨hacc r rfl, Or.inl rfl, by simp, fun a ha => by cases ha; rfl⟩
  | cons i l ih =>
    simp only [bestOf, List.foldl_cons] at h
    have hstep : ∀ a, nearer d ok acc i = some a → ok a = true := by
      intro a ha
      unfold nearer at ha
      split at ha <;> split_ifs at ha with hc <;> simp_all
    obtain ⟨hr, hor, hall, hacc'⟩ := ih (nearer d ok acc i) hstep h
    refine ⟨hr, ?_, ?_, ?_⟩
    · rcases hor with hor | hor
      · unfold nearer at hor
        split at hor <;> split_ifs at hor <;> simp_all
      · exact Or.inr (List.mem_cons_of_mem _ hor)
    · intro j hj hok
      rcases List.mem_cons.mp hj with rfl | hj
      · unfold nearer at hacc'
        cases hacc0 : acc with
        | none => simp_all
        | some b =>
          simp only [hacc0] at hacc'
          by_cases hc : d j < d b
          · have := hacc' j (by simp [hok, hc])
            exact this
          · have := hacc' b (by simp [hok, hc])
            omega
      · exact hall j hj hok
    · intro a ha
      subst ha
      unfold nearer at hacc'
      simp only at hacc'
      split_ifs at hacc' with hc
      · have := hacc' i rfl
        simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
        omega
      · exact hacc' a rfl

theorem bestOf_none (d : ℕ → ℤ) (ok : ℕ → Bool) (l : List ℕ) (acc : Option ℕ)
    (h : bestOf d ok l acc = none) : acc = none ∧ ∀ j ∈ l, ok j = false := by
  induction l generalizing acc with
  | nil => simp_all [bestOf]
  | cons i l ih =>
    simp only [bestOf, List.foldl_cons] at h
    obtain ⟨h1, h2⟩ := ih _ h
    cases acc with
    | none =>
      simp only [nearer] at h1
      split_ifs at h1 with hc
      refine ⟨rfl, ?_⟩
      intro j hj
      rcases List.mem_cons.mp hj with rfl | hj
      · simpa using hc
      · exact h2 j hj
    | some b =>
      simp only [nearer] at h1
      split_ifs at h1

variable (ss : List Spot) (px py : ℤ)

def spotAt (i : ℕ) : Spot := ss.getD i ⟨0, 0, 0, false⟩

def dAt (i : ℕ) : ℤ := (spotAt ss i).d2 px py

def okAt (i : ℕ) : Bool := (spotAt ss i).reaches px py

def bestAt : Option ℕ := bestOf (dAt ss px py) (okAt ss px py) (List.range ss.length)

theorem caughtBy_eq (held : Option ℕ) : caughtBy ss held px py =
    match held with
    | some h =>
      if h < ss.length && (spotAt ss h).shown &&
          decide (dAt ss px py h < ((spotAt ss h).edge + letGo) ^ 2) &&
          (match bestAt ss px py with | none => true | some b => decide (dAt ss px py h ≤ dAt ss px py b))
      then some h else bestAt ss px py
    | none => bestAt ss px py := rfl

theorem bestAt_some (r : ℕ) (h : bestAt ss px py = some r) :
    r < ss.length ∧ (spotAt ss r).shown = true ∧ dAt ss px py r < (spotAt ss r).edge ^ 2 ∧
      ∀ j < ss.length, (spotAt ss j).shown = true → dAt ss px py j < (spotAt ss j).edge ^ 2 →
        dAt ss px py r ≤ dAt ss px py j := by
  obtain ⟨hok, hor, hall, -⟩ := bestOf_some _ _ _ none r (by simp) h
  simp only [okAt, Spot.reaches, Bool.and_eq_true, decide_eq_true_eq] at hok
  rcases hor with hor | hor
  · simp at hor
  refine ⟨List.mem_range.mp hor, hok.1, hok.2, fun j hj hs hd => hall j (List.mem_range.mpr hj) ?_⟩
  simp [okAt, Spot.reaches, hs, dAt] at *
  exact hd

theorem bestAt_none (h : bestAt ss px py = none) :
    ∀ j < ss.length, ¬((spotAt ss j).shown = true ∧ dAt ss px py j < (spotAt ss j).edge ^ 2) := by
  have := (bestOf_none _ _ _ none h).2
  intro j hj ⟨hs, hd⟩
  have := this j (List.mem_range.mpr hj)
  simp [okAt, Spot.reaches, hs] at this
  exact absurd hd (not_lt.mpr this)

theorem a_catch_is_shown (held : Option ℕ) (i : ℕ) (h : caughtBy ss held px py = some i) :
    i < ss.length ∧ (spotAt ss i).shown = true := by
  rw [caughtBy_eq] at h
  cases held with
  | none => exact (bestAt_some ss px py i h).imp_right fun h => h.1
  | some k =>
    simp only at h
    split_ifs at h with hc
    · cases h
      simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
      exact ⟨hc.1.1.1, hc.1.1.2⟩
    · exact (bestAt_some ss px py i h).imp_right fun h => h.1

theorem a_new_catch_is_the_nearest_in_reach (held : Option ℕ) (i : ℕ)
    (h : caughtBy ss held px py = some i) (hn : held ≠ some i) :
    dAt ss px py i < (spotAt ss i).edge ^ 2 ∧
      ∀ j < ss.length, (spotAt ss j).shown = true → dAt ss px py j < (spotAt ss j).edge ^ 2 →
        dAt ss px py i ≤ dAt ss px py j := by
  rw [caughtBy_eq] at h
  cases held with
  | none => exact (bestAt_some ss px py i h).2.2
  | some k =>
    simp only at h
    split_ifs at h with hc
    · cases h; exact absurd rfl hn
    · exact (bestAt_some ss px py i h).2.2

theorem a_held_catch_lets_go_only_past_its_reach (held : Option ℕ) (i : ℕ)
    (hedge : ∀ j, 0 ≤ (spotAt ss j).edge) (h : caughtBy ss held px py = some i) :
    dAt ss px py i < ((spotAt ss i).edge + letGo) ^ 2 := by
  have widen : dAt ss px py i < (spotAt ss i).edge ^ 2 →
      dAt ss px py i < ((spotAt ss i).edge + letGo) ^ 2 := by
    have := hedge i; intro h1; unfold letGo; nlinarith
  rw [caughtBy_eq] at h
  cases held with
  | none => exact widen (bestAt_some ss px py i h).2.2.1
  | some k =>
    simp only at h
    split_ifs at h with hc
    · cases h
      simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
      exact hc.1.2
    · exact widen (bestAt_some ss px py i h).2.2.1

theorem the_held_bubble_is_kept (h : ℕ) (hl : h < ss.length) (hs : (spotAt ss h).shown = true)
    (hd : dAt ss px py h < ((spotAt ss h).edge + letGo) ^ 2)
    (hn : ∀ j < ss.length, (spotAt ss j).shown = true → dAt ss px py j < (spotAt ss j).edge ^ 2 →
      dAt ss px py h ≤ dAt ss px py j) :
    caughtBy ss (some h) px py = some h := by
  rw [caughtBy_eq]
  simp only
  split_ifs with hc
  · rfl
  · exfalso
    apply hc
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    refine ⟨⟨⟨hl, hs⟩, hd⟩, ?_⟩
    cases hb : bestAt ss px py with
    | none => rfl
    | some b =>
      obtain ⟨hbl, hbs, hbd, -⟩ := bestAt_some ss px py b hb
      simpa using hn b hbl hbs hbd

theorem nothing_caught_means_nothing_in_reach (held : Option ℕ)
    (h : caughtBy ss held px py = none) :
    ∀ j < ss.length, ¬((spotAt ss j).shown = true ∧ dAt ss px py j < (spotAt ss j).edge ^ 2) := by
  rw [caughtBy_eq] at h
  cases held with
  | none => exact bestAt_none ss px py h
  | some k =>
    simp only at h
    split_ifs at h
    exact bestAt_none ss px py h

end Repsilon.Menu
