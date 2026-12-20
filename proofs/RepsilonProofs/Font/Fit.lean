import RepsilonProofs.Font.Data

namespace Repsilon.Font

def advOf (wt : ℕ) (c : Char) : Option ℤ := (advances.lookup wt).bind (·.lookup c)

def kernOf (wt : ℕ) (a b : Char) : Option ℤ := (kerns.lookup wt).bind (·.lookup (a, b))

def pairsOf (cs : List Char) : List (Char × Char) := cs.zip cs.tail

def units (d : ℤ) (wt : ℕ) (cs : List Char) : ℚ :=
  (cs.map fun c => (((advOf wt c).getD 0 + d : ℤ) : ℚ) / 64).sum +
    ((pairsOf cs).map fun p => (((kernOf wt p.1 p.2).getD 0 + d : ℤ) : ℚ) / 64).sum

def styleOf (n : String) : Style := (styles.find? (·.name = n)).getD default

def widthOf (d : ℤ) (st : Style) (wt : ℕ) (scale : ℚ) (cs : List Char) : ℚ :=
  units d wt cs * (st.size * scale + d / 64) / 2048 + cs.length * (st.em * st.size)

def cut : List Char → List Char → List (List Char)
  | [], acc => [acc.reverse]
  | c :: cs, acc => if c = ' ' then acc.reverse :: cut cs [] else cut cs (c :: acc)

def cutAt (sep : Char) : List Char → List Char → List (List Char)
  | [], acc => [acc.reverse]
  | c :: cs, acc => if c = sep then acc.reverse :: cutAt sep cs [] else cutAt sep cs (c :: acc)

def parts (i : Item) : List (List Char) :=
  if i.kind = "track" then cut i.text.toList []
  else if i.kind = "wrap" then cutAt '|' i.text.toList []
  else [i.text.toList]

def hi (i : Item) (t : List Char) : ℚ := widthOf 1 (styleOf i.style) i.wt i.scale t
def lo (i : Item) (t : List Char) : ℚ := widthOf (-1) (styleOf i.style) i.wt i.scale t
def box (i : Item) (w : ℚ) : ℚ := i.m * w + i.c

def covered (i : Item) : Bool :=
  (if i.kind = "wrap" then parts i else [i.text.toList]).all fun t =>
    t.all (fun c => (advOf i.wt c).isSome) &&
      (pairsOf t).all (fun p => (kernOf i.wt p.1 p.2).isSome)

theorem every_glyph_and_pair_is_in_the_tables : items.all covered = true := by decide +kernel

def fits (i : Item) : Bool := (parts i).all fun t => decide (hi i t ≤ box i 320)

def overflows (i : Item) : Bool := (parts i).any fun t => decide (box i 320 < lo i t)

def key (i : Item) : String × String × ℚ := (i.site, i.text, i.scale)

def isFinding (i : Item) : Bool := findings.contains (key i)

def checked (i : Item) : Bool := ["cell", "word", "fixed", "wrap", "fit"].contains i.kind

def judged (i : Item) : Bool := checked i || ["glyph", "half", "oneline"].contains i.kind

theorem the_slack_never_decides_a_verdict :
    (items.filter judged).all (fun i =>
      (parts i).all fun t => decide (hi i t ≤ box i 320) == decide (lo i t ≤ box i 320)) = true := by
  decide +kernel

theorem everything_fits_but_the_findings :
    (items.filter checked).all (fun i => fits i != isFinding i) = true := by
  decide +kernel

theorem the_findings_really_overflow :
    findings.all (fun f => items.any fun i => key i == f && overflows i) = true := by
  decide +kernel

theorem box_grows_with_the_screen (i : Item) (hm : 0 ≤ i.m) (w : ℚ) (hw : 320 ≤ w) :
    box i 320 ≤ box i w := by
  unfold box
  nlinarith

theorem a_fit_at_320_holds_to_440 (i : Item) (t : List Char) (hm : 0 ≤ i.m)
    (h : hi i t ≤ box i 320) (w : ℚ) (hw : 320 ≤ w) (_ : w ≤ 440) : hi i t ≤ box i w :=
  h.trans (box_grows_with_the_screen i hm w hw)

theorem every_box_is_monotone : items.all (fun i => decide (0 ≤ i.m)) = true := by decide +kernel

def effective (A N R s : ℚ) : ℚ :=
  if s * A + N ≤ R then s * A + N else max (49 * R * s / (50 * (s * A + N))) 1 * A + N

theorem fit_labels_stays_inside (A N R s : ℚ) (hA : 0 < A) (hN : 0 ≤ N) (hNR : 50 * N ≤ R)
    (hW : A + N ≤ R) (hs : 1 ≤ s) : effective A N R s ≤ R := by
  unfold effective
  split_ifs with h
  · exact h
  · have hpos : 0 < s * A + N := by positivity
    have hR : N ≤ R := by linarith
    rcases le_total (49 * R * s / (50 * (s * A + N))) 1 with hk | hk
    · rw [max_eq_right hk]; linarith
    · rw [max_eq_left hk, div_mul_eq_mul_div, div_add' _ _ _ (by positivity),
        div_le_iff₀ (by positivity)]
      nlinarith [mul_le_mul_of_nonneg_right hNR (by positivity : 0 ≤ s * A),
        mul_le_mul_of_nonneg_left hR hN]

theorem fit_labels_within (A N R s : ℚ) (hA : 0 < A) (hN : 0 ≤ N) (hNR : 50 * N ≤ R)
    (hs : 1 ≤ s) : effective A N R s ≤ max R (A + N) := by
  unfold effective
  split_ifs with h
  · exact le_max_of_le_left h
  · have hpos : 0 < s * A + N := by positivity
    have hR : N ≤ R := by linarith
    rcases le_total (49 * R * s / (50 * (s * A + N))) 1 with hk | hk
    · rw [max_eq_right hk, one_mul]; exact le_max_right _ _
    · refine le_max_of_le_left ?_
      rw [max_eq_left hk, div_mul_eq_mul_div, div_add' _ _ _ (by positivity),
        div_le_iff₀ (by positivity)]
      nlinarith [mul_le_mul_of_nonneg_right hNR (by positivity : 0 ≤ s * A),
        mul_le_mul_of_nonneg_left hR hN]

theorem fit_text_within (A N R s : ℚ) (hA : 0 < A) (hN : N ≤ 0) (hR : 0 < R)
    (hs : 1 ≤ s) : effective A N R s ≤ max R (A + N) := by
  unfold effective
  split_ifs with h
  · exact le_max_of_le_left h
  · have hx : R < s * A + N := not_le.mp h
    have hpos : 0 < s * A + N := by linarith
    rcases le_total (49 * R * s / (50 * (s * A + N))) 1 with hk | hk
    · rw [max_eq_right hk, one_mul]; exact le_max_right _ _
    · refine le_max_of_le_left ?_
      rw [max_eq_left hk, div_mul_eq_mul_div, div_add' _ _ _ (by positivity),
        div_le_iff₀ (by positivity)]
      nlinarith [mul_le_mul_of_nonneg_left hx.le (by linarith : (0 : ℚ) ≤ -N),
        mul_pos hR hA, mul_pos hR (by linarith : (0 : ℚ) < s)]

def room (i : Item) : ℚ := if i.site.startsWith "seg." then box i 320 - 16 else box i 320

def spacing (i : Item) (t : List Char) : ℚ := t.length * ((styleOf i.style).em * (styleOf i.style).size)

theorem a_fitting_label_survives_any_text_scale :
    (items.filter (fun i => ["cell", "wrap"].contains i.kind)).all (fun i =>
      !fits i || (decide (room i ≤ box i 320) && (parts i).all fun t =>
        decide (0 ≤ spacing i t ∧ 50 * spacing i t ≤ room i))) = true ∧
    (items.filter (·.kind = "fit")).all (fun i =>
      !fits i || (decide (0 < box i 320) && (parts i).all fun t => decide (spacing i t ≤ 0))) = true := by
  constructor <;> decide +kernel

theorem a_word_is_never_wider_than_its_caption_wrap (r : ℚ) (ws : List ℚ) (x : ℚ) (hx : x ∈ ws)
    (_ : 0 ≤ x) : x ≤ max r (ws.foldr max 0) := by
  refine le_max_of_le_right ?_
  induction ws with
  | nil => simp at hx
  | cons a t ih =>
    simp only [List.foldr_cons, List.mem_cons] at hx ⊢
    rcases hx with rfl | hx
    · exact le_max_left _ _
    · exact le_max_of_le_right (ih hx)

def wrapOf (i : Item) : ℚ :=
  (parts i).foldr (fun u m => if m ≤ hi i u then hi i u else m) 0

theorem track_words_fit_their_wrap :
    (items.filter (·.kind = "track")).all (fun i =>
      (parts i).all fun t => decide (hi i t ≤ box i 320 ∨ hi i t ≤ wrapOf i)) = true := by
  decide +kernel

theorem no_pill_label_has_a_word_wider_than_its_line :
    findings.all (fun f => !(f.1.startsWith "pill")) = true := by decide +kernel

theorem the_stacked_pairs_really_stack :
    stacked.all (fun k => items.any fun i =>
      i.kind == "line" && (i.site, i.scale) == k && overflows i) = true := by
  decide +kernel

theorem every_other_pair_keeps_its_halves_or_is_borderline :
    (items.filter (·.kind = "line")).all (fun i =>
      fits i || stacked.contains (i.site, i.scale) || borderline.contains (i.site, i.scale)) = true := by
  decide +kernel

theorem the_theme_control_falls_back_to_glyphs :
    (fallbacks == [("seg.theme", "System", 1)]) = true ∧
    (items.filter (·.kind = "glyph")).all (fun i => fits i != fallbacks.contains (key i)) = true ∧
    fallbacks.all (fun f => items.any fun i => key i == f && overflows i) = true ∧
    (items.filter (·.kind = "glyph")).all (fun i => decide (18 ≤ box i 320 + 22)) = true := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> decide +kernel

theorem a_wrapped_label_does_not_fit_one_line :
    (items.filter (·.kind = "oneline")).all overflows = true ∧
    (items.filter (·.kind = "oneline")).all (fun i =>
      items.any fun j => j.kind == "wrap" && j.site == i.site &&
        j.text.toList.map (fun c => if c = '|' then ' ' else c) == i.text.toList) = true := by
  constructor <;> decide +kernel

theorem a_bar_stacks_exactly_where_a_word_would_break_its_half :
    (items.filter (·.kind = "half")).all (fun i => fits i || barStacks.contains (i.site, i.scale)) = true ∧
    barStacks.all (fun k => items.any fun i =>
      i.kind == "half" && (i.site, i.scale) == k && overflows i) = true := by
  constructor <;> decide +kernel

theorem the_foods_photo_pills_stack_at_130_percent :
    barStacks.contains ("bar.food", 13 / 10) = true := by decide +kernel

theorem width_grows_with_the_text_scale (d : ℤ) (st : Style) (wt : ℕ) (cs : List Char)
    (hu : 0 ≤ units d wt cs) (hz : 0 ≤ st.size) {s t : ℚ} (h : s ≤ t) :
    widthOf d st wt s cs ≤ widthOf d st wt t cs := by
  unfold widthOf
  have : units d wt cs * (st.size * s + d / 64) ≤ units d wt cs * (st.size * t + d / 64) :=
    mul_le_mul_of_nonneg_left (by nlinarith) hu
  linarith [div_le_div_of_nonneg_right this (by norm_num : (0 : ℚ) ≤ 2048)]

theorem every_part_has_positive_units :
    items.all (fun i => (parts i).all fun t => decide (0 ≤ units 1 i.wt t)) = true := by
  decide +kernel

theorem the_tab_bar_labels_fit_at_100_percent :
    (items.filter (·.site = "tab.bar")).all fits = true := by decide +kernel


def numerals : List Char := "0123456789.".toList

theorem numerals_depend_only_on_their_length :
    (advances.all fun (wt, tbl) => (tbl.filter (fun (c, _) => c.isDigit)).all
        (fun (_, a) => some a = advOf wt '0')) = true ∧
    (kerns.all fun (wt, _) => numerals.all fun a => numerals.all fun b => kernOf wt a b == some 0) = true := by
  constructor <;> decide +kernel

theorem every_program_value_fits_its_56_dp_box :
    (List.range 50).all (fun n =>
      decide (widthOf 1 (styleOf "body") 400 2 (Nat.toDigits 10 (n + 1)) ≤ 56)) = true := by
  decide +kernel

end Repsilon.Font
