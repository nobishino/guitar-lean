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

-- 評価関数は生成器内部に閉じ、JSONには演奏情報だけを出す。
def objective (shiftOnly : Bool) : Cost :=
  if shiftOnly then shiftCost else fingeringCost

def phraseJson (c : Config) (p : List FingeredNote) : Json :=
  Json.mkObj [
    ("version", toJson (3 : Nat)),
    ("config", toJson (configName c)),
    ("length", toJson p.length),
    ("notes", Json.arr (p.map noteJson).toArray)]

/-- Cから半音順。レンダラーの --root と共通の表記。 -/
def roots : List String :=
  ["c", "cs", "d", "eb", "e", "f", "fs", "g", "gs", "a", "bb", "b"]

def parseKey (name : String) : Option Key :=
  let pc := roots.idxOf name
  if h : pc < 12 then some ⟨pc, h⟩ else none

def usage : IO UInt32 := do
  IO.eprintln "Usage: guitar-json c<1-5><1-4> <positive length> [--root KEY] [--shift-only | --example]"
  IO.eprintln "KEY: c cs d eb e f fs g gs a bb b (default bb). --example requires length 13."
  return 2

end GuitarJson

open GuitarJson

def main (args : List String) : IO UInt32 := do
  let name :: count :: flags := args | return ← usage
  let (root, mode) := match flags with
    | "--root" :: r :: rest => (r, rest)
    | [flag, "--root", r] => (r, [flag])
    | _ => ("bb", flags)
  let some key := parseKey root | return ← usage
  let some c := configs.find? (fun x => configName x == name) | return ← usage
  let some n := count.toNat? | return ← usage
  if n == 0 then return ← usage
  if mode == ["--example"] && n == 13 then
    IO.println (phraseJson c (example13 key c)).compress
    return 0
  if !mode.isEmpty && mode != ["--shift-only"] then return ← usage
  match generateOptimal key (objective (!mode.isEmpty)) c n with
  | none =>
    IO.eprintln s!"No valid phrase for {name} with {n} notes."
    return 1
  | some p =>
    IO.println (phraseJson c p).compress
    return 0
