import RepsilonProofs.Fold.Render
import RepsilonProofs.Program.Model
import RepsilonProofs.Design.Contrast
import RepsilonProofs.Daily.Meals
import RepsilonProofs.Overlay.Sheets
import RepsilonProofs.Nav.Shell
import RepsilonProofs.Nav.Onboarding
import RepsilonProofs.Stretch.Schedule
import RepsilonProofs.Overlay.Celebrations
import RepsilonProofs.Overlay.Undo
import RepsilonProofs.Daily.Water
import RepsilonProofs.Daily.Reminders
import RepsilonProofs.Scroll.Desk
import RepsilonProofs.Design.TwoUp
import RepsilonProofs.Daily.Cup
import RepsilonProofs.Scroll.Pages
import RepsilonProofs.Motion.Cases
import RepsilonProofs.Float.Cases
import RepsilonProofs.Menu.Vectors
import RepsilonProofs.Photos.Vectors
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
  .finish "s1" 600 none (some 30),
  .finish "s1" 600 (some false) (some 30),
  .discard "s1",
  .prog (some "s1") "squat" "t1" "6x2+" 105]

def coreAlphabet : List Ev := [
  .start "s1" "A1" none none,
  .start "s1" "B1" (some "top") none,
  .set (k "s1" "squat" "t1" 0) 5 false,
  .set (k "s1" "squat" "t1" 0) 3 false,
  .set (k "s1" "bench" "t2" 1) 10 true,
  .clear (k "s1" "squat" "t1" 0),
  .finish "s1" 600 none (some 30),
  .finish "s1" 600 (some false) (some 30),
  .discard "s1"]

def ended : List Ev := [
  .start "s1" "A1" none none,
  .set (k "s1" "squat" "t1" 0) 5 false,
  .set (k "s1" "bench" "t2" 1) 10 false,
  .finish "s1" 600 none (some 30)]

def lateAlphabet : List Ev := [
  .clear (k "s1" "squat" "t1" 0),
  .clear (k "s1" "bench" "t2" 1),
  .clear (k "s1" "squat" "t9" 0),
  .prog (some "s1") "squat" "t1" "6x2+" 105,
  .prog (some "s1") "bench" "t2" "3x8" 80,
  .prog none "squat" "t1" "5x3+" 110,
  .set (k "s1" "squat" "t1" 0) 4 false,
  .start "s1" "B1" none none,
  .finish "s1" 300 none (some 30)]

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
  .finish "s1" 600 none (some 30),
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
    (5, 120, .set (k "s1" "squat" "t1" 0) 5 false), (6, 300, .finish "s1" 600 none (some 30))],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .finish "s1" 600 none (some 30)), (5, 240, .clear (k "s1" "squat" "t1" 0)),
    (4, 300, .prog (some "s1") "squat" "t1" "6x2+" 105)],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .finish "s1" 600 none (some 30)), (4, 240, .prog (some "s1") "squat" "t1" "6x2+" 105),
    (5, 300, .clear (k "s1" "squat" "t1" 0)), (9, 360, .prog (some "s1") "squat" "t1" "10x1+" 110)],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .clear (k "s1" "squat" "t1" 0)), (4, 240, .set (k "s1" "squat" "t1" 0) 6 false),
    (5, 300, .finish "s1" 600 none (some 30)), (6, 360, .clear (k "s1" "squat" "t1" 0))],
  numbered [.start "s1" "A1" none none, .set (k "s1" "squat" "t1" 0) 5 false, .finish "s1" 600 none (some 30),
    .start "s1" "B1" none none, .set (k "s1" "squat" "t1" 0) 6 false, .finish "s1" 600 none (some 30),
    .clear (k "s1" "squat" "t1" 0)],
  numbered [.start "s1" "A1" none none, .set (k "s1" "squat" "t1" 0) 5 false, .finish "s1" 1 none (some 30),
    .start "s2" "B1" none none, .set (k "s2" "squat" "t1" 0) 5 false, .finish "s2" 1 none (some 30),
    .start "s3" "A2" none none, .set (k "s3" "squat" "t1" 0) 5 false, .finish "s3" 1 none (some 30),
    .start "s4" "B2" none none, .set (k "s4" "squat" "t1" 0) 5 false, .finish "s4" 1 none (some 30),
    .start "s5" "A1" (some "quick") (some false), .set (k "s5" "squat" "t1" 0) 5 false,
    .finish "s5" 1 (some false) (some 30)],
  numbered [.start "s1" "A1" none none, .set (k "s1" "squat" "t1" 0) 5 false, .finish "s1" 600 none (some 30),
    .clear (k "s1" "squat" "t1" 0), .start "s1" "B1" none none, .set (k "s1" "squat" "t1" 0) 6 false,
    .prog (some "s1") "squat" "t1" "6x2+" 105, .finish "s1" 600 none (some 30)],
  numbered [.start "s1" "A1" none none, .set (k "s1" "squat" "t1" 0) 5 false, .finish "s1" 600 none (some 30),
    .clear (k "s1" "squat" "t1" 0), .start "s1" "B1" none none, .set (k "s1" "squat" "t1" 0) 6 false,
    .water "w1" 250],
  entries [(1, 60, .start "s1" "B1" (some "top") none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 true),
    (3, 180, .finish "s1" 60 none none), (4, 240, .water "w1" 250)],
  entries [(1, 60, .start "s1" "A1" (some "quick") (some false)),
    (2, 120, .set (k "s1" "squat" "t1" 0) 5 false), (3, 180, .finish "s1" 60 (some false) none),
    (4, 240, .clear (k "s1" "squat" "t1" 0))],
  entries [(1, 60, .start "s1" "A1" none none), (2, 120, .set (k "s1" "squat" "t1" 0) 5 false),
    (3, 180, .finish "s1" 600 none none)]]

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
  let mut appended : Array Json := #[]
  for (i, (ls, torn)) in (List.range foldCases.length).zip foldCases do
    let es := ls.filterMap Line.decode
    if torn.isNone && es.length == ls.length && !ls.isEmpty then
      let (t, a) := expects.add (project (appendAll (es.map fun e => (e.ts, e.ev))).2).compress
      expects := t
      appended := appended.push (Json.arr #[toJson i, toJson a])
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
    ("cases", Json.arr cases),
    ("appended", Json.arr appended)]


section Program
open Repsilon.Program

def optJson : Option ℕ → Json
  | some n => toJson n
  | none => Json.null

def repsJson (rs : List (Option ℕ)) : Json := Json.arr (rs.toArray.map optJson)

def outcomeJson : Outcome → Json
  | .unchanged => Json.arr #["unchanged"]
  | .change k l => Json.arr #[k, toJson l.weight, toJson l.stage, toJson l.cycleStart]
  | .needsFiveRm => Json.arr #["five_rm"]

def repLists (sets reps : ℕ) : List (List (Option ℕ)) :=
  let values : List (Option ℕ) := [none, some 0, some (reps - 1), some reps, some (reps + 1), some 24,
    some 25, some 30]
  let flat := (List.range (sets + 2)).flatMap fun n => values.map fun v => List.replicate n v
  let one := (List.range (sets + 1)).flatMap fun i =>
    [none, some 0, some (reps - 1), some (reps + 5)].map fun v => (List.replicate sets (some reps)).set i v
  let extra := [List.replicate sets (some (reps - 1)) ++ [some 50], List.replicate sets (some reps) ++ [none]]
  flat ++ one ++ extra

def planJson : Plan → Json
  | .weight w => Json.arr #["weight", toJson w]
  | .reps t => Json.arr #["reps", toJson t]
  | .keep => Json.arr #["none"]

def planVectors : Json := Id.run do
  let mut out : Array Json := #[]
  for p in [Plan.weight 0, .weight 1, .weight 2, .weight 4, .reps 10, .reps 8, .keep] do
    for (target, bottom) in [((8 : ℕ), (8 : ℕ)), (9, 8), (10, 8)] do
      for rs in repLists 3 target do
        for (w, d) in [((100 : ℤ), (5 : ℤ)), (5, -10), (100, 0)] do
          for week in [(0 : ℤ), 1, 2, 4] do
            for step in [1, 5] do
              let s : PlanSt := ⟨w, target, 0⟩
              out := out.push (Json.arr #[planJson p, toJson w, toJson target, toJson bottom, repsJson rs,
                toJson week, toJson d, toJson step, match planAdvance p s rs 3 bottom week d step with
                  | some (k, s') => Json.arr #[k, toJson s'.weight, toJson s'.reps, toJson s'.week]
                  | none => Json.null])
  return Json.arr out

def programVectors : Json := Id.run do
  let mut progress' : Array Json := #[]
  for tier in [Tier.t1, Tier.t2, Tier.t3] do
    for stage in List.range tier.stages.length do
      let (sets, reps) := tier.stages.getD stage (0, 0)
      for rs in repLists sets reps do
        for (w, c) in [((100 : ℤ), (90 : ℤ)), (0, 0)] do
          for (inc, bump) in [((5 : ℤ), (15 : ℤ)), (10, 20)] do
            let s : Lift := ⟨w, stage, c⟩
            progress' := progress'.push (Json.arr #[tier.id, toJson w, toJson stage, toJson c, repsJson rs,
              toJson inc, toJson bump, outcomeJson (progress tier s rs inc bump)])
  let mut edits : Array Json := #[]
  for w in (List.range 300).map (fun i => (i : ℤ) - 30) do
    for (weight, stage, c) in [((100 : ℤ), 0, (100 : ℤ)), (100, 1, 100), (100, 0, 90)] do
      let r := manualEdit ⟨weight, stage, c⟩ w
      edits := edits.push (Json.arr #[toJson weight, toJson stage, toJson c, toJson w, toJson r.weight,
        toJson r.stage, toJson r.cycleStart])
  let waves : List (ℕ × List ℕ) := [(3, [12, 10, 8]), (5, [6, 6, 6]), (1, [50, 1, 20]), (10, [1, 2, 3])]
  let mut advances : Array Json := #[]
  for (sets, wreps) in waves do
    let weeks := wreps.map (sets, ·)
    for week in List.range 3 do
      for rs in repLists sets (wreps.getLastD 0) do
        for (base, bump) in [((100 : ℤ), (5 : ℤ)), (0, -10), (40, 0)] do
          let r := advance ⟨base, week⟩ rs bump weeks
          advances := advances.push (Json.arr #[toJson sets, toJson wreps, toJson base, toJson week,
            repsJson rs, toJson bump, match r with
              | some (k, c) => Json.arr #[k, toJson c.base, toJson c.week]
              | none => Json.null])
  let mut weights : Array Json := #[]
  for base in [(0 : ℤ), 5, 100, 2000] do
    for week in List.range 3 do
      for step in [(-60 : ℤ), -5, 0, 5, 10] do
        weights := weights.push (Json.arr #[toJson base, toJson week, toJson step,
          toJson (cycleWeight ⟨base, week⟩ step)])
        for w in [(-7 : ℤ), 0, 3, 42, 43, 101, 1000] do
          let r := cycleManualEdit ⟨base, week⟩ w step
          weights := weights.push (Json.arr #[toJson base, toJson week, toJson step, toJson w,
            toJson r.base, toJson r.week])
  return Json.mkObj [
    ("progress", Json.arr progress'),
    ("manualEdit", Json.arr edits),
    ("advance", Json.arr advances),
    ("cycleWeight", Json.arr weights),
    ("restSec", Json.arr ((List.range 61).toArray.map fun r => Json.arr #[toJson r, toJson (restSec r)])),
    ("plan", planVectors),
    ("weekOf", Json.arr (((List.range 61).map fun i => (i : ℤ) - 30).toArray.map fun d =>
      Json.arr #[toJson d, toJson (weekOf d)]))]

end Program

def chanVectors : Json :=
  Json.mkObj [("scale", toJson Repsilon.Design.scale), ("chan", Json.arr ((List.range 256).toArray.map fun c =>
    Json.arr #[toJson c, toJson (Repsilon.Design.lo c), toJson (Repsilon.Design.hi c)]))]

def mealVectors : Json := Json.mkObj [("hours",
  Json.arr ((List.range 24).toArray.flatMap fun h => #[0, 59].map fun m =>
    Json.arr #[toJson h, toJson m, toJson (Repsilon.Daily.mealGroup h).name,
      toJson (Repsilon.Daily.foodDaysBack h)]))]

def ratJson (q : ℚ) : Json := Json.arr #[toJson q.num, toJson q.den]

def sheetVectors : Json := Id.run do
  let mut closes : Array Json := #[]
  for i in List.range 25 do
    for j in List.range 33 do
      let d : ℚ := ((i : ℚ) - 8) / 8
      let v : ℚ := ((j : ℚ) - 16) / 4
      closes := closes.push (Json.arr #[ratJson d, ratJson v, toJson (Repsilon.Overlay.sheetCloses d v)])
  let bands := (List.range 41).toArray.map fun (i : ℕ) =>
    let p : ℚ := ((i : ℚ) - 20) / 8
    Json.arr #[ratJson p, ratJson (Repsilon.Overlay.sheetBand p)]
  let slotJson (s : Repsilon.Overlay.Slot String) : Json :=
    Json.arr #[(s.opened.map toJson).getD Json.null, (s.shown.map toJson).getD Json.null]
  let runs := (upTo [some "a", some "b", none] 5).toArray.map fun cs =>
    Json.arr #[Json.arr (cs.toArray.map fun c => (c.map toJson).getD Json.null),
      slotJson ((⟨none, none⟩ : Repsilon.Overlay.Slot String).run cs)]
  return Json.mkObj [("closes", Json.arr closes), ("band", Json.arr bands), ("slot", Json.arr runs)]

section Nav
open Repsilon.Nav

inductive Step where
  | select (t : Tab) | track | back

def Step.name : Step → String
  | .select t => t.name
  | .track => "track"
  | .back => "back"

def Step.run (s : Shell) : Step → Shell
  | .select t => s.select t
  | .track => s.toggleTrack
  | .back => s.back

def shellJson (s : Shell) : Json :=
  Json.mkObj [("tab", s.tab.name), ("track", s.track),
    ("opened", Json.arr ((Tab.all.filter (· ∈ s.opened)).toArray.map fun t => toJson t.name)),
    ("claimsBack", s.claimsBack)]

def navVectors : Json :=
  let steps : List Step := (Tab.all.map .select) ++ [.track, .back]
  Json.mkObj [
    ("shell", Json.arr ((upTo steps 4).toArray.map fun w =>
      Json.arr #[Json.arr (w.toArray.map fun st => toJson st.name), shellJson (w.foldl Step.run Shell.start)])),
    ("notice", Json.arr (Action.all.toArray.map fun a =>
      Json.arr #[toJson a.name, ((noticeTab a).map fun t => toJson t.name).getD Json.null]))]

end Nav

section Setup
open Repsilon.Nav.Setup

inductive Act where
  | next | skip | stale | back | leave | resume | reopen | dismiss
deriving DecidableEq

def Act.all : List Act := [.next, .skip, .stale, .back, .leave, .resume, .reopen, .dismiss]

def posJson : Option (ℕ × ℕ) → Json
  | some (s, q) => Json.arr #[toJson (steps.getD s "?"), toJson q]
  | none => Json.null

def Act.run (sc : List ℕ) (f : Flow) : Act → Flow × Json
  | .next => match f.pos with
    | some (s, q) => (f.next sc s q false, Json.arr #["next", toJson (steps.getD s "?"), toJson q, toJson false])
    | none => (f, Json.arr #["next", Json.null, toJson 0, toJson false])
  | .skip => match f.pos with
    | some (s, q) => (f.next sc s q true, Json.arr #["next", toJson (steps.getD s "?"), toJson q, toJson true])
    | none => (f, Json.arr #["next", Json.null, toJson 0, toJson true])
  | .stale => match (f.back sc).pos with
    | some (s, q) => (f.next sc s q false, Json.arr #["next", toJson (steps.getD s "?"), toJson q, toJson false])
    | none => (f, Json.arr #["next", Json.null, toJson 0, toJson false])
  | .back => (f.back sc, Json.arr #["back"])
  | .leave => (f.leave, Json.arr #["leave"])
  | .resume => (Flow.start (Repsilon.Nav.Setup.resume (some f.saved) false) f.log f.answers f.paused,
      Json.arr #["resume"])
  | .reopen => (f.reopen, Json.arr #["reopen"])
  | .dismiss => (f.dismiss, Json.arr #["dismiss"])

def walk (sc : List ℕ) (f : Flow) (w : List Act) : Flow × Array Json :=
  w.foldl (fun (f, out) a => let (g, j) := a.run sc f; (g, out.push j)) (f, #[])

def setupVectors : Json :=
  let configs : List (List ℕ) := [[1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 2, 1]]
  let walks := configs.flatMap fun sc =>
    (List.range steps.length).flatMap fun i =>
      (upTo Act.all 3).map fun w =>
        let f0 := Flow.start (resume (some (steps.getD i "?")) false) [] [] none
        let (f, acts) := walk sc f0 w
        Json.arr #[toJson sc, toJson (steps.getD i "?"), Json.arr acts,
          Json.mkObj [("at", posJson f.pos), ("saved", toJson f.saved),
            ("left", (f.paused.map fun s => toJson (steps.getD s "?")).getD Json.null),
            ("log", Json.arr (f.log.toArray.map fun (s, m) =>
              Json.arr #[toJson (steps.getD s "?"), toJson m.name]))]]
  let names := ["Look", "Body", "BodyWeight", "Reminders", "done", "Nope"] ++ moved ++ steps
  Json.mkObj [
    ("steps", toJson steps),
    ("cut", toJson cut),
    ("moved", toJson moved),
    ("resume", Json.arr (names.toArray.map fun n =>
      Json.arr #[toJson n, ((resume (some n) false).map fun i => toJson (steps.getD i "?")).getD Json.null])),
    ("walks", Json.arr walks.toArray)]

end Setup

section Stretch
open Repsilon.Stretch

def Repsilon.Stretch.Stage.name : Stage → String
  | .ready => "ready"
  | .hold => "hold"
  | .switchSides => "switchSides"

def spanJson (s : Span) : Json :=
  Json.arr #[toJson s.stage.name, toJson s.side, toJson s.start, toJson s.length]

def Repsilon.Stretch.Word.text : Word → String
  | .name => "M"
  | .switch => "Switch"
  | .start => "Start"
  | .count n => toString n

def stretchVectors : Json := Id.run do
  let mut moves : Array Json := #[]
  for h in List.range 121 do
    for b in [false, true] do
      let ss := spans h b
      let probes := (ss.flatMap fun s => [s.start, s.start + 1, s.stop - 1, s.stop]) ++ [totalMs h b + 1000]
      moves := moves.push (Json.mkObj [
        ("holdSec", toJson h), ("oneSided", toJson b),
        ("spans", Json.arr (ss.toArray.map spanJson)),
        ("total", toJson (totalMs h b)),
        ("at", Json.arr (probes.toArray.map fun ms => Json.arr #[toJson ms, spanJson (spanAt h b ms)])),
        ("cues", Json.arr ((spoken h b).toArray.map fun (t, w) => Json.arr #[toJson t, toJson w.text]))])
  let periods : List ℚ := [4, 5 / 2, 5, 3 / 2]
  let reps := periods.toArray.flatMap fun p => (List.range 121).toArray.map fun i =>
    Json.arr #[ratJson p, toJson (i * 500), toJson (Repsilon.Stretch.reps p (i * 500))]
  return Json.mkObj [("moves", Json.arr moves), ("reps", Json.arr reps)]

end Stretch

section Celebrate
open Repsilon.Overlay

inductive POp where
  | record | streak (t d : ℕ) | start | finish

def POp.json : POp → Json
  | .record => toJson "record"
  | .streak t d => Json.arr #[toJson t, toJson d]
  | .start => toJson "start"
  | .finish => toJson "finish"

def POp.run (p : Parties) : POp → Parties
  | .record => p.record
  | .streak t d => p.streak t d
  | .start => p.started
  | .finish => p.finished

def partyJson : Party → Json
  | .record => toJson "record"
  | .milestone t d => Json.arr #[toJson t, toJson d]

def pairJson : Option (ℕ × ℕ) → Json
  | some (t, d) => Json.arr #[toJson t, toJson d]
  | none => Json.null

def celebrationVectors : Json :=
  let ops : List POp := [.record, .streak 20 7, .streak 20 14, .streak 21 7, .streak 40 7, .streak 20 6,
    .start, .finish]
  let seeds : List (Option (ℕ × ℕ)) := [none, some (20, 14)]
  Json.mkObj [
    ("step", Json.arr ((List.range 1001).toArray.map fun d =>
      Json.arr #[toJson d, ((milestoneStep d).map toJson).getD Json.null])),
    ("runs", Json.arr (seeds.toArray.flatMap fun seed => (upTo ops 4).toArray.map fun w =>
      let p := w.foldl POp.run ⟨[], seed⟩
      Json.arr #[pairJson seed, Json.arr (w.toArray.map POp.json),
        Json.arr (p.queue.toArray.map partyJson), pairJson p.seen]))]

end Celebrate

section Undo
open Repsilon.Overlay

inductive UStep where
  | put | wait (ms : ℕ) | undo | dismiss

def UStep.json : UStep → Json
  | .put => toJson "put"
  | .wait ms => toJson ms
  | .undo => toJson "undo"
  | .dismiss => toJson "dismiss"

def undoRun (w : List UStep) : List (Option ℕ) × UndoBar :=
  w.foldl (fun (acc : List (Option ℕ) × UndoBar × ℕ) st =>
    let (texts, b, n) := acc
    let (op, n') := match st with
      | .put => (UndoOp.put n, n + 1)
      | .wait ms => (.wait ms, n)
      | .undo => (.undo, n)
      | .dismiss => (.dismiss, n)
    let b' := b.step op
    (texts ++ [b'.text], b', n')) ([], ⟨0, none, []⟩, 0) |> fun (t, b, _) => (t, b)

def undoVectors : Json :=
  let steps : List UStep := [.put, .wait 3000, .wait 5000, .undo, .dismiss]
  Json.mkObj [("runs", Json.arr ((upTo steps 5).toArray.map fun w =>
    let (texts, b) := undoRun w
    Json.arr #[Json.arr (w.toArray.map UStep.json),
      Json.arr (texts.toArray.map fun t => (t.map toJson).getD Json.null),
      Json.arr (b.applied.toArray.map toJson)]))]

end Undo

section Water
open Repsilon.Daily

def waterVectors : Json :=
  let weights : List (Option ℚ) := [none, some 0, some 30, some 100, some (1505 / 10), some (1802 / 10),
    some (2204 / 10), some 600, some 900]
  let lifts : List ℕ := [0, 360, 1800, 3600, 7200, 20000]
  let cardios : List ℕ := [0, 900, 3600, 7300]
  let goals := weights.flatMap fun w => lifts.flatMap fun (l : ℕ) => cardios.map fun (c : ℕ) =>
    Json.arr #[(w.map ratJson).getD Json.null, toJson l, toJson c, toJson (Repsilon.waterGoal w (l : ℚ) (c : ℚ))]
  let wakes : List ℕ := [0, 5 * 3600, 7 * 3600, 7 * 3600 + 45, 20 * 3600, 23 * 3600 + 59 * 60]
  let nows (wake : ℕ) : List ℕ := ((List.range 144).flatMap fun k => [k * 600, k * 600 + 29, k * 600 + 31]) ++
    ([0, 1, 30, 59, 60, 61, 90, 50400, 50459, 50460, 50461].flatMap fun d => [wake + d, wake - d]).filter (· < 86400)
  let expected := wakes.flatMap fun wake => (nows wake).flatMap fun now => [2500, 3100].map fun goal =>
    Json.arr #[toJson now, toJson wake, toJson goal, toJson (expectedIntakeMl now wake goal)]
  let remind := [7 * 3600, 20 * 3600].flatMap fun wake => (List.range 48).flatMap fun k =>
    let now := k * 1800 + 17
    [0, 600, 1500].flatMap fun i => [none, some (now - 5340), some (now - 5400), some (now + 60)].map fun l =>
      Json.arr #[toJson i, toJson now, toJson wake, (l.map toJson).getD Json.null,
        toJson (shouldRemind i now wake 2500 l)]
  let hours : List ℕ := [2, 9, 12, 13, 16, 20]
  let expectedOver := [6 * 3600, 7 * 3600 + 1440, 9 * 3600 + 17].flatMap fun wake => hours.flatMap fun h =>
    ((List.range 97).map fun k => k * 900 + 13).flatMap fun now => [2500, 3100].map fun goal =>
      Json.arr #[toJson now, toJson wake, toJson goal, toJson h, toJson (expectedIntakeMlOver now wake goal h)]
  let remindOver := [7 * 3600 + 1440, 9 * 3600].flatMap fun wake => hours.flatMap fun h =>
    (List.range 48).flatMap fun k =>
      let now := k * 1800 + 17
      [0, 600, 1500].flatMap fun i => [none, some (now - 5340), some (now - 5400)].map fun l =>
        Json.arr #[toJson i, toJson now, toJson wake, toJson h, (l.map toJson).getD Json.null,
          toJson (shouldRemindOver i now wake 2500 h l)]
  Json.mkObj [("goal", Json.arr goals.toArray), ("expected", Json.arr expected.toArray),
    ("remind", Json.arr remind.toArray), ("expectedOver", Json.arr expectedOver.toArray),
    ("remindOver", Json.arr remindOver.toArray)]

end Water

def reminderVectors : Json :=
  let minutes : List ℕ := [0, 150, 239, 240, 420, 1439]
  let dones : List (List ℤ) := [[], [0], [1], [0, 1], [2]]
  Json.mkObj [("fixed", Json.arr ((minutes.flatMap fun m => [0, 1].flatMap fun (day : ℕ) =>
    (([0, 239, 240, m, m + 1, 1439] ++ (if m = 0 then [] else [m - 1])).eraseDups).flatMap fun (nm : ℕ) =>
      dones.map fun done =>
        let now : ℤ := day * 1440 + nm
        Json.arr #[toJson m, toJson now, toJson done,
          toJson (Repsilon.Daily.fixedTimes now m done)]).toArray))]

section Scroll
open Repsilon.Scroll

def Repsilon.Scroll.Key.name : Key → String
  | .down => "arrowDown" | .j => "keyJ" | .up => "arrowUp" | .k => "keyK" | .pageDown => "pageDown"
  | .space => "space" | .pageUp => "pageUp" | .home => "home" | .finish => "end" | .other => "keyX"

def scrollVectors : Json :=
  let pages : List ℚ := [0, 540, 1801 / 2]
  let pixels : List ℚ := [0, 30, 64, 500, 1000, 1200]
  let maxes : List ℚ := [0, 100, 1000]
  Json.mkObj [("keys", Json.arr ((Key.all.flatMap fun k => [false, true].flatMap fun sh =>
    pages.flatMap fun pg => pixels.flatMap fun px => maxes.map fun m =>
      Json.arr #[toJson k.name, toJson sh, ratJson pg, ratJson px, ratJson m,
        ((deskScroll k sh pg).map fun mv => ratJson (scrollTarget px m mv)).getD Json.null]).toArray))]

end Scroll

section TwoUp
open Repsilon.Design

def rectJson (r : Rect) : Json := Json.arr #[ratJson r.x, ratJson r.y, ratJson r.w, ratJson r.h]

def twoUpVectors : Json :=
  let sizes : List ℚ := [0, 30, 48, 96, 150, 400]
  let heights : List (ℚ × ℚ) := [(20, 44), (44, 20), (20, 0)]
  Json.mkObj [("cases", Json.arr (([Fit.besideOrUnder, .halvesOrStacked].flatMap fun fit =>
    ([100, 333] : List ℚ).flatMap fun w => ([4, 8] : List ℚ).flatMap fun gap =>
    sizes.flatMap fun aw => sizes.flatMap fun bw => heights.flatMap fun (ah, bh) =>
    ([0, 50] : List ℚ).map fun minH =>
      let l := twoUp fit gap w minH aw ah bw bh
      Json.arr #[toJson (fit == .besideOrUnder), ratJson gap, ratJson w, ratJson minH, ratJson aw, ratJson ah,
        ratJson bw, ratJson bh, rectJson l.a, rectJson l.b, ratJson l.w, ratJson l.h]).toArray))]

end TwoUp

def cupVectors : Json :=
  Json.mkObj [("pour", Json.arr (([150, 250, 330, 500] : List ℕ).toArray.flatMap fun c =>
    (((List.range 65).map fun (k : ℕ) => (k : ℚ) / 64) ++ [1 / 10, 99 / 1000]).toArray.map fun f =>
      Json.arr #[ratJson f, toJson c, ((Repsilon.Daily.loggedPour f c).map toJson).getD Json.null]))]

def pageVectors : Json :=
  let starts : List (Option String) := [none, some "a", some "b", some "c", some "d"]
  Json.mkObj [("pass", Json.arr (((upTo ["a", "b", "c"] 4).filter (· ≠ [])).toArray.flatMap fun ids =>
    starts.toArray.map fun st =>
      Json.arr #[toJson ids, (st.map toJson).getD Json.null, toJson (Repsilon.Scroll.passPage ids st)]))]

def write (name : String) (j : Json) : IO Unit := do
  IO.FS.writeFile s!"vectors/{name}.json" (j.compress ++ "\n")
  IO.println s!"vectors/{name}.json"

def main : IO Unit := do
  IO.FS.createDirAll "vectors"
  write "fold" foldVectors
  write "program" programVectors
  write "contrast" chanVectors
  write "meals" mealVectors
  write "sheets" sheetVectors
  write "nav" navVectors
  write "setup" setupVectors
  write "stretch" stretchVectors
  write "celebrations" celebrationVectors
  write "undo" undoVectors
  write "water" waterVectors
  write "reminders" reminderVectors
  write "scroll" scrollVectors
  write "twoup" twoUpVectors
  write "cup" cupVectors
  write "pages" pageVectors
  write "motion_curves" Repsilon.Motion.Cases.curveCases
  write "motion_pages" Repsilon.Motion.Cases.pageCases
  write "motion_thumb" Repsilon.Motion.Cases.thumbCases
  write "motion_springs" Repsilon.Motion.Cases.springCases
  write "motion_settle" Repsilon.Motion.Cases.settleCases
  write "rounding" Repsilon.Float.Cases.vectors
  for (n, j) in Repsilon.Menu.menuVectors do write n j
  for (n, j) in Repsilon.Photos.photosVectors do write n j
