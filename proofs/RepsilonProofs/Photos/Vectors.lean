import RepsilonProofs.Photos.Model

open Lean (Json toJson)

namespace Repsilon.Photos

def lcg (s : ℕ) : ℕ := (s * 1103515245 + 12345) % 2147483648

def Ev.json : Ev → Json
  | .pick s => Json.arr #["pick", toJson s]
  | .shutter => Json.arr #["shutter"]
  | .second => Json.arr #["second"]

def evs : List Ev := (selfTimers.map .pick) ++ [.shutter, .shutter, .second, .second, .second, .second]

def walk {σ ε : Type} [Inhabited ε] (legal : σ → List ε) (step : σ → ε → σ) (s₀ : σ)
    (seed len : ℕ) : List ε := Id.run do
  let mut s := s₀
  let mut r := seed
  let mut es : List ε := []
  for _ in List.range len do
    r := lcg r
    let opts := legal s
    let e := opts.getD ((r / 65536) % opts.length) default
    es := es ++ [e]
    s := step s e
  return es

instance : Inhabited Ev := ⟨.second⟩

def camCase (es : List Ev) : Json := Id.run do
  let mut c : Cam := {}
  let mut shots := 0
  let mut after : Array Json := #[]
  for e in es do
    let r := c.step e
    c := r.1
    shots := shots + r.2
    after := after.push (Json.mkObj [("chip", toJson (chip c.timer)),
      ("count", (c.count.map toJson).getD Json.null), ("shots", toJson shots)])
  return Json.mkObj [("events", Json.arr (es.toArray.map Ev.json)), ("after", Json.arr after)]

def camVectors : Json :=
  let named : List (List Ev) := [
    [.shutter],
    [.pick 5, .shutter, .second, .second, .second, .second, .second],
    [.pick 10, .shutter, .second, .second, .second, .second, .shutter, .second],
    [.pick 3, .shutter, .second, .pick 5, .second, .shutter, .second],
    [.pick 3, .shutter, .second, .second, .second, .pick 0, .shutter]]
  let walks := (List.range 120).map fun n =>
    walk (fun _ => evs) (fun c e => (c.step e).1) ({} : Cam) (n * 7919 + 3) (2 + n % 14)
  Json.mkObj [
    ("timers", toJson selfTimers),
    ("items", toJson (selfTimers.map item)),
    ("cases", Json.arr ((named ++ walks).toArray.map camCase))]

def slotVectors : Json :=
  Json.arr (stops.toArray.map fun k =>
    Json.mkObj [("stop", toJson k), ("ms", toJson (slotMs k)), ("label", toJson (seconds (slotMs k)))])

def str (s : List Char) : String := String.ofList s

def pool : List String := ["Body", "body", " BODY ", "Biceps", "biceps ", "Back", "Legs", "", "  ",
  "Front", "front", "Side", "Bödy"]

def nameVectors : Json := Id.run do
  let albums : List (List (ℕ × List Char)) :=
    [[(1, "Body".toList)], [(1, "Body".toList), (2, "Biceps".toList)],
      [(1, "Body".toList), (3, "Back".toList), (2, "Legs".toList)]]
  let mut cs : Array Json := #[]
  for a in albums do
    for id in (none :: a.map fun c => some c.1) do
      for n in pool do
        cs := cs.push (Json.mkObj [("album", Json.arr (a.toArray.map fun c =>
            Json.arr #[toJson c.1, toJson (str c.2)])),
          ("id", (id.map toJson).getD Json.null), ("name", toJson n),
          ("taken", toJson (taken a id n.toList)), ("save", toJson (canSave a id n.toList))])
  return Json.arr cs

instance : Inhabited Op := ⟨.create "Back".toList⟩

def legalOps (a : Album) : List Op :=
  ["Back", " Legs ", "Front", "Side"].map (fun n => .create n.toList) ++
    a.cats.map (fun c => .delete c.1) ++
    a.cats.map (fun c => .delete c.1) ++
    ((List.range a.cats.length).flatMap fun s => (List.range a.cats.length).map fun d => .move s d) ++
    a.cats.map (fun c => .rename c.1 (c.2 ++ " 2".toList))

def Op.json : Op → Json
  | .create n => Json.arr #["create", toJson (str n)]
  | .delete id => Json.arr #["delete", toJson id]
  | .move s d => Json.arr #["move", toJson s, toJson d]
  | .rename id n => Json.arr #["rename", toJson id, toJson (str n)]

def albumVectors : Json :=
  let cases := (List.range 80).map fun n =>
    walk legalOps Album.step ({} : Album) (n * 104729 + 11) (2 + n % 10)
  Json.arr (cases.toArray.map fun ops =>
    let after := (ops.foldl (fun (p : Album × Array Json) o =>
      let b := p.1.step o
      (b, p.2.push (Json.arr (b.cats.toArray.map fun c => Json.arr #[toJson c.1, toJson (str c.2)]))))
      (({} : Album), #[])).2
    Json.mkObj [("ops", Json.arr (ops.toArray.map Op.json)), ("after", Json.arr after)])

def photosVectors : List (String × Json) := [
  ("photos", Json.mkObj [
    ("ghostOpacity", toJson (ghostOpacity.num, ghostOpacity.den)),
    ("outlineOpacity", toJson (outlineOpacity.num, outlineOpacity.den)),
    ("nameMax", toJson nameMax),
    ("timer", camVectors),
    ("slots", slotVectors),
    ("names", nameVectors),
    ("albums", albumVectors)])]

end Repsilon.Photos
