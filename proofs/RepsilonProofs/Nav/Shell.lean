namespace Repsilon.Nav

inductive Tab where
  | home | progress | exercises | account
deriving DecidableEq, Repr

def Tab.all : List Tab := [.home, .progress, .exercises, .account]

def Tab.name : Tab → String
  | .home => "home"
  | .progress => "progress"
  | .exercises => "exercises"
  | .account => "account"

structure Shell where
  tab : Tab
  track : Bool
  opened : List Tab
deriving DecidableEq, Repr

def Shell.start : Shell := ⟨.home, false, [.home]⟩

def Shell.claimsBack (s : Shell) : Bool := s.tab != .home || s.track

def Shell.select (s : Shell) (t : Tab) : Shell :=
  if t = s.tab then { s with track := false }
  else ⟨t, false, if t ∈ s.opened then s.opened else s.opened ++ [t]⟩

def Shell.toggleTrack (s : Shell) : Shell := { s with track := !s.track }

def Shell.back (s : Shell) : Shell := if s.track then { s with track := false } else s.select .home

inductive Action where
  | logWeight | logFood | openPass | stopCardio | openWorkout
deriving DecidableEq, Repr

def Action.all : List Action := [.logWeight, .logFood, .openPass, .stopCardio, .openWorkout]

def Action.name : Action → String
  | .logWeight => "logWeight"
  | .logFood => "logFood"
  | .openPass => "openPass"
  | .stopCardio => "stopCardio"
  | .openWorkout => "openWorkout"

def noticeTab : Action → Option Tab
  | .logWeight => some .home
  | .logFood => some .home
  | .openPass => some .account
  | .stopCardio => none
  | .openWorkout => none

theorem back_settles_within_two (s : Shell) :
    (s.back.back).tab = .home ∧ (s.back.back).claimsBack = false := by
  rcases s with ⟨t, k, o⟩
  cases t <;> cases k <;> simp [Shell.back, Shell.select, Shell.claimsBack] <;> split <;> simp_all

theorem unclaimed_back_leaves_from_home (s : Shell) (h : s.claimsBack = false) :
    s.tab = .home ∧ s.track = false := by
  rcases s with ⟨t, k, o⟩
  cases t <;> cases k <;> simp_all [Shell.claimsBack]

theorem back_closes_track_first (s : Shell) (h : s.track = true) :
    s.back = { s with track := false } := by
  simp [Shell.back, h]

theorem select_keeps_every_place (s : Shell) (t x : Tab) (h : x ∈ s.opened) :
    x ∈ (s.select t).opened := by
  unfold Shell.select; split
  · exact h
  · split <;> simp_all

theorem select_builds_the_tab (s : Shell) (t : Tab) (h : s.tab ∈ s.opened) :
    t ∈ (s.select t).opened ∧ (s.select t).tab = t := by
  unfold Shell.select; split
  · rename_i ht; subst ht; exact ⟨h, rfl⟩
  · split <;> simp_all

theorem select_shuts_the_track (s : Shell) (t : Tab) : (s.select t).track = false := by
  unfold Shell.select; split <;> rfl

theorem a_notice_lands_on_at_most_one_tab (a : Action) :
    (noticeTab a).isNone ∨ ∃ t, noticeTab a = some t := by
  cases h : noticeTab a <;> simp

end Repsilon.Nav
