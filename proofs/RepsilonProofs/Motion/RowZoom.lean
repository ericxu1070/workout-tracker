import Std

namespace Repsilon.Motion.RowZoom

def fadeEnd : Rat := 3 / 10
def dim : Rat := 1 / 5
def inset : Rat := 3 / 40
def titleStart : Rat := 4 / 10

def edge (row whole p : Rat) := row + (whole - row) * p
def alpha (p : Rat) := min 1 (max 0 (p / fadeEnd))

theorem on_the_row (row whole : Rat) : edge row whole 0 = row := by
  unfold edge
  grind

theorem full_screen (row whole : Rat) : edge row whole 1 = whole := by
  unfold edge
  grind

theorem follows_the_finger (row whole swipe : Rat) :
    edge row whole (1 - swipe) = edge whole row swipe := by
  unfold edge
  grind

theorem fully_visible (p : Rat) (h : fadeEnd ≤ p) : alpha p = 1 := by
  unfold alpha fadeEnd at *
  grind

theorem dim_at_most (p : Rat) (lo : 0 ≤ p) (hi : p ≤ 1) :
    0 ≤ dim * p ∧ dim * p ≤ dim := by
  unfold dim
  grind

theorem title_hidden_while_fading (p : Rat) (h : p ≤ fadeEnd) : alpha (p - titleStart) = 0 := by
  unfold alpha fadeEnd titleStart at *
  grind

theorem fallback_width : 1 - 2 * inset = 85 / 100 := by
  unfold inset
  grind

end Repsilon.Motion.RowZoom
