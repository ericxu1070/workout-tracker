import Mathlib.Tactic

namespace Repsilon.Overlay

def milestoneStep (days : ℕ) : Option ℕ := (List.range (days + 1)).find? (7 * 2 ^ · = days)

inductive Party where
  | record
  | milestone (through days : ℕ)
deriving DecidableEq, Repr

structure Parties where
  queue : List Party
  seen : Option (ℕ × ℕ)
deriving DecidableEq, Repr

def Parties.quiet (p : Parties) (through days : ℕ) : Bool :=
  match p.seen with
  | some (d, n) => through + 1 ≤ d + days && days ≤ n
  | none => false

def Parties.record (p : Parties) : Parties := { p with queue := p.queue ++ [.record] }

def Parties.streak (p : Parties) (through days : ℕ) : Parties :=
  if (milestoneStep days).isNone || Party.milestone through days ∈ p.queue || p.quiet through days then p
  else { p with queue := p.queue ++ [.milestone through days] }

def Parties.playing (p : Parties) : Option Party := p.queue.head?

def Parties.started (p : Parties) : Parties :=
  match p.playing with
  | some (.milestone t d) => { p with seen := some (t, d) }
  | _ => p

def Parties.finished (p : Parties) : Parties := { p with queue := p.queue.tail }

def Parties.keys (p : Parties) : List (ℕ × ℕ) :=
  p.queue.filterMap fun | .milestone t d => some (t, d) | .record => none

theorem milestone_step_iff (days k : ℕ) : milestoneStep days = some k ↔
    7 * 2 ^ k = days ∧ ∀ j < k, 7 * 2 ^ j ≠ days := by
  unfold milestoneStep
  constructor
  · intro h
    have hk := List.find?_some h
    simp only [decide_eq_true_eq] at hk
    refine ⟨hk, fun j hj he => ?_⟩
    have := Nat.pow_lt_pow_right (by norm_num : 1 < 2) hj
    omega
  · rintro ⟨rfl, -⟩
    rw [List.find?_eq_some_iff_append]
    have hk : k < 7 * 2 ^ k + 1 := by
      have := Nat.lt_two_pow_self (n := k); omega
    refine ⟨by simp, List.range k, (List.range' (k + 1) (7 * 2 ^ k - k)), ?_, ?_⟩
    · rw [List.range_eq_range', List.range_eq_range']
      rw [show 7 * 2 ^ k + 1 = k + (1 + (7 * 2 ^ k - k)) by omega, ← List.range'_append_1]
      rw [Nat.add_comm 1, List.range'_succ, Nat.zero_add]
    · intro j hj
      simp only [List.mem_range] at hj
      have := Nat.pow_lt_pow_right (by norm_num : 1 < 2) hj
      simp; omega

theorem only_milestones_queue (p : Parties) (t d : ℕ) (h : p.streak t d ≠ p) :
    ∃ k, 7 * 2 ^ k = d := by
  unfold Parties.streak at h
  cases hs : milestoneStep d with
  | none => simp [hs] at h
  | some k => exact ⟨k, ((milestone_step_iff d k).1 hs).1⟩

theorem a_lower_milestone_in_the_same_run_stays_quiet (p : Parties) (d n t k : ℕ)
    (hs : p.seen = some (d, n)) (hrun : t + 1 ≤ d + k) (hlow : k ≤ n) : p.streak t k = p := by
  unfold Parties.streak Parties.quiet
  simp [hs, hrun, hlow]

theorem a_played_milestone_never_plays_again (p : Parties) (t k : ℕ) (hk : 0 < k)
    (h : p.playing = some (.milestone t k)) : (p.started.finished.streak t k) = p.started.finished :=
  a_lower_milestone_in_the_same_run_stays_quiet _ t k t k
    (by simp [Parties.started, Parties.finished, h]) (by omega) le_rfl

theorem streak_never_queues_a_key_twice (p : Parties) (h : p.keys.Nodup) (t d : ℕ) :
    (p.streak t d).keys.Nodup := by
  unfold Parties.streak
  split
  · exact h
  · rename_i hn
    simp only [Parties.keys, List.filterMap_append, List.filterMap_cons, List.filterMap_nil] at h ⊢
    refine List.nodup_append.2 ⟨h, List.nodup_singleton _, ?_⟩
    intro a ha b hb
    simp only [List.mem_singleton] at hb
    subst hb
    rintro rfl
    obtain ⟨x, hx, hxe⟩ := List.mem_filterMap.1 ha
    cases x with
    | record => simp at hxe
    | milestone t' d' =>
      simp only [Option.some.injEq, Prod.mk.injEq] at hxe
      obtain ⟨rfl, rfl⟩ := hxe
      exact hn (by simp [hx])

theorem record_keeps_keys (p : Parties) : p.record.keys = p.keys := by
  simp [Parties.record, Parties.keys]

theorem finishing_keeps_keys_unique (p : Parties) (h : p.keys.Nodup) : p.finished.keys.Nodup := by
  unfold Parties.finished Parties.keys at *
  cases hq : p.queue with
  | nil => simp
  | cons x xs =>
    rw [hq] at h
    cases x <;> simp_all

theorem one_plays_at_a_time (p : Parties) : p.finished.playing = p.queue[1]? := by
  unfold Parties.finished Parties.playing
  cases p.queue <;> simp [List.head?_eq_getElem?]

theorem a_party_waits_its_turn (p : Parties) (x : Party) (h : x ∈ p.queue) (hx : p.playing ≠ some x) :
    x ∈ p.finished.queue := by
  unfold Parties.playing at hx
  unfold Parties.finished
  cases hq : p.queue with
  | nil => simp [hq] at h
  | cons y ys =>
    rw [hq] at h hx
    simp only [List.head?_cons, ne_eq, Option.some.injEq] at hx
    simp only [List.mem_cons] at h
    rcases h with rfl | h
    · exact absurd rfl hx
    · simpa using h

end Repsilon.Overlay
