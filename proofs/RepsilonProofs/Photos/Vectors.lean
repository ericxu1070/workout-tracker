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
  Json.arr (speeds.toArray.flatMap fun (name, loop) =>
    ([1, 2, 3, 7, 10, 13, 23, 60, 67, 200, 999].toArray.map fun n =>
      Json.mkObj [("speed", toJson name), ("loop", toJson loop), ("count", toJson n),
        ("ms", toJson (slotMs loop n)), ("label", toJson (seconds (slotMs loop n)))]))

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

inductive PEv where
  | add (g : Option ℕ) | choose (g : ℕ) | clear (g : ℕ)
deriving DecidableEq, Repr

instance : Inhabited PEv := ⟨.add none⟩

structure Shelf where
  shots : List (ℕ × Option ℕ) := []
  chosen : List ℕ := []

def Shelf.step (s : Shelf) : PEv → Shelf
  | .add g => { s with shots := s.shots ++ [(s.shots.length, g)] }
  | .choose g => { s with chosen := if g ∈ s.chosen then s.chosen else s.chosen ++ [g] }
  | .clear g => { s with chosen := s.chosen.erase g }

def PEv.json : PEv → Json
  | .add g => Json.arr #["add", (g.map toJson).getD Json.null]
  | .choose g => Json.arr #["choose", toJson g]
  | .clear g => Json.arr #["clear", toJson g]

def groupIds : List ℕ := [1, 2]

def pevs : List PEv :=
  [.add none, .add none, .add (some 1), .add (some 2), .choose 1, .choose 2, .clear 1, .clear 2]

def shelfAfter (s : Shelf) : Json :=
  Json.mkObj [
    ("guide", Json.arr (((none :: groupIds.map some).map fun g =>
      ((guideIn s.shots g).map toJson).getD Json.null).toArray)),
    ("thumb", Json.arr ((groupIds.map fun g =>
      ((thumb (if g ∈ s.chosen then some "chosen" else none)
        (((s.shots.filter (·.2 == some g)).map (·.1)).map fun k => s!"{k}")).map toJson).getD
        Json.null).toArray))]

def shelfVectors : Json :=
  let named : List (List PEv) := [
    [.add none, .add (some 1), .add none],
    [.add (some 1), .choose 1, .add (some 1), .clear 1],
    [.choose 2, .add none, .add (some 2), .choose 2, .clear 2]]
  let walks := (List.range 60).map fun n =>
    walk (fun _ => pevs) Shelf.step ({} : Shelf) (n * 6151 + 5) (2 + n % 12)
  Json.arr ((named ++ walks).toArray.map fun es =>
    let after := (es.foldl (fun (p : Shelf × Array Json) e =>
      let b := p.1.step e
      (b, p.2.push (shelfAfter b))) (({} : Shelf), #[])).2
    Json.mkObj [("events", Json.arr (es.toArray.map PEv.json)), ("after", Json.arr after)])

def catJson (c : ℕ × List Char) : Json := Json.arr #[toJson c.1, toJson (str c.2)]

def migrateVectors : Json := Id.run do
  let lists : List (List (ℕ × List Char)) := [
    [oldBody], [oldBody, (2, "Arms".toList)], [(1, "Front".toList), (2, "Body".toList)],
    [(2, "Arms".toList), oldBody], []]
  let mut cs : Array Json := #[]
  for v in [1, 2] do
    for cats in lists do
      for counts in [[0, 0, 0], [2, 0, 0], [0, 1, 0], [3, 2, 1]] do
        let photos := fun (id : ℕ) => counts.getD (id - 1) 0
        cs := cs.push (Json.mkObj [("version", toJson v),
          ("groups", Json.arr (cats.toArray.map fun c =>
            Json.arr #[toJson c.1, toJson (str c.2), toJson (photos c.1)])),
          ("after", Json.arr ((migrate v cats photos).toArray.map catJson))])
  return Json.arr cs

def photosVectors : List (String × Json) := [
  ("photos", Json.mkObj [
    ("ghostOpacity", toJson (ghostOpacity.num, ghostOpacity.den)),
    ("outlineOpacity", toJson (outlineOpacity.num, outlineOpacity.den)),
    ("nameMax", toJson nameMax),
    ("timer", camVectors),
    ("slots", slotVectors),
    ("names", nameVectors),
    ("albums", albumVectors),
    ("shelves", shelfVectors),
    ("migrations", migrateVectors)])]

end Repsilon.Photos
