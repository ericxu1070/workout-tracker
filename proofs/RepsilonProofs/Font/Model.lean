import Mathlib.Tactic

namespace Repsilon.Font

structure Style where
  name : String
  size : ℚ
  wt : ℕ
  em : ℚ
  tnum : Bool
deriving Inhabited

structure Item where
  site : String
  kind : String
  text : String
  style : String
  wt : ℕ
  scale : ℚ
  m : ℚ
  c : ℚ

end Repsilon.Font
