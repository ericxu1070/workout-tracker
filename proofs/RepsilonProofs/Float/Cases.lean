import RepsilonProofs.Float.Sites
import RepsilonProofs.Float.Display

namespace Repsilon.Float.Cases

open Lean (Json toJson)
open Repsilon.Float Repsilon.Float.Sites

def shortest (c : ℚ) : ℚ := Id.run do
  if c = 0 then return 0
  let e := Int.log 10 |c|
  for d in List.range' 1 17 do
    let s : ℚ := 10 ^ (e - d + 1)
    let m : ℚ := (roundEven (c / s) : ℚ) * s
    if fl m = c then return m
  return c

def fixedText (m : ℤ) (p : ℕ) : String :=
  let d := (toString m.natAbs).toList
  let d := List.replicate (p + 1 - min d.length (p + 1)) '0' ++ d
  let body := if p = 0 then String.ofList d
    else String.ofList (d.take (d.length - p)) ++ "." ++ String.ofList (d.drop (d.length - p))
  (if m < 0 then "-" else "") ++ body

def javaFixed (c : ℚ) (p : ℕ) : String := fixedText (roundHalfUp (shortest |c| * 10 ^ p) * (if c < 0 then -1 else 1)) p

def exactFixed (x : ℚ) (p : ℕ) : String := fixedText (roundHalfUp (x * 10 ^ p)) p

def bits (c : ℚ) : Json :=
  if c = 0 then Json.arr #[toJson (0 : ℤ), toJson (0 : ℤ)]
  else
    let e := Int.log 2 |c| - 52
    Json.arr #[toJson (roundEven (c / 2 ^ e)), toJson e]

def factors : List ℕ := [30, 32, 40, 48, 49, 50, 60, 64, 65, 70, 72, 74, 80, 88, 90, 94, 96, 100]

def round5 (x : ℚ) : ℤ := roundHalfUp (fl (x / 5)) * 5

def exactRound5 (x : ℚ) : ℤ := roundHalfUp (x / 5) * 5

def arr (xs : List Json) : Json := Json.arr xs.toArray

def epleyWhole : List Json := Id.run do
  let mut out := []
  for l in List.range' 1 2000 do
    for r in List.range' 2 11 do
      if (2 * l * (30 + r)) % 60 == 30 then
        out := arr [toJson l, toJson r, toJson (dartEpley l r),
          toJson (roundHalfUp ((l * (30 + r) : ℕ) / (30 : ℚ)))] :: out
  return out.reverse

def epleyBw : List Json := Id.run do
  let mut out := []
  for f in factors do
    for b in List.range' 500 9501 do
      for r in List.range' 1 12 do
        let tie := if r == 1 then (2 * f * b) % 2000 == 1000
          else (2 * f * b * (30 + r)) % 60000 == 30000
        if tie then
          let e : ℚ := if r == 1 then (f * b : ℕ) / (1000 : ℚ) else (f * b * (30 + r) : ℕ) / (30000 : ℚ)
          out := arr [toJson f, toJson b, toJson r, toJson (dartEpley (dartBwLoad f b 0) r),
            toJson (roundHalfUp e)] :: out
  return out.reverse

def weightField : List Json := Id.run do
  let mut out := []
  for f in factors do
    for b in (List.range 31).map (fun i : ℕ => 1000 + 50 * i) do
      for r in List.range' 2 11 do
        for e in List.range' 1 400 do
          let num : ℤ := 30000 * (e : ℤ) - ((f * b * (30 + r) : ℕ) : ℤ)
          let den : ℤ := 5000 * ((30 + r : ℕ) : ℤ)
          if (2 * num) % (2 * den) == den then
            out := arr [toJson e, toJson r, toJson f, toJson b, toJson (dartWeightField e r f b),
              toJson (max 0 (roundHalfUp (exactWeightField e r f b) * 5))] :: out
  return out.reverse

def averageCase (bs : List ℕ) : Json :=
  let c := dartAverage (bs.map fun (b : ℕ) => fl ((b : ℚ) / 10))
  let e : ℚ := (bs.sum : ℚ) / (10 * bs.length)
  arr [toJson bs, toJson (javaFixed c 1), toJson (exactFixed e 1)]

def average : List Json :=
  ((List.range 1001).map (1500 + ·)).flatMap fun x =>
    ((List.range 10).map fun j => averageCase [x, x + 2 * j + 1]) ++
    [averageCase [x, x + 1, x + 2, x + 3], averageCase [x, x + 1, x + 2, x + 3, x + 4, x + 5]]

def kcalServing (n : ℕ) : ℤ := roundHalfUp (fl (fl ((n : ℚ) / 100) / fl (4184 / 1000)))

def kj : List Json := Id.run do
  let mut out := []
  for k in List.range 3000 do
    if (10 * (2 * k + 1) * 1046) % 50 == 0 then
      let n := 1046 * (2 * k + 1) / 5
      out := arr [toJson n, toJson (kcalServing n), toJson (roundHalfUp ((n : ℚ) / 418.4))] :: out
  return out.reverse

def kcalPer100 (n g : ℕ) : ℤ :=
  roundHalfUp (fl (fl (fl (fl ((n : ℚ) / 100) / fl (4184 / 1000)) * fl ((g : ℚ) / 10)) / 100))

def kjGrams : List Json := Id.run do
  let mut out := []
  for i in (List.range' 1 3800 : List ℕ) do
    let js : List ℕ := if i % 523 == 0 then List.range' 1 2000 else [523, 1046, 1569]
    for j in js do
      let n := 100 * i
      let g := 10 * j
      if (2 * n * g) % 836800 == 418400 && n * g ≤ 3000 * 418400 then
        out := arr [toJson n, toJson g, toJson (kcalPer100 n g),
          toJson (roundHalfUp ((n * g : ℕ) / (418400 : ℚ)))] :: out
  return out.reverse

def kgPerLb : ℚ := fl (45359237 / 100000000)

def peerShown (a : ℚ) : ℤ := roundHalfUp (fl (fl (a * kgPerLb) / kgPerLb))

def ulpAt (x : ℚ) : ℚ := 2 ^ (Int.log 2 |x| - 52)

def peer : List Json := Id.run do
  let mut out := []
  for j in List.range' 50 950 do
    let t : ℚ := j + 1 / 2
    for i in List.range 9 do
      let a := fl (fl t + ((i : ℤ) - 4 : ℤ) * ulpAt t)
      out := arr [bits a, toJson (peerShown a), toJson (roundHalfUp (shortest a))] :: out
  return out.reverse

def fiveRm : List Json := (List.range 2001).map fun (f : ℕ) =>
  arr [toJson f, toJson (round5 (fl ((f : ℚ) * fl (85 / 100)))), toJson (round5 (fl ((f : ℚ) * fl (65 / 100)))),
    toJson (exactRound5 ((f : ℚ) * 85 / 100)), toJson (exactRound5 ((f : ℚ) * 65 / 100))]

def warmup : List Json := Id.run do
  let mut out := []
  for w in (List.range 2001 : List ℕ) do
    for f in ([4, 6, 8] : List ℕ) do
      let d := round5 (fl ((w : ℚ) * fl ((f : ℚ) / 10)))
      let x := exactRound5 ((w : ℚ) * f / 10)
      out := arr [toJson w, toJson f, toJson d, toJson x] :: out
  return out.reverse

def suggest (e : ℚ) (reps : ℕ) (rir : ℚ) : ℤ :=
  round5 (fl (e / fl (1 + fl (fl ((reps : ℚ) + rir) / 30))))

def suggestCases : List Json := Id.run do
  let mut out := []
  for reps in List.range' 1 12 do
    for ri in [2, 3] do
      let rir : ℚ := (ri : ℕ)
      let k : ℚ := 1 + (reps + rir) / 30
      for m in List.range 120 do
        let t : ℚ := (5 * m + 5 / 2) * k
        for i in List.range 3 do
          let e := fl (fl t + ((i : ℤ) - 1 : ℤ) * ulpAt t)
          out := arr [bits e, toJson reps, toJson ri, toJson (suggest e reps rir),
            toJson (exactRound5 (shortest e / k))] :: out
  return out.reverse

def waterGoal (b lift cardio : ℕ) : ℤ :=
  let base := fl (fl (fl ((b : ℚ) / 10) * kgPerLb) * 30)
  let act := fl (fl ((lift * 500 + cardio * 1000 : ℕ) : ℚ) / 3600)
  let ml := fl (base + min act 2000)
  max 500 (min 8000 (roundHalfUp (fl (ml / 100)) * 100))

def waterExact (b lift cardio : ℕ) : ℤ :=
  let ml : ℚ := (b : ℚ) / 10 * (45359237 / 100000000) * 30 + min (((lift * 500 + cardio * 1000 : ℕ) : ℚ) / 3600) 2000
  max 500 (min 8000 (roundHalfUp (ml / 100) * 100))

def water : List Json := Id.run do
  let mut out := []
  for b in List.range' 500 9501 do
    for (l, c) in [(0, 0), (3600, 0), (1800, 0), (0, 1800), (5400, 2700)] do
      let d := waterGoal b l c
      let x := waterExact b l c
      if d != x || b % 37 == 0 then out := arr [toJson b, toJson l, toJson c, toJson d, toJson x] :: out
  return out.reverse

def cardioKcal (met : ℚ) (b s : ℕ) : ℤ :=
  let k := fl (fl (fl (fl (fl met * fl ((b : ℚ) / 10)) * kgPerLb) * s) / 3600)
  roundHalfUp (fl (k / 10)) * 10

def cardioExact (met : ℚ) (b s : ℕ) : ℤ :=
  roundHalfUp (met * ((b : ℚ) / 10) * (45359237 / 100000000) * s / 3600 / 10) * 10

def cardio : List Json := Id.run do
  let mut out := []
  for m in ([35, 50, 70, 80, 98, 110] : List ℕ) do
    for b in (List.range 201).map (fun i : ℕ => 1000 + 10 * i) do
      for s in (List.range 120).map (fun (i : ℕ) => 60 * (i + 1)) do
        let met : ℚ := (m : ℚ) / 10
        let d := cardioKcal met b s
        let x := cardioExact met b s
        if d != x || (b + s) % 97 == 0 then out := arr [toJson m, toJson b, toJson s, toJson d, toJson x] :: out
  return out.reverse

def perWeek : List Json := Id.run do
  let mut out := []
  for days in List.range' 1 31 do
    for n in List.range (days + 1) do
      let c := fl (fl ((n : ℚ) * 7) / days)
      out := arr [toJson n, toJson days, toJson (javaFixed c 1), toJson (exactFixed ((n * 7 : ℕ) / (days : ℚ)) 1)] :: out
  return out.reverse

def ratio : List Json := Id.run do
  let mut out := []
  for e in List.range' 20 600 do
    for b in (List.range 151).map (fun i : ℕ => 1000 + 10 * i) do
      if (2 * 1000 * e) % b == 0 && ((2 * 1000 * e) / b) % 2 == 1 then
        let c := fl ((e : ℚ) / fl ((b : ℚ) / 10))
        out := arr [toJson e, toJson b, toJson (javaFixed c 2), toJson (exactFixed ((10 * e : ℕ) / (b : ℚ)) 2)] :: out
  return out.reverse

def typed : List Json := Id.run do
  let mut out := []
  for n in (List.range 9501).map (fun (i : ℕ) => 5000 + 10 * i + 5) do
    let d := roundHalfUp (fl (fl ((n : ℚ) / 100) * 10))
    let x := roundHalfUp ((n : ℚ) / 10)
    out := arr [toJson n, toJson d, toJson x] :: out
  return out.reverse

def quantize (v : ℚ) : ℤ :=
  ⌊fl32 (fl (fl32 (fl (fl32 (fl32 (fl v)) * 255)) + 1 / 2))⌋

def alpha : List Json := (List.range 1001).map fun (k : ℕ) =>
  let v : ℚ := (k : ℚ) / 1000
  arr [toJson k, toJson (quantize v), toJson (roundHalfUp (v * 255))]

def margin : List Json := Id.run do
  let mut out := []
  for w in (List.range' 1 100 : List ℕ).map (5 * ·) do
    for k in (List.range' (w / 10) (3 * w / 10 + 1) : List ℕ) do
      let t : ℚ := (5 * k + 5 / 2) / w
      for i in (List.range 3 : List ℕ) do
        let m := fl (fl t + ((i : ℤ) - 1 : ℤ) * ulpAt t)
        out := arr [toJson w, bits m, toJson (round5 (fl ((w : ℚ) * m))), toJson (exactRound5 (w * shortest m))] :: out
  return out.reverse

def parentRatio : List Json := Id.run do
  let mut out := []
  for j in (List.range' 1 200 : List ℕ) do
    for r in (List.range' 1 300 : List ℕ) do
      if (j * r) % 100 == 50 then
        let w := 5 * j
        out := arr [toJson w, toJson r, toJson (round5 (fl ((w : ℚ) * fl ((r : ℚ) / 100)))),
          toJson (exactRound5 ((w * r : ℕ) / (100 : ℚ)))] :: out
  return out.reverse

def peerTenths : List Json := Id.run do
  let mut out := []
  for j in (List.range' 500 9500 : List ℕ) do
    let t : ℚ := ((2 * j + 1 : ℕ) : ℚ) / 20
    for i in (List.range 3 : List ℕ) do
      let a := fl (fl t + ((i : ℤ) - 1 : ℤ) * ulpAt t)
      out := arr [bits a, toJson (javaFixed (fl (fl (a * kgPerLb) / kgPerLb)) 1), toJson (exactFixed (shortest a) 1)] :: out
  return out.reverse

def vectors : Json := Json.mkObj [
  ("epleyWhole", arr epleyWhole), ("epleyBodyweight", arr epleyBw), ("weightField", arr weightField),
  ("average", arr average), ("kjServing", arr kj), ("kjGrams", arr kjGrams), ("peer", arr peer),
  ("fiveRm", arr fiveRm), ("warmup", arr warmup), ("suggest", arr suggestCases), ("water", arr water),
  ("cardio", arr cardio), ("perWeek", arr perWeek), ("ratio", arr ratio), ("typed", arr typed),
  ("alpha", arr alpha), ("margin", arr margin), ("parentRatio", arr parentRatio),
  ("peerTenths", arr peerTenths), ("factors", arr (factors.map toJson))]

end Repsilon.Float.Cases
