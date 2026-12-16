import Lean.Data.Json
import RepsilonProofs.Motion.Curves
import RepsilonProofs.Motion.Staggers

namespace Repsilon.Motion.Cases

open Lean (Json toJson)

def exact (q : ℚ) : Json := Json.arr #[toJson q.num, toJson q.den]

/-- `q` to the nearest 2⁻⁵⁰, as a numerator over 2⁵⁰, so a double reads it to within 2⁻⁵⁰. -/
def near (q : ℚ) : Json := Json.arr #[toJson ⌊q * 2 ^ 50 + 1 / 2⌋, toJson ((2 : ℕ) ^ 50)]

def curveCases : Json :=
  Json.mkObj [("transform", Json.arr ((curves.toArray.flatMap fun (name, k) =>
    (List.range 257).toArray.map fun (i : ℕ) =>
      let t : ℚ := (i : ℚ) / 256
      Json.arr #[toJson name, exact t, near (k.transform t)])))]

end Repsilon.Motion.Cases
