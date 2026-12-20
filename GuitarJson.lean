import LeanGuitar.GuitarOptimization
import Lean.Data.Json

open LeanGuitar.Fretboard LeanGuitar.Phrases LeanGuitar.Optimization
open Lean (Json toJson)

namespace GuitarJson

def configs : List Config :=
  [.c11, .c12, .c13, .c14, .c21, .c22, .c23, .c24,
   .c31, .c32, .c33, .c34, .c41, .c42, .c43, .c44,
   .c51, .c52, .c53, .c54]

def configName (c : Config) : String :=
  let (box, s) := configIndices c
  s!"c{box + 1}{s + 1}"

def fingerName : Finger → String
  | .index => "index"
  | .pinky => "pinky"
  | .openString => "openString"

def noteJson (f : FingeredNote) : Json :=
  Json.mkObj [
    ("string", toJson (stringNumber f.note.guitarString)),
    ("fret", toJson f.note.fret),
    ("finger", toJson (fingerName f.finger)),
    ("position", toJson f.hand.position)]

-- 演奏順を維持し、運指とコストは GuitarOptimization の結果から直接取得する。
def objective (shiftOnly : Bool) : Cost :=
  if shiftOnly then shiftCost else fingeringCost

def phraseJson (shiftOnly : Bool) (c : Config) (p : List FingeredNote) : Json :=
  Json.mkObj [
    ("version", toJson (2 : Nat)),
    ("config", toJson (configName c)),
    ("length", toJson p.length),
    ("mode", toJson (if shiftOnly then "shift-only" else "combined")),
    ("cost", toJson (objective shiftOnly p)),
    ("shiftCost", toJson (shiftCost p)),
    ("repetitionCost", toJson (repetitionCost p)),
    ("notes", Json.arr (p.map noteJson).toArray)]

def usage : IO UInt32 := do
  IO.eprintln "Usage: guitar-json c<1-5><1-4> <positive length> [--shift-only]"
  return 2

end GuitarJson

open GuitarJson

def main (args : List String) : IO UInt32 := do
  let (params, shiftOnly) := match args with
    | [c, n, "--shift-only"] => ([c, n], true)
    | _ => (args, false)
  let [name, count] := params | return ← usage
  let some c := configs.find? (fun x => configName x == name) | return ← usage
  let some n := count.toNat? | return ← usage
  if n == 0 then return ← usage
  match generateOptimal (objective shiftOnly) c n with
  | none =>
    IO.eprintln s!"No valid phrase for {name} with {n} notes."
    return 1
  | some p =>
    IO.println (phraseJson shiftOnly c p).compress
    return 0
