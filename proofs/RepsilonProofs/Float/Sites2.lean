import RepsilonProofs.Float.Sites
import RepsilonProofs.Float.Display

namespace Repsilon.Float.Sites

open E

theorem shown_agrees {c e θ M S d : ℚ} (p : ℕ) (hc : |c - e| ≤ θ * e) (hS : |S - c| ≤ u * |c|)
    (he : 0 < e) (hM : e ≤ M) (hθ : θ ≤ 1)
    (hsmall : 10 ^ p * (θ * M + u * (2 * M)) < d)
    (hgap : ∀ k : ℤ, d ≤ |e * 10 ^ p - ((k : ℚ) + 1 / 2)|) :
    roundHalfUp (S * 10 ^ p) = roundHalfUp (e * 10 ^ p) := by
  apply roundHalfUp_agrees (d := d) _ hgap
  have hu := u_pos
  have hθ0 : 0 ≤ θ := by
    by_contra h; rw [not_le] at h; nlinarith [abs_nonneg (c - e)]
  have hcabs : |c| ≤ 2 * M := by
    rw [abs_le] at hc ⊢; constructor <;> nlinarith
  have h1 : |S - e| ≤ θ * M + u * (2 * M) := by
    calc |S - e| = |(S - c) + (c - e)| := by ring_nf
      _ ≤ |S - c| + |c - e| := abs_add_le _ _
      _ ≤ u * (2 * M) + θ * M := by
        gcongr
        · exact hS.trans (by gcongr)
        · exact hc.trans (by gcongr)
      _ = _ := by ring
  have hp : (0 : ℚ) < 10 ^ p := by positivity
  calc |S * 10 ^ p - e * 10 ^ p| = 10 ^ p * |S - e| := by
        rw [← sub_mul, abs_mul, abs_of_pos hp, mul_comm]
    _ ≤ 10 ^ p * (θ * M + u * (2 * M)) := by gcongr
    _ < d := hsmall

def kcalE (n : ℕ) : E := .div (.dec ((n : ℚ) / 100)) (.dec (4184 / 1000))

theorem kj_per_serving_rounds_exactly_off_ties (n : ℕ) (hn : 1 ≤ n) (hn2 : n ≤ 1300000)
    (hnt : ∀ k : ℤ, (n : ℚ) / 418.4 ≠ k + 1 / 2) :
    roundHalfUp (kcalE n).dbl = roundHalfUp ((n : ℚ) / 418.4) := by
  have hex' : (kcalE n).exact = (n : ℚ) / 418.4 := by simp only [kcalE, exact]; field_simp; norm_num
  have hex : (kcalE n).exact = ((5 * n : ℕ) : ℤ) / (2092 : ℕ) := by rw [hex']; push_cast; ring
  rw [← hex']
  have hnq : (n : ℚ) ≤ 1300000 := by exact_mod_cast hn2
  refine halfUp_agrees _ ?_ (θ := 4 * u) (M := 3200) (by norm_num) hex ?_ ?_ ?_ (by norm_num [u])
    (by rwa [hex'])
  · simp only [kcalE, ok]; exact ⟨div_pos (Nat.cast_pos.2 (by omega)) (by norm_num), by norm_num⟩
  · simp only [kcalE, lo, bnd]; norm_num [u]
  · simp only [kcalE, hi, bnd]; norm_num [u]
  · rw [hex']; rw [div_le_iff₀ (by norm_num)]; linarith

def kcalGramsE (n g : ℕ) : E :=
  .div (.mul (.div (.dec ((n : ℚ) / 100)) (.dec (4184 / 1000))) (.dec ((g : ℚ) / 10))) (.num 100)

theorem kj_per_100g_times_grams_rounds_exactly_off_ties (n g : ℕ) (hn : 1 ≤ n) (hg : 1 ≤ g)
    (hcap : ((n * g : ℕ) : ℚ) / 418400 ≤ 3001)
    (hnt : ∀ k : ℤ, ((n * g : ℕ) : ℚ) / 418400 ≠ k + 1 / 2) :
    roundHalfUp (kcalGramsE n g).dbl = roundHalfUp (((n * g : ℕ) : ℚ) / 418400) := by
  have hex' : (kcalGramsE n g).exact = ((n * g : ℕ) : ℚ) / 418400 := by
    simp only [kcalGramsE, exact]; push_cast; field_simp; norm_num
  have hex : (kcalGramsE n g).exact = (((n * g : ℕ) : ℤ) : ℚ) / (418400 : ℕ) := by
    rw [hex']; push_cast; ring
  rw [← hex']
  refine halfUp_agrees _ ?_ (θ := 7 * u) (M := 3001) (by norm_num) hex ?_ ?_ (by rwa [hex'])
    (by norm_num [u]) (by rwa [hex'])
  · simp only [kcalGramsE, ok]
    exact ⟨⟨⟨div_pos (Nat.cast_pos.2 (by omega)) (by norm_num), by norm_num⟩,
      div_pos (Nat.cast_pos.2 (by omega)) (by norm_num)⟩, by norm_num⟩
  · simp only [kcalGramsE, lo, bnd]; norm_num [u]
  · simp only [kcalGramsE, hi, bnd]; norm_num [u]

def peerE (a : ℚ) : E := .div (.mul (.num a) (.dec (45359237 / 100000000))) (.dec (45359237 / 100000000))

theorem the_peer_weight_rounds_exactly_off_ties (a : ℚ) (ha : 0 < a) (ha2 : a ≤ 1000)
    (hfar : ∀ k : ℤ, 1 / 2 ^ 40 ≤ |a - ((k : ℚ) + 1 / 2)|) :
    roundHalfUp (peerE a).dbl = roundHalfUp a := by
  have hex : (peerE a).exact = a := by simp only [peerE, exact]; field_simp
  have h := halfUp_agrees_far (peerE a) (by simp only [peerE, ok]; exact ⟨⟨ha, by norm_num⟩, by norm_num⟩)
    (θ := 5 * u) (by simp only [peerE, lo, bnd]; norm_num [u]) (by simp only [peerE, hi, bnd]; norm_num [u])
    (δ := 1 / 2 ^ 40) (by rw [hex]; unfold u; nlinarith) (by rwa [hex])
  rwa [hex] at h

theorem the_peer_tenths_show_exactly_off_ties (a S : ℚ) (ha : 0 < a) (ha2 : a ≤ 1000)
    (hS : |S - (peerE a).dbl| ≤ u * |(peerE a).dbl|)
    (hfar : ∀ k : ℤ, 1 / 2 ^ 36 ≤ |a * 10 ^ 1 - ((k : ℚ) + 1 / 2)|) :
    roundHalfUp (S * 10 ^ 1) = roundHalfUp (a * 10 ^ 1) := by
  have hex : (peerE a).exact = a := by simp only [peerE, exact]; field_simp
  have hn := near (peerE a) (by simp only [peerE, ok]; exact ⟨⟨ha, by norm_num⟩, by norm_num⟩) (θ := 5 * u)
    (by simp only [peerE, lo, bnd]; norm_num [u]) (by simp only [peerE, hi, bnd]; norm_num [u])
  rw [hex] at hn
  exact shown_agrees 1 hn hS ha ha2 (by norm_num [u]) (by norm_num [u]) hfar

def suggestE (e : ℚ) (s : ℕ) : E :=
  .div (.div (.num e) (.add (.num 1) (.div (.num s) (.num 30)))) (.num 5)

theorem suggest_load_rounds_exactly_off_ties (e : ℚ) (s : ℕ) (he : 0 < e) (he2 : e ≤ 3000)
    (hs : 1 ≤ s) (hfar : ∀ k : ℤ, 1 / 2 ^ 36 ≤ |e * 30 / (30 + s) / 5 - ((k : ℚ) + 1 / 2)|) :
    roundHalfUp (suggestE e s).dbl = roundHalfUp (e * 30 / (30 + s) / 5) := by
  have hex : (suggestE e s).exact = e * 30 / (30 + s) / 5 := by
    simp only [suggestE, exact]; field_simp
  rw [← hex]
  have hs' : (0 : ℚ) < s := by exact_mod_cast hs
  refine halfUp_agrees_far _ (by simp only [suggestE, ok]; exact ⟨⟨he, by norm_num, hs', by norm_num⟩, by norm_num⟩)
    (θ := 6 * u) ?_ ?_ ?_
    (by rwa [hex])
  · simp only [suggestE, lo, bnd]; norm_num [u]
  · simp only [suggestE, hi, bnd]; norm_num [u]
  · rw [hex]
    have : e * 30 / (30 + s) / 5 ≤ 600 := by
      rw [div_div, div_le_iff₀ (by positivity)]; nlinarith
    unfold u; nlinarith

def ratioRound5E (w r : ℕ) : E := .div (.mul (.num w) (.dec ((r : ℚ) / 100))) (.num 5)

theorem a_parent_ratio_rounds_exactly_off_ties (w r : ℕ) (hw : 1 ≤ w) (hw2 : w ≤ 2000) (hr : 1 ≤ r)
    (hr2 : r ≤ 1000) (hnt : ∀ k : ℤ, ((w * r : ℕ) : ℚ) / 500 ≠ k + 1 / 2) :
    roundHalfUp (ratioRound5E w r).dbl = roundHalfUp (((w * r : ℕ) : ℚ) / 500) := by
  have hex' : (ratioRound5E w r).exact = ((w * r : ℕ) : ℚ) / 500 := by
    simp only [ratioRound5E, exact]; push_cast; field_simp; ring
  have hex : (ratioRound5E w r).exact = (((w * r : ℕ) : ℤ) : ℚ) / (500 : ℕ) := by
    rw [hex']; push_cast; ring
  rw [← hex']
  have hwq : (w : ℚ) ≤ 2000 := by exact_mod_cast hw2
  have hrq : (r : ℚ) ≤ 1000 := by exact_mod_cast hr2
  refine halfUp_agrees _ ?_ (θ := 4 * u) (M := 4000) (by norm_num) hex ?_ ?_ ?_ (by norm_num [u])
    (by rwa [hex'])
  · simp only [ratioRound5E, ok]
    exact ⟨⟨Nat.cast_pos.2 (by omega), div_pos (Nat.cast_pos.2 (by omega)) (by norm_num)⟩, by norm_num⟩
  · simp only [ratioRound5E, lo, bnd]; norm_num [u]
  · simp only [ratioRound5E, hi, bnd]; norm_num [u]
  · rw [hex']; push_cast; rw [div_le_iff₀ (by norm_num)]; nlinarith [(Nat.cast_nonneg w : (0 : ℚ) ≤ w)]

theorem five_rm_and_warm_up_round_exactly_off_ties (w r : ℕ) (hw : 1 ≤ w) (hw2 : w ≤ 2000)
    (hr : 1 ≤ r) (hr2 : r ≤ 100) (hnt : ∀ k : ℤ, ((w * r : ℕ) : ℚ) / 500 ≠ k + 1 / 2) :
    roundHalfUp (ratioRound5E w r).dbl = roundHalfUp (((w * r : ℕ) : ℚ) / 500) :=
  a_parent_ratio_rounds_exactly_off_ties w r hw hw2 hr (by omega) hnt

def marginE (w : ℕ) (m : ℚ) : E := .div (.mul (.num w) (.num m)) (.num 5)

theorem a_margin_rounds_exactly_off_ties (w : ℕ) (m : ℚ) (hw : 1 ≤ w) (hw2 : w ≤ 2000) (hm : 0 < m)
    (hm2 : m ≤ 10) (hfar : ∀ k : ℤ, 1 / 2 ^ 38 ≤ |w * m / 5 - ((k : ℚ) + 1 / 2)|) :
    roundHalfUp (marginE w m).dbl = roundHalfUp (w * m / 5) := by
  have hex : (marginE w m).exact = w * m / 5 := by simp only [marginE, exact]
  rw [← hex]
  have hwq : (w : ℚ) ≤ 2000 := by exact_mod_cast hw2
  refine halfUp_agrees_far _ (by simp only [marginE, ok]; exact ⟨⟨Nat.cast_pos.2 (by omega), hm⟩, by norm_num⟩)
    (θ := 3 * u) ?_ ?_ ?_
    (by rwa [hex])
  · simp only [marginE, lo, bnd]; norm_num [u]
  · simp only [marginE, hi, bnd]; norm_num [u]
  · rw [hex]; unfold u; nlinarith [(Nat.cast_nonneg w : (0 : ℚ) ≤ w)]

end Repsilon.Float.Sites
