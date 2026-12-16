namespace Repsilon.Fold

structure SetId where
  sid : String
  ex : String
  tier : String
  idx : Nat
deriving DecidableEq, Repr

def SetId.lift (k : SetId) : String × String × String := (k.sid, k.ex, k.tier)

inductive Ev where
  | start (sid day : String) (mode : Option String) (counts : Option Bool)
  | set (k : SetId) (reps : Nat) (top : Bool)
  | clear (k : SetId)
  | finish (sid : String) (dur : Nat) (counts : Option Bool) (startedAt : Option Nat)
  | discard (sid : String)
  | oneOff (id ex : String) (idx reps : Nat)
  | oneOffClear (id : String)
  | water (id : String) (ml : Nat)
  | waterClear (id : String)
  | prog (sid : Option String) (ex tier stage : String) (weight : Nat)
deriving DecidableEq, Repr

structure Entry where
  seq : Nat
  ts : Nat
  ev : Ev
deriving DecidableEq, Repr

inductive Line where
  | ok (e : Entry) (extraField : Bool)
  | unknownType (seq ts : Nat)
  | badVersion (e : Entry)
  | noSeq (e : Entry)
  | noTs (e : Entry)
  | badTs (e : Entry)
  | missingField (e : Entry)
  | notObject
  | blank
  | garbage
deriving DecidableEq, Repr

def Line.decode : Line → Option Entry
  | .ok e _ => some e
  | _ => none

def gzDays : List String := ["A1", "B1", "A2", "B2"]

def validTier (t : String) : Bool := t ∈ ["t1", "t2", "t3", "cycle", "custom"]

def stageLabels : String → List String
  | "t1" => ["5x3+", "6x2+", "10x1+"]
  | "t2" => ["3x10", "3x8", "3x6"]
  | "t3" => ["3x15+"]
  | _ => []

def stageIndex (tier label : String) : Nat :=
  match (stageLabels tier).idxOf? label with
  | some i => i
  | none => 0

def put {α β : Type} [DecidableEq α] (m : List (α × β)) (k : α) (v : β) : List (α × β) :=
  if m.any (·.1 == k) then m.map (fun p => if p.1 = k then (k, v) else p) else m ++ [(k, v)]

def erase {α β : Type} [DecidableEq α] (m : List (α × β)) (k : α) : List (α × β) :=
  m.filter (·.1 != k)

def lookup {α β : Type} [DecidableEq α] (m : List (α × β)) (k : α) : Option β :=
  (m.find? (·.1 == k)).map (·.2)

structure Logged where
  reps : Nat
  ts : Nat
  top : Bool
deriving DecidableEq, Repr

structure Active where
  sid : String
  day : String
  start : Nat
  clock : Bool
  sets : List (SetId × Logged)
deriving DecidableEq, Repr

structure Record where
  sid : String
  day : String
  start : Nat
  dur : Nat
  clock : Bool
  top : Bool
  sets : List (SetId × Nat)
deriving DecidableEq, Repr

def Record.quick (r : Record) : Bool := !r.clock && !r.top

structure St where
  lastSeq : Nat := 0
  active : Option Active := none
  sessions : List Record := []
  next : Option String := none
  oneOffs : List (String × List (Nat × Nat)) := []
  water : List (String × Nat) := []
  gz : List ((String × String) × (Nat × Nat)) := []
deriving DecidableEq, Repr

def nextDay (s : St) : String :=
  match s.next with
  | some d => if d ∈ gzDays then d else "A1"
  | none => "A1"

def advanced (day : String) : Option String :=
  match gzDays.idxOf? day with
  | some i => gzDays[(i + 1) % gzDays.length]?
  | none => none

def Record.without (r : Record) (k : SetId) : Record :=
  { r with sets := r.sets.filter (fun p => !(p.1.ex == k.ex && p.1.tier == k.tier && p.1.idx == k.idx)) }

def byTs (a b : SetId × Logged) : Bool := a.2.ts ≤ b.2.ts

def byIdx (a b : Nat × Nat) : Bool := a.1 ≤ b.1

def applyEv (s : St) (ts : Nat) : Ev → St
  | .start sid day mode _ =>
      if day ∈ gzDays then
        { s with active := some ⟨sid, day, ts, !(mode == some "top" || mode == some "quick"), []⟩ }
      else s
  | .set k reps top =>
      match s.active with
      | some a =>
          if a.sid = k.sid ∧ validTier k.tier then
            let first := ((lookup a.sets k).map (·.ts)).getD ts
            { s with active := some { a with sets := put a.sets k ⟨reps, first, top⟩ } }
          else s
      | none => s
  | .clear k =>
      if !validTier k.tier then s else
      match s.active with
      | some a =>
          if a.sid = k.sid then { s with active := some { a with sets := erase a.sets k } }
          else { s with sessions := s.sessions.filterMap fun r =>
                  if r.sid != k.sid then some r
                  else if (r.without k).sets.isEmpty then none else some (r.without k) }
      | none =>
          { s with sessions := s.sessions.filterMap fun r =>
              if r.sid != k.sid then some r
              else if (r.without k).sets.isEmpty then none else some (r.without k) }
  | .finish sid dur counts startedAt =>
      match s.active with
      | some a =>
          if a.sid != sid then s
          else if a.sets.isEmpty then { s with active := none }
          else match if a.clock then some a.start else startedAt with
            | none => s
            | some start =>
              let logged := a.sets.mergeSort byTs
              let r : Record := ⟨a.sid, a.day, start, dur, a.clock,
                logged.any (·.2.top), logged.map fun p => (p.1, p.2.reps)⟩
              { s with active := none, sessions := s.sessions ++ [r],
                       next := if counts == some false || r.quick then s.next
                               else (advanced a.day).orElse fun _ => s.next }
      | none => s
  | .discard sid =>
      match s.active with
      | some a => if a.sid = sid then { s with active := none } else s
      | none => s
  | .oneOff id _ idx reps =>
      let old := (lookup s.oneOffs id).getD []
      let sets := ((old.filter (·.1 != idx)) ++ [(idx, reps)]).mergeSort byIdx
      { s with oneOffs := put s.oneOffs id sets }
  | .oneOffClear id => { s with oneOffs := erase s.oneOffs id }
  | .water id ml => { s with water := put s.water id ml }
  | .waterClear id => { s with water := erase s.water id }
  | .prog _ ex tier stage weight =>
      if tier ∈ ["t1", "t2", "t3"] then
        { s with gz := put s.gz (ex, tier) (weight, stageIndex tier stage) }
      else s

def apply (s : St) (e : Entry) : St :=
  applyEv { s with lastSeq := max s.lastSeq e.seq } e.ts e.ev

def endSeq (es : List Entry) (sid : String) : Option Nat :=
  (es.filterMap fun e => match e.ev with
    | .finish s .. => if s = sid then some e.seq else none
    | _ => none).getLast?

def lateIds (es : List Entry) : List SetId :=
  es.filterMap fun e => match e.ev with
    | .clear k => match endSeq es k.sid with
      | some n => if n < e.seq then some k else none
      | none => none
    | _ => none

def alive (es : List Entry) (k : SetId) : Option Bool :=
  (es.filterMap fun e => match e.ev with
    | .set k' .. => if k' = k then some true else none
    | .clear k' => if k' = k then some false else none
    | _ => none).getLast?

def setIds (es : List Entry) : List SetId :=
  es.filterMap fun e => match e.ev with
    | .set k .. => some k
    | .clear k => some k
    | _ => none

def keptLift (es : List Entry) (l : String × String × String) : Bool :=
  (setIds es).any fun k => k.lift == l && alive es k == some true && !(lateIds es).contains k

def goneLift (es : List Entry) (l : String × String × String) : Bool :=
  (lateIds es).any (·.lift == l) && !keptLift es l

def survives (es : List Entry) (e : Entry) : Bool :=
  match e.ev with
  | .set k .. => !(lateIds es).contains k
  | .prog (some sid) ex tier .. => !goneLift es (sid, ex, tier)
  | _ => true

def withoutDeleted (es : List Entry) : List Entry := es.filter (survives es)

def maxSeq (ns : List Nat) : Nat := ns.foldl max 0

def history (es : List Entry) : St := (withoutDeleted es).foldl apply {}

def foldEntries (es : List Entry) : St := { history es with lastSeq := maxSeq (es.map (·.seq)) }

def Line.seq? : Line → Option Nat
  | .ok e _ => some e.seq
  | .unknownType seq _ => some seq
  | .badVersion e => some e.seq
  | .noTs e => some e.seq
  | .badTs e => some e.seq
  | .missingField e => some e.seq
  | _ => none

def foldLines (ls : List Line) : St :=
  { history (ls.filterMap Line.decode) with lastSeq := maxSeq (ls.filterMap Line.seq?) }

def Ev.named : Ev → Option String
  | .set k .. => some k.sid
  | .clear k => some k.sid
  | .finish sid .. => some sid
  | .prog sid .. => sid
  | _ => none

def namesEnded (es : List Entry) (e : Entry) : Bool :=
  match e.ev.named with
  | some sid => (endSeq es sid).isSome
  | none => false

def appendOne (es : List Entry) (s : St) (e : Entry) : St :=
  if namesEnded es e then foldEntries (es ++ [e]) else apply s e

def appendAll (evs : List (Nat × Ev)) : List Entry × St :=
  evs.foldl (fun acc (ts, ev) =>
    let e : Entry := ⟨acc.2.lastSeq + 1, ts, ev⟩
    (acc.1 ++ [e], appendOne acc.1 acc.2 e)) ([], {})

end Repsilon.Fold
