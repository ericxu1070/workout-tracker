import RepsilonProofs.Menu.Machine
import RepsilonProofs.Menu.Catch
import RepsilonProofs.Menu.Egg

open Lean (Json toJson)

namespace Repsilon.Menu

def Target.json : Target → Json
  | .plus => Json.arr #["plus"]
  | .off => Json.arr #["off"]
  | .on i => Json.arr #["on", toJson i]
  | .near i => Json.arr #["near", toJson i]
  | .nudged i => Json.arr #["nudged", toJson i]

def Event.json : Event → Json
  | .plus => Json.arr #["plus"]
  | .hold => Json.arr #["hold"]
  | .down t => Json.arr #["down", t.json]
  | .move t => Json.arr #["move", t.json]
  | .up => Json.arr #["up"]
  | .liftAt t => Json.arr #["liftAt", t.json]
  | .wait => Json.arr #["wait"]

def Haptic.name : Haptic → String
  | .tap => "tap"
  | .tick => "tick"
  | .release => "release"

def targets : List Target :=
  [.plus, .off] ++ (List.range count).map .on ++ (List.range count).map .near ++
    [.on 2, .near 2, .on 5, .on 6, .on 7, .near 5, .on 3]

def downs : List Target := .off :: (List.range count).map .on ++ [.on 2, .on 5, .on 6, .on 7]

def nudges : Target → List Event
  | .on i => [.move (.nudged i), .move (.nudged i), .move (.nudged i)]
  | _ => []

def legal (m : Track) : List Event :=
  match m.finger with
  | .none => if m.isOpen then .plus :: .wait :: downs.map .down else [.plus, .hold, .wait]
  | .press p => [.up, .up, .up, .up, .up, .up] ++ nudges p ++ (targets.filter (· ≠ p)).map .move
  | .nudge p => [.up, .up, .up, .up, .wait, .wait] ++ (nudges p ++ [Event.move p, .move p]).filter (· ≠ Event.move m.pos) ++
    (targets.filter (· ≠ m.pos)).map .move ++
    ((targets.filter (· ≠ m.pos)).take 9).map .liftAt
  | _ => [.up, .up, .up, .up, .wait, .wait] ++ (targets.filter (· ≠ m.pos)).map .move ++
    ((targets.filter (· ≠ m.pos)).take 9).map .liftAt

def lcg (s : ℕ) : ℕ := (s * 1103515245 + 12345) % 2147483648

def walk (still : Bool) (seed len : ℕ) : List Event := Id.run do
  let mut m : Track := { still }
  let mut s := seed
  let mut es : List Event := []
  for _ in List.range len do
    s := lcg s
    let opts := legal m
    let e := opts.getD ((s / 65536) % opts.length) .wait
    es := es ++ [e]
    m := (m.step e).1
  return es

def named : List (Bool × List Event) := [
  (false, [.plus, .wait, .plus]),
  (false, [.plus, .wait, .plus, .wait, .plus, .wait, .down (.on 2), .up, .down (.on 5), .up]),
  (false, [.hold, .move (.on 2), .wait, .move (.on 5), .move .off, .up]),
  (true, [.hold, .move .off, .move (.on 3), .up]),
  (false, [.hold, .move (.on 2), .wait, .move .off, .move (.on 2), .wait, .up]),
  (true, [.hold, .move (.on 2), .wait, .move .off, .move (.on 2), .wait, .up]),
  (false, [.plus, .wait, .down .off, .move (.on 3), .up]),
  (false, [.hold, .move (.on 3), .move (.near 3), .up]),
  (false, [.hold, .move (.near 3), .up]),
  (false, [.hold, .move .off, .liftAt (.on 3)]),
  (false, [.hold, .move (.on 2), .wait, .liftAt (.on 6)]),
  (false, [.plus, .wait, .down (.on 1), .move (.nudged 1), .up]),
  (false, [.plus, .wait, .down (.on 2), .move (.nudged 2), .move (.on 2), .up]),
  (false, [.plus, .wait, .plus, .wait, .down (.on 2), .up, .down (.on 6), .move (.nudged 6), .up]),
  (true, [.plus, .wait, .down (.on 4), .move (.nudged 4), .move .off, .move (.on 0), .up]),
  (false, [.plus, .wait, .down (.on 3), .move (.nudged 3), .liftAt (.on 3)])]

def menuCases : List (Bool × List Event) :=
  named ++ ((List.range 360).map fun n => (false, walk false (n * 7919 + 1) (3 + n % 9))) ++
    ((List.range 90).map fun n => (true, walk true (n * 104729 + 5) (3 + n % 9)))

def machineVectors : Json := Json.mkObj [("cases", Json.arr (menuCases.toArray.map fun (still, es) =>
  let steps := (es.foldl (fun (acc : Run × List (Bool × Bool)) e =>
    let r := acc.1.step e
    (r, acc.2 ++ [(r.menu.isOpen, r.menu.sub)])) (⟨{ still }, [], []⟩, []))
  Json.mkObj [
    ("still", toJson still),
    ("events", Json.arr (es.toArray.map Event.json)),
    ("open", Json.arr (steps.2.toArray.map fun p => toJson p.1)),
    ("sub", Json.arr (steps.2.toArray.map fun p => toJson p.2)),
    ("haptics", Json.arr (steps.1.haptics.toArray.map fun h => toJson h.name)),
    ("picks", toJson steps.1.picks)]))]

def layouts : List (List Spot) := [
  [⟨35, 640, 45, true⟩, ⟨95, 575, 45, true⟩, ⟨180, 545, 45, true⟩, ⟨265, 575, 45, true⟩,
    ⟨325, 640, 45, true⟩, ⟨92, 481, 40, true⟩, ⟨180, 447, 40, true⟩, ⟨268, 481, 40, true⟩],
  [⟨100, 300, 45, true⟩, ⟨160, 300, 45, true⟩, ⟨220, 300, 45, true⟩, ⟨280, 300, 45, true⟩,
    ⟨340, 300, 45, true⟩, ⟨130, 240, 40, true⟩, ⟨190, 240, 40, true⟩, ⟨250, 240, 40, true⟩]]

def shownAs (bloomed : Bool) (ss : List Spot) : List Spot :=
  (List.range ss.length).zip ss |>.map fun (i, s) => { s with shown := i < arcCount || bloomed }

def probes (ss : List Spot) : List (ℤ × ℤ) :=
  (ss.flatMap fun s =>
    let ds : List ℤ := [0, s.edge - 1, s.edge, s.edge + 1, s.edge + 11, s.edge + 12, s.edge + 13]
    let axes : List (ℤ × ℤ) := [(1, 0), (-1, 0), (0, 1), (0, -1)]
    let tri : List (ℤ × ℤ) := if s.edge = 45 then [(27, 36), (-27, 36), (27, -36), (-36, -27)]
      else [(24, 32), (-24, -32), (20, 48), (-48, 20)]
    (axes.flatMap fun (ax, ay) => ds.map fun d => (s.x + ax * d, s.y + ay * d)) ++
      tri.map fun (tx, ty) => (s.x + tx, s.y + ty)) ++
  ((ss.zip ss.tail).map fun (a, b) => ((a.x + b.x) / 2, (a.y + b.y) / 2))

def catchVectors : Json := Id.run do
  let mut cs : Array Json := #[]
  for (n, ss) in (List.range layouts.length).zip layouts do
    for bloomed in [false, true] do
      let sh := shownAs bloomed ss
      for held in (none :: (List.range count).map some) do
        for (x, y) in probes ss do
          let c := caughtBy sh held x y
          cs := cs.push (Json.arr #[toJson n, toJson bloomed, toJson ((held.map (Int.ofNat)).getD (-1)),
            toJson x, toJson y, toJson ((c.map Int.ofNat).getD (-1))])
  return Json.mkObj [
    ("layouts", Json.arr (layouts.toArray.map fun ss => Json.arr (ss.toArray.map fun s =>
      Json.arr #[toJson s.x, toJson s.y, toJson s.edge]))),
    ("cases", Json.arr cs)]

def q (x : ℚ) : Json := Json.arr #[toJson x.num, toJson x.den]

def dirs : List (ℚ × ℚ) := [(1, 0), (0, 1), (-1, 0), (0, -1), (3/5, 4/5), (-3/5, 4/5), (3/5, -4/5),
  (-4/5, -3/5), (5/13, 12/13), (-12/13, 5/13)]

def eggVectors : Json := Json.arr <| Array.mk <| Id.run do
  let mut out : List Json := []
  for r in ([29, 24] : List ℚ) do
    for below in ([0, 3, 25/2, 40] : List ℚ) do
      for m in ([1, 6/5, 29/20, 9/10] : List ℚ) do
        for (dx, dy) in dirs do
          for l in ([0, 3, 6, 12, 15/2, 20, 40] : List ℚ) do
            let e := egg r below m dx dy l
            let g := e.glyph m l
            out := out ++ [Json.arr #[q r, q below, q m, q dx, q dy, q l,
              q e.aty, q e.back, q e.front, q e.b, q g.1, q g.2, q e.supportSq]]
  return out

def margins (r below m dx dy : ℚ) (f : Option (ℚ × ℚ)) (l : ℚ) : List ℚ :=
  let e := egg r below m dx dy l
  let c := below + r - e.aty
  [c, e.supportSq - c ^ 2] ++ match f with
    | none => []
    | some (fx, fy) => [min 1 ((egg r below m dx dy 0).clear (clearGap : ℚ) fx fy) - e.clear (clearGap : ℚ) fx fy,
        e.clear 0 fx fy - 1]

def tried (fits : ℚ → Bool) (len : ℚ) : List ℚ :=
  if fits len then [len] else
    len :: (List.range 12).map fun n => (((step fits)^[n] (0, len)).1 + ((step fits)^[n] (0, len)).2) / 2

def mostVectors : Json := Json.arr <| Array.mk <| Id.run do
  let mut out : List Json := []
  for r in ([29, 24] : List ℚ) do
    for below in ([0, 3, 40] : List ℚ) do
      for m in ([1, 6/5, 29/20] : List ℚ) do
        for (dx, dy) in [(1, 0), (0, 1), (0, -1), (3/5, 4/5), (-4/5, -3/5), (5/13, 12/13)] do
          for len in ([12, 5/2] : List ℚ) do
            for f in (none :: (([30, 40, 45, 50, 60, 80] : List ℚ).flatMap fun d =>
                [some (dx * d, dy * d), some (dx * d - dy * 5, dy * d + dx * 5)]) ++
                ([20, 25] : List ℚ).flatMap fun d => ([-30, -20, 20, 30] : List ℚ).map fun p =>
                  some (dx * d - dy * p, dy * d + dx * p)) do
              let fits := mostFits r below m dx dy f
              let ms := (tried fits len).flatMap (margins r below m dx dy f)
              if ms.all fun x => 1 / 1000000000 < |x| then
                out := out ++ [Json.arr #[q r, q below, q m, q dx, q dy, q len,
                  match f with | none => Json.null | some (fx, fy) => Json.arr #[q fx, q fy],
                  q (most r below m dx dy len f)]]
  return out

def boxJson (b : Box ℚ) : Json := Json.arr #[q b.l, q b.t, q b.r, q b.b]

def roomVectors : Json := Json.arr <| Array.mk <| Id.run do
  let mut out : List Json := []
  let mut s := 17
  for n in List.range 1500 do
    let pick := fun (s : ℕ) (k : ℕ) => (s / 65536) % k
    s := lcg s
    let cl : ℚ := (pick s 200 : ℕ)
    s := lcg s
    let ct : ℚ := 300 + (pick s 200 : ℕ)
    s := lcg s
    let c : Box ℚ := ⟨cl, ct, cl + 20 + (pick s 60 : ℕ), ct + 14 + (pick s 3 : ℕ) * 7⟩
    s := lcg s
    let line : ℚ := c.b - 10 + (pick s 80 : ℕ)
    let mut others : List (Box ℚ) := []
    s := lcg s
    for _ in List.range (pick s 6) do
      s := lcg s
      let kind := pick s 4
      s := lcg s
      let ol : ℚ := match kind with
        | 0 => c.r + 4
        | 1 => c.l - 30
        | _ => c.l - 60 + (pick s 140 : ℕ)
      s := lcg s
      let ot : ℚ := match kind with
        | 1 => c.b + 4
        | _ => c.t - 20 + (pick s 90 : ℕ)
      s := lcg s
      let ob : ℚ := if n % 7 = 0 then c.b else ot + 10 + (pick s 50 : ℕ)
      others := others ++ [⟨ol, ot, ol + 26, ob⟩]
    out := out ++ [Json.arr #[boxJson c, q line, Json.arr (others.toArray.map boxJson),
      q (room c line others)]]
  return out

def menuVectors : List (String × Json) := [("menu", machineVectors),
  ("menu_geometry", Json.mkObj [("catch", catchVectors), ("egg", eggVectors), ("most", mostVectors),
    ("room", roomVectors)])]

end Repsilon.Menu
