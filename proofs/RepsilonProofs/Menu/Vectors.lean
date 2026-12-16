import RepsilonProofs.Menu.Machine

open Lean (Json toJson)

namespace Repsilon.Menu

def Target.json : Target → Json
  | .plus => Json.arr #["plus"]
  | .off => Json.arr #["off"]
  | .on i => Json.arr #["on", toJson i]
  | .near i => Json.arr #["near", toJson i]

def Event.json : Event → Json
  | .plus => Json.arr #["plus"]
  | .hold => Json.arr #["hold"]
  | .down t => Json.arr #["down", t.json]
  | .move t => Json.arr #["move", t.json]
  | .up => Json.arr #["up"]
  | .wait => Json.arr #["wait"]

def Haptic.name : Haptic → String
  | .tap => "tap"
  | .tick => "tick"

def targets : List Target :=
  [.plus, .off] ++ (List.range count).map .on ++ (List.range count).map .near ++
    [.on 2, .near 2, .on 5, .on 6, .on 7, .near 5, .on 3]

def downs : List Target := .off :: (List.range count).map .on ++ [.on 2, .on 5, .on 6, .on 7]

def legal (m : Track) : List Event :=
  match m.finger with
  | .none => if m.isOpen then .plus :: .wait :: downs.map .down else [.plus, .hold, .wait]
  | .press p => [.up, .up, .up, .up, .up, .up] ++ (targets.filter (· ≠ p)).map .move
  | _ => [.up, .up, .up, .up, .wait, .wait] ++ (targets.filter (· ≠ m.pos)).map .move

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
  (true, [.hold, .move .off, .move (.on 3), .up])]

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

def menuVectors : List (String × Json) := [("menu", machineVectors)]

end Repsilon.Menu
