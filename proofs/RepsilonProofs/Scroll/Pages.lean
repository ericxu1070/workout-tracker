import Mathlib.Tactic

namespace Repsilon.Scroll

def passPage (ids : List String) (start : Option String) : ℕ :=
  (ids.findIdx? fun i => some i = start).getD 0

theorem the_pass_page_is_a_page (ids : List String) (start : Option String) (h : ids ≠ []) :
    passPage ids start < ids.length := by
  unfold passPage
  cases hf : ids.findIdx? (fun i => some i = start) with
  | none => simpa using List.length_pos_of_ne_nil h
  | some k => simpa using List.findIdx?_eq_some_iff_findIdx_eq.1 hf |>.1

theorem the_pass_page_shows_the_start (ids : List String) (s : String) (h : s ∈ ids) :
    ∃ hk : passPage ids (some s) < ids.length, ids[passPage ids (some s)] = s := by
  unfold passPage
  obtain ⟨k, hk⟩ : ∃ k, ids.findIdx? (fun i => some i = some s) = some k := by
    cases hf : ids.findIdx? (fun i => some i = some s) with
    | none =>
      rw [List.findIdx?_eq_none_iff] at hf
      simpa using hf s h
    | some k => exact ⟨k, rfl⟩
  obtain ⟨hlt, hget⟩ := (List.findIdx?_eq_some_iff_getElem.1 hk)
  simp only [hk, Option.getD_some]
  exact ⟨hlt, by simpa using hget.1⟩

theorem the_pass_page_is_the_first_match (ids : List String) (s : String) (j : ℕ) (hj : j < ids.length)
    (hlt : j < passPage ids (some s)) : ids[j] ≠ s := by
  unfold passPage at hlt
  cases hf : ids.findIdx? (fun i => some i = some s) with
  | none => rw [hf, Option.getD_none] at hlt; omega
  | some k =>
    rw [hf, Option.getD_some] at hlt
    have := (List.findIdx?_eq_some_iff_getElem.1 hf).2.2 j hlt
    simpa using this

end Repsilon.Scroll
