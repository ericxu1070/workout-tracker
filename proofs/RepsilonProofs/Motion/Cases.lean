import Lean.Data.Json
import RepsilonProofs.Motion.Curves
import RepsilonProofs.Motion.Staggers
import RepsilonProofs.Scroll.PagePhysics
import RepsilonProofs.Motion.Thumb
import RepsilonProofs.Motion.Enclose

namespace Repsilon.Motion.Cases

open Lean (Json toJson)

def exact (q : ℚ) : Json := Json.arr #[toJson q.num, toJson q.den]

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

def pageJson (n : ℕ) : Repsilon.Scroll.Ballistic → Json
  | .page k => Json.arr #[if k ≤ 0 ∨ n ≤ k then "land" else "page", toJson k]
  | b => ballisticJson b

def pageCases : Json :=
  let vps : List ℚ := [360, 412]
  let dprs : List ℚ := [1, 21 / 8, 3]
  let vs : List ℚ := [-3000, -50, -7, -1, 0, 1, 7, 50, 3000]
  Json.mkObj [("ballistic", Json.arr (vps.toArray.flatMap fun vp => ([0, 1, 2, 4] : List ℕ).toArray.flatMap
    fun (n : ℕ) => let m : ℚ := n * vp
      let pxs : List ℚ := [-40, 0, 1 / 2, vp / 4, vp / 2 - 1, vp / 2, vp / 2 + 1, vp, 3 * vp / 2, m - 1, m, m + 30]
      pxs.toArray.flatMap fun px => vs.toArray.flatMap fun v => dprs.toArray.map fun dpr =>
        Json.arr #[exact vp, toJson n, exact px, exact v, exact dpr,
          pageJson n (Repsilon.Scroll.springPages vp px v (20 / dpr) m)]))]

def thumbCases : Json :=
  let dts : List ℚ := [1 / 144, 1 / 120, 1 / 60, 1 / 30, 1 / 20]
  Json.mkObj [
    ("step", Json.arr (thumbSprings.toArray.flatMap fun (k, d, c) => dts.toArray.flatMap fun dt =>
      ([0, 3 / 10, 2] : List ℚ).toArray.flatMap fun x => ([-5, 0, 7] : List ℚ).toArray.flatMap fun v =>
        ([0, 1, 3] : List ℚ).toArray.map fun target =>
          let (nx, nv) := springStep k c target dt x v
          Json.arr #[exact k, exact d, exact dt, exact x, exact v, exact target, near nx, near nv])),
    ("rest", Json.arr (thumbSprings.toArray.flatMap fun (k, d, c) => dts.toArray.flatMap fun dt =>
      ([(0, 1), (2, 0), (0, 4)] : List (ℚ × ℚ)).toArray.map fun (x, target) =>
        Json.arr #[exact k, exact d, exact dt, exact x, exact target,
          ((framesToRest k c target dt 400 (x, 0) 0).map toJson).getD Json.null]))]

def below (q : ℚ) : Json := Json.arr #[toJson ⌊q * 2 ^ 40⌋, toJson ((2 : ℕ) ^ 40)]
def above (q : ℚ) : Json := Json.arr #[toJson ⌈q * 2 ^ 40⌉, toJson ((2 : ℕ) ^ 40)]

def springCases : Json :=
  let runs : List (ℚ × ℚ × ℚ) := [(0, 1, 0), (1, 0, 0), (0, 1, 4), (3 / 10, 0, -3), (300, 360, -1500)]
  let times : List ℚ := ((List.range 121).map fun (k : ℕ) => (k : ℚ) / 120) ++ [3 / 2, 2, 3]
  Json.mkObj [("x", Json.arr (springs.toArray.flatMap fun (name, s) => runs.toArray.flatMap
    fun (start, stop, v) => times.toArray.map fun t =>
      let (bx, bdx) := s.roots.box (start - stop) v t
      let (fx, fdx) := s.roots.floatSlack (start - stop) v stop
      Json.arr #[toJson name, exact start, exact stop, exact v, exact t, below (stop + bx.lo),
        above (stop + bx.hi), below bdx.lo, above bdx.hi, above fx, above fdx]))]

def settleCases : Json :=
  let downs : List ℚ := [0, 1 / 20, 1 / 10, 3 / 10, 1 / 2]
  let speeds : List ℚ := [-6, -3, -2, -1, -1 / 2, -1 / 10, 0, 1, 3]
  Json.mkObj [("sheet", Json.arr (downs.toArray.flatMap fun d =>
    (speeds ++ [-21 * d, -19 * d]).toArray.map fun v =>
    Json.arr #[exact d, exact v, toJson (decide (v < -20 * d))]))]

end Repsilon.Motion.Cases
