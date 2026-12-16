import RepsilonProofs.Fold.Render
import Std.Data.HashMap

open Lean (Json ToJson toJson)
open Repsilon.Fold

structure Table where
  items : Array String := #[]
  index : Std.HashMap String Nat := {}

def Table.add (t : Table) (s : String) : Table × Nat :=
  match t.index[s]? with
  | some i => (t, i)
  | none => ({ items := t.items.push s, index := t.index.insert s t.items.size }, t.items.size)

def words {α : Type} (alphabet : List α) : Nat → List (List α)
  | 0 => [[]]
  | n + 1 => [[]] ++ ((words alphabet n).filter (·.length = n)).flatMap fun w => alphabet.map (w ++ [·])

def upTo {α : Type} (alphabet : List α) (n : Nat) : List (List α) :=
  ((List.range (n + 1)).flatMap fun k => (words alphabet k).filter (·.length = k))

def numbered (evs : List Ev) (from_ : Nat := 0) : List Line :=
  (List.range evs.length).zip evs |>.map fun (i, e) => .ok ⟨from_ + i + 1, (from_ + i + 1) * 60, e⟩ false

def k (sid ex tier : String) (idx : Nat) : SetId := ⟨sid, ex, tier, idx⟩

def sessionAlphabet : List Ev := [
  .start "s1" "A1" none none,
  .start "s1" "B1" (some "top") none,
  .start "s1" "A1" (some "quick") (some false),
  .start "s1" "A2" (some "open") none,
  .start "s2" "B2" (some "program") none,
  .start "s1" "Z9" none none,
  .set (k "s1" "squat" "t1" 0) 5 false,
  .set (k "s1" "squat" "t1" 0) 3 false,
  .set (k "s1" "bench" "t2" 1) 10 true,
  .set (k "s1" "squat" "t9" 0) 5 false,
  .set (k "s2" "bench" "t2" 0) 8 false,
  .clear (k "s1" "squat" "t1" 0),
  .finish "s1" 600 none 30,
  .finish "s1" 600 (some false) 30,
  .discard "s1",
  .prog (some "s1") "squat" "t1" "6x2+" 105]

def coreAlphabet : List Ev := [
  .start "s1" "A1" none none,
  .start "s1" "B1" (some "top") none,
  .set (k "s1" "squat" "t1" 0) 5 false,
  .set (k "s1" "squat" "t1" 0) 3 false,
  .set (k "s1" "bench" "t2" 1) 10 true,
  .clear (k "s1" "squat" "t1" 0),
  .finish "s1" 600 none 30,
  .finish "s1" 600 (some false) 30,
  .discard "s1"]

def ended : List Ev := [
  .start "s1" "A1" none none,
  .set (k "s1" "squat" "t1" 0) 5 false,
  .set (k "s1" "bench" "t2" 1) 10 false,
  .finish "s1" 600 none 30]

def lateAlphabet : List Ev := [
  .clear (k "s1" "squat" "t1" 0),
  .clear (k "s1" "bench" "t2" 1),
  .clear (k "s1" "squat" "t9" 0),
  .prog (some "s1") "squat" "t1" "6x2+" 105,
  .prog (some "s1") "bench" "t2" "3x8" 80,
  .prog none "squat" "t1" "5x3+" 110,
  .set (k "s1" "squat" "t1" 0) 4 false,
  .start "s1" "B1" none none,
  .finish "s1" 300 none 30]

def oneOffAlphabet : List Ev := [
  .oneOff "o1" "squat" 0 5,
  .oneOff "o1" "squat" 0 3,
  .oneOff "o1" "squat" 1 4,
  .oneOff "o2" "bench" 0 8,
  .oneOffClear "o1",
  .clear (k "o1" "squat" "custom" 0),
  .discard "o1"]

def waterAlphabet : List Ev := [
  .water "w1" 250, .water "w1" 500, .water "w2" 300, .waterClear "w1", .waterClear "w3"]

def base : List Ev := [
  .start "s1" "A1" none none,
  .set (k "s1" "squat" "t1" 0) 5 false,
  .set (k "s1" "bench" "t2" 1) 10 true,
  .finish "s1" 600 none 30,
  .water "w1" 250,
  .oneOff "o1" "squat" 0 5]

def badAt (i : Nat) : List Line :=
  let e : Entry := ⟨i + 1, (i + 1) * 60, .start "s9" "A1" none none⟩
  let w : Entry := ⟨i + 1, (i + 1) * 60, .water "w9" 999⟩
  [.unknownType (i + 1) ((i + 1) * 60), .badVersion e, .noSeq e, .noTs e, .badTs e,
   .missingField e, .missingField w, .notObject, .blank, .garbage, .ok w true]

def withBad : List (List Line) :=
  let ls := numbered base
  (List.range (ls.length + 1)).flatMap fun i =>
    (badAt i).map fun b => ls.take i ++ [b] ++ ls.drop i

def entries (es : List (Nat × Nat × Ev)) : List Line := es.map fun (s, t, e) => .ok ⟨s, t, e⟩ false

def scenarios : List (List Line) := [
  [],
  [.garbage, .blank, .notObject],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .set (k "s1" "bench" "t2" 1) 8 false), (4, 240, .clear (k "s1" "squat" "t1" 0)),
    (5, 120, .set (k "s1" "squat" "t1" 0) 5 false), (6, 300, .finish "s1" 600 none 30)],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .finish "s1" 600 none 30), (5, 240, .clear (k "s1" "squat" "t1" 0)),
    (4, 300, .prog (some "s1") "squat" "t1" "6x2+" 105)],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .finish "s1" 600 none 30), (4, 240, .prog (some "s1") "squat" "t1" "6x2+" 105),
    (5, 300, .clear (k "s1" "squat" "t1" 0)), (9, 360, .prog (some "s1") "squat" "t1" "10x1+" 110)],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .clear (k "s1" "squat" "t1" 0)), (4, 240, .set (k "s1" "squat" "t1" 0) 6 false),
    (5, 300, .finish "s1" 600 none 30), (6, 360, .clear (k "s1" "squat" "t1" 0))],
  numbered [.start "s1" "A1" none none, .set (k "s1" "squat" "t1" 0) 5 false, .finish "s1" 600 none 30,
    .start "s1" "B1" none none, .set (k "s1" "squat" "t1" 0) 6 false, .finish "s1" 600 none 30,
    .clear (k "s1" "squat" "t1" 0)],
  numbered [.start "s1" "A1" none none, .set (k "s1" "squat" "t1" 0) 5 false, .finish "s1" 1 none 30,
    .start "s2" "B1" none none, .set (k "s2" "squat" "t1" 0) 5 false, .finish "s2" 1 none 30,
    .start "s3" "A2" none none, .set (k "s3" "squat" "t1" 0) 5 false, .finish "s3" 1 none 30,
    .start "s4" "B2" none none, .set (k "s4" "squat" "t1" 0) 5 false, .finish "s4" 1 none 30,
    .start "s5" "A1" (some "quick") (some false), .set (k "s5" "squat" "t1" 0) 5 false,
    .finish "s5" 1 (some false) 30]]

def foldCases : List (List Line × Option String) :=
  [([], none)] ++
  ((upTo sessionAlphabet 3).map fun w => (numbered w, none)) ++
  (((words coreAlphabet 4).filter (·.length = 4)).map fun w => (numbered w, none)) ++
  ((upTo lateAlphabet 3).map fun w => (numbered (ended ++ w), none)) ++
  ((upTo oneOffAlphabet 3).map fun w => (numbered w, none)) ++
  ((upTo waterAlphabet 3).map fun w => (numbered w, none)) ++
  (withBad.map (·, none)) ++
  (scenarios.map (·, none)) ++
  [(numbered base, some "{\"v\":2,\"seq\":7"),
   (numbered base, some (Line.text (.ok ⟨7, 420, .water "w2" 300⟩ false))),
   ([], some (Line.text (.ok ⟨1, 60, .water "w2" 300⟩ false)))]

def foldVectors : Json := Id.run do
  let mut lines : Table := {}
  let mut expects : Table := {}
  let mut cases : Array Json := #[]
  for (ls, torn) in foldCases do
    let mut idx : Array Json := #[]
    for l in ls do
      let (t, i) := lines.add l.text
      lines := t
      idx := idx.push i
    let (t, e) := expects.add (project (foldLines ls)).compress
    expects := t
    cases := cases.push (Json.arr (#[Json.arr idx, toJson e] ++ (torn.map fun s => #[toJson s]).getD #[]))
  return Json.mkObj [
    ("lines", toJson lines.items),
    ("expects", Json.arr (expects.items.map fun s => (Json.parse s).toOption.getD Json.null)),
    ("cases", Json.arr cases)]

def write (name : String) (j : Json) : IO Unit := do
  IO.FS.writeFile s!"vectors/{name}.json" (j.compress ++ "\n")
  IO.println s!"vectors/{name}.json"

def main : IO Unit := do
  IO.FS.createDirAll "vectors"
  write "fold" foldVectors
