namespace Repsilon.Design

def space : List Nat := [4, 8, 12, 16, 20, 24, 32, 48]
def radii : List Nat := [3, 6, 10, 14, 20]
def typeLadder : List (Nat × Nat × Nat) := [(34, 700, 40), (28, 700, 34), (22, 700, 28), (20, 600, 25), (17, 600, 22), (17, 400, 22), (15, 400, 20), (13, 400, 18), (12, 400, 16)]
def displayType : Nat × Nat × Nat := (64, 600, 72)
def tabLabelType : Nat × Nat × Nat := (10, 400, 12)
def tapTarget : Nat := 44
def controlHeights : List Nat := [44, 52, 52, 44, 44]

theorem space_on_the_4_grid : space.all (· % 4 == 0) = true := by decide

theorem space_rises : space.Pairwise (· < ·) := by decide

theorem radii_rise : radii.Pairwise (· < ·) := by decide

theorem type_sizes_fall_down_the_ladder : (typeLadder.map (·.1)).Pairwise (· ≥ ·) := by decide

theorem type_weights_are_400_600_700 :
    ((displayType :: tabLabelType :: typeLadder).map (·.2.1)).all (· ∈ [400, 600, 700]) = true := by
  decide

theorem lines_clear_their_size :
    (displayType :: tabLabelType :: typeLadder).all (fun t => t.1 < t.2.2) = true := by decide

theorem display_and_tab_label_bound_the_ladder :
    (typeLadder.map (·.1)).all (fun s => tabLabelType.1 < s ∧ s < displayType.1) = true := by decide

theorem controls_reach_the_tap_target : controlHeights.all (tapTarget ≤ ·) = true := by decide

end Repsilon.Design
