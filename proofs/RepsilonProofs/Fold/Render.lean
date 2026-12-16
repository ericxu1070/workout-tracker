import Lean.Data.Json
import RepsilonProofs.Fold.Model

namespace Repsilon.Fold

open Lean (Json)

def pad2 (n : Nat) : String := if n < 10 then s!"0{n}" else toString n

def stamp (t : Nat) : String :=
  s!"2026-01-05T{pad2 (8 + t / 3600)}:{pad2 (t / 60 % 60)}:{pad2 (t % 60)}-08:00"

def str (s : String) : String := "\"" ++ s ++ "\""

def bool (b : Bool) : String := if b then "true" else "false"

def Ev.fields : Ev → List (String × String)
  | .start sid day mode counts =>
      [("type", str "session_start"), ("session_id", str sid), ("program", str "gzclp"),
       ("day", str day)] ++ (mode.map fun m => [("mode", str m)]).getD [] ++
      (counts.map fun c => [("counts", bool c)]).getD []
  | .set k reps top =>
      [("type", str "set"), ("session_id", str k.sid), ("exercise", str k.ex),
       ("tier", str k.tier), ("stage", str "5x3+"), ("set_index", toString k.idx),
       ("target_reps", "3"), ("actual_reps", toString reps), ("target_weight", "100"),
       ("weight", "100"), ("amrap", "false")] ++ (if top then [("sets", "1")] else [])
  | .clear k =>
      [("type", str "set_clear"), ("session_id", str k.sid), ("exercise", str k.ex),
       ("tier", str k.tier), ("set_index", toString k.idx)]
  | .finish sid dur counts startedAt =>
      [("type", str "session_end"), ("session_id", str sid), ("program", str "gzclp"),
       ("day", str "A1"), ("started_at", str ((startedAt.map stamp).getD "nope")),
       ("duration_sec", toString dur)] ++
      (counts.map fun c => [("counts", bool c)]).getD []
  | .discard sid => [("type", str "session_discard"), ("session_id", str sid)]
  | .oneOff id ex idx reps =>
      [("type", str "one_off"), ("id", str id), ("exercise", str ex), ("set_index", toString idx),
       ("actual_reps", toString reps), ("weight", "100")]
  | .oneOffClear id => [("type", str "one_off_clear"), ("id", str id)]
  | .water id ml => [("type", str "water"), ("id", str id), ("at", str (stamp 0)), ("ml", toString ml)]
  | .waterClear id => [("type", str "water_clear"), ("id", str id)]
  | .prog sid ex tier stage weight =>
      [("type", str "progression")] ++ (sid.map fun s => [("session_id", str s)]).getD [] ++
      [("exercise", str ex), ("tier", str tier), ("kind", str "weight_increase"),
       ("to_weight", toString weight), ("to_stage", str stage)]

def Ev.required : Ev → String
  | .start .. => "day"
  | .set .. => "actual_reps"
  | .clear .. => "set_index"
  | .finish .. => "duration_sec"
  | .discard .. => "session_id"
  | .oneOff .. => "weight"
  | .oneOffClear .. => "id"
  | .water .. => "ml"
  | .waterClear .. => "id"
  | .prog .. => "to_weight"

def object (fs : List (String × String)) : String :=
  "{" ++ ",".intercalate (fs.map fun (k, v) => str k ++ ":" ++ v) ++ "}"

def head (v seq ts : Option String) : List (String × String) :=
  (v.map fun x => [("v", x)]).getD [] ++ (seq.map fun x => [("seq", x)]).getD [] ++
  (ts.map fun x => [("ts", x)]).getD []

def line (v : String) (seq ts : Option String)
    (fields : List (String × String)) : String :=
  object (head (some v) seq ts ++ fields)

def Line.text : Line → String
  | .ok e extra => line "2" (some (toString e.seq)) (some (str (stamp e.ts)))
      (e.ev.fields ++ if extra then [("future_field", str "x")] else [])
  | .unknownType seq ts => object (head (some "2") (some (toString seq)) (some (str (stamp ts))) ++
      [("type", str "future_type"), ("id", str "x")])
  | .badVersion e => line "3" (some (toString e.seq)) (some (str (stamp e.ts))) e.ev.fields
  | .noSeq e => line "2" none (some (str (stamp e.ts))) e.ev.fields
  | .noTs e => line "2" (some (toString e.seq)) none e.ev.fields
  | .badTs e => line "2" (some (toString e.seq)) (some (str "yesterday")) e.ev.fields
  | .missingField e => line "2" (some (toString e.seq)) (some (str (stamp e.ts)))
      (e.ev.fields.filter (·.1 != e.ev.required))
  | .notObject => "[1,2]"
  | .blank => ""
  | .garbage => "not json"

def keyOf (k : SetId) : String := s!"{k.ex}/{k.tier}/{k.idx}"

def project (s : St) : Json :=
  Json.mkObj [
    ("lastSeq", s.lastSeq),
    ("active", match s.active with
      | none => Json.null
      | some a => Json.mkObj [("id", a.sid), ("day", a.day), ("start", a.start), ("clock", a.clock),
          ("sets", Json.mkObj (a.sets.map fun (k, l) => (keyOf k, (l.reps : Json))))]),
    ("sessions", Json.arr (s.sessions.toArray.map fun r => Json.mkObj [
      ("id", r.sid), ("day", r.day), ("start", r.start), ("dur", r.dur), ("clock", r.clock),
      ("quick", r.quick),
      ("sets", Json.arr (r.sets.toArray.map fun (k, reps) =>
        Json.arr #[k.ex, k.tier, k.idx, reps]))])),
    ("next", nextDay s),
    ("oneOffs", Json.mkObj (s.oneOffs.map fun (id, sets) => (id, Json.mkObj [
      ("stage", match sets with
        | (_, reps) :: _ => s!"{sets.length}x{reps}"
        | [] => ""),
      ("sets", Json.arr (sets.toArray.map fun (i, r) => Json.arr #[i, r]))]))),
    ("water", Json.mkObj (s.water.map fun (id, ml) => (id, (ml : Json)))),
    ("gz", Json.mkObj (s.gz.map fun ((ex, tier), (w, st)) => (s!"{ex}/{tier}", Json.arr #[w, st])))
  ]

end Repsilon.Fold
