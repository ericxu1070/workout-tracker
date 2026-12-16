import Lean.Data.Json
import RepsilonProofs.Motion.Curves
import RepsilonProofs.Motion.Staggers
import RepsilonProofs.Scroll.PagePhysics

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

open Repsilon.Scroll in
def ballisticJson : Ballistic → Json
  | .rest => Json.arr #["rest", Json.null]
  | .page k => Json.arr #["page", toJson k]
  | .edge e => Json.arr #["edge", exact e]
  | .fling => Json.arr #["fling", Json.null]

def pageCases : Json :=
  let vps : List ℚ := [360, 412]
  let dprs : List ℚ := [1, 21 / 8, 3]
  let vs : List ℚ := [-3000, -50, -7, -1, 0, 1, 7, 50, 3000]
  Json.mkObj [("ballistic", Json.arr (vps.toArray.flatMap fun vp => ([0, 1, 2, 4] : List ℕ).toArray.flatMap
    fun (n : ℕ) => let m : ℚ := n * vp
      let pxs : List ℚ := [-40, 0, 1 / 2, vp / 4, vp / 2 - 1, vp / 2, vp / 2 + 1, vp, 3 * vp / 2, m - 1, m, m + 30]
      pxs.toArray.flatMap fun px => vs.toArray.flatMap fun v => dprs.toArray.map fun dpr =>
        Json.arr #[exact vp, toJson n, exact px, exact v, exact dpr,
          ballisticJson (Repsilon.Scroll.springPages vp px v (20 / dpr) m)]))]

end Repsilon.Motion.Cases
