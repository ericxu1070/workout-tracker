import Mathlib.Analysis.SpecialFunctions.Trigonometric.Basic
import Mathlib.Tactic

namespace Repsilon.Motion

inductive Roots where
  | over (r₁ r₂ : ℚ)
  | critical (r : ℚ)
  | under (w r : ℚ)

structure FlutterSpring where
  mass : ℚ
  stiffness : ℚ
  ratio : ℚ
  damping : ℚ
  cmk : ℚ
  roots : Roots

def highlight : FlutterSpring := ⟨1, 800, 1, 124395540479019 / 2199023255552, 1 / 2199023255552,
  .over (-3980657342781741 / 140737488355328) (-3980657247875475 / 140737488355328)⟩
def follow : FlutterSpring := ⟨1, 1600, 7 / 10, 56, -3264,
  .under (4020266801209831 / 140737488355328) (-28)⟩
def lift : FlutterSpring := ⟨1, 400, 1, 40, 0, .critical (-20)⟩
def swell : FlutterSpring := ⟨1, 200, 1, 124395540479019 / 4398046511104, 1 / 8796093022208,
  .over (-3980657342781741 / 281474976710656) (-3980657247875475 / 281474976710656)⟩
def appear : FlutterSpring := ⟨1, 1500, 1, 681342435734057 / 8796093022208, 0,
  .critical (-681342435734057 / 17592186044416)⟩
def zoom : FlutterSpring := ⟨1, 300, 1, 4875289607221227 / 140737488355328, 1 / 4398046511104,
  .over (-4875289674330091 / 281474976710656) (-4875289540112363 / 281474976710656)⟩
def pages : FlutterSpring := ⟨1, 1500, 9 / 10, 4905665537285211 / 70368744177664,
  -1253443255664639 / 1099511627776,
  .under (4751844517296975 / 281474976710656) (-4905665537285211 / 140737488355328)⟩
def land : FlutterSpring := ⟨1, 500, 6 / 10, 1888191545670591 / 70368744177664, -1280,
  .under (629397181890197 / 35184372088832) (-1888191545670591 / 140737488355328)⟩
def sheetSettle : FlutterSpring := ⟨1, 400, 1, 40, 0, .critical (-20)⟩
def magnify : FlutterSpring := ⟨1, 520, 78 / 100, 2503260639561569 / 70368744177664,
  -1791166014298259 / 2199023255552,
  .under (8033278082851277 / 562949953421312) (-2503260639561569 / 140737488355328)⟩
def bloom : FlutterSpring := ⟨1, 400, 62 / 100, 6980579422424269 / 281474976710656,
  -8663799783153991 / 8796093022208,
  .under (8833831046043941 / 562949953421312) (-6980579422424269 / 562949953421312)⟩
def collapse : FlutterSpring := ⟨1, 700, 1, 1861781971660233 / 35184372088832, 0,
  .critical (-1861781971660233 / 70368744177664)⟩
def swipe : FlutterSpring := ⟨1, 400, 1, 40, 0, .critical (-20)⟩
def scrollDefault : FlutterSpring := ⟨1 / 2, 100, 11 / 10, 4378723024861469 / 281474976710656,
  1477743627730945 / 35184372088832,
  .over (-3101444681006811 / 140737488355328) (-5109113375418631 / 562949953421312)⟩

def springs : List (String × FlutterSpring) :=
  [("highlight", highlight), ("follow", follow), ("lift", lift), ("swell", swell),
    ("appear", appear), ("zoom", zoom), ("pages", pages), ("land", land),
    ("sheetSettle", sheetSettle), ("magnify", magnify), ("bloom", bloom),
    ("collapse", collapse), ("swipe", swipe), ("scrollDefault", scrollDefault)]

/-- Flutter's `_SpringSolution` coefficients for a start `d` from the end and a velocity `v`. -/
def Roots.coeffs : Roots → ℚ → ℚ → ℚ × ℚ
  | .over r₁ r₂, d, v => (d - (v - r₁ * d) / (r₂ - r₁), (v - r₁ * d) / (r₂ - r₁))
  | .critical r, d, v => (d, v - r * d)
  | .under w r, d, v => (d, (v - r * d) / w)

noncomputable section

open Real

/-- Flutter's `_SpringSolution.x` and `.dx`, evaluated exactly over the reals. -/
def Roots.solution (s : Roots) (d v : ℚ) (t : ℝ) : ℝ × ℝ :=
  let (c₁, c₂) := s.coeffs d v
  match s with
  | .over r₁ r₂ =>
    (c₁ * exp (r₁ * t) + c₂ * exp (r₂ * t), c₁ * r₁ * exp (r₁ * t) + c₂ * r₂ * exp (r₂ * t))
  | .critical r =>
    ((c₁ + c₂ * t) * exp (r * t), r * (c₁ + c₂ * t) * exp (r * t) + c₂ * exp (r * t))
  | .under w r =>
    (exp (r * t) * (c₁ * cos (w * t) + c₂ * sin (w * t)),
      exp (r * t) * (c₂ * w * cos (w * t) - c₁ * w * sin (w * t)) +
        r * exp (r * t) * (c₂ * sin (w * t) + c₁ * cos (w * t)))

/-- `SpringSimulation(spring, start, end, v).x(t)`. -/
def FlutterSpring.x (s : FlutterSpring) (start stop v : ℚ) (t : ℝ) : ℝ :=
  stop + (s.roots.solution (start - stop) v t).1

/-- `SpringSimulation(spring, start, end, v).dx(t)`. -/
def FlutterSpring.dx (s : FlutterSpring) (start stop v : ℚ) (t : ℝ) : ℝ :=
  (s.roots.solution (start - stop) v t).2

/-- `SpringSimulation.isDone` under a tolerance of `tolX` in distance and `tolV` in velocity. -/
def FlutterSpring.isDone (s : FlutterSpring) (tolX tolV start stop v : ℚ) (t : ℝ) : Prop :=
  |(s.roots.solution (start - stop) v t).1| < tolX ∧ |(s.roots.solution (start - stop) v t).2| < tolV

end

end Repsilon.Motion
