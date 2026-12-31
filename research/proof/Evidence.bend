import Base

# Keep the packed scalar count even except while a high surrogate is pending.
def transition(full: Bool, pending: Bool, high: Bool, low: Bool, s: U32) -> U32:
  match full pending high low:
    case True{} _ _ _:
      131075
    case False{} True{} _ True{}:
      (s + 1 : U32)
    case False{} True{} _ False{}:
      131075
    case False{} False{} True{} _:
      (s + 1 : U32)
    case False{} False{} False{} True{}:
      131075
    case False{} False{} False{} False{}:
      (s + 2 : U32)

def advance(+s: U32, +u: U32) -> U32:
  high = U32.is_ge(u, 55296) && U32.is_lt(u, 56320)
  low = U32.is_ge(u, 56320) && U32.is_lt(u, 57344)
  transition(U32.is_ge(s, 131072), U32.is_eq((s % 2 : U32), 1), high, low, s)

def decision(keep: Bool, bad: Bool, fresh: Bool, same: Bool, s: U32, e: U32) -> U32:
  match keep bad fresh same:
    case True{} _ _ _:
      s
    case False{} True{} _ _:
      (s .|. 1 : U32)
    case False{} False{} True{} _:
      (e * 2 + s : U32)
    case False{} False{} False{} True{}:
      s
    case False{} False{} False{} False{}:
      2

def combine(+s: U32, +e: U32) -> U32:
  keep = U32.is_eq(s, 2) || U32.is_eq(e, 0)
  decision(keep, U32.is_eq(e, 1), U32.is_lt(s, 2), U32.is_eq((s / 2 : U32), e), s, e)

def empty() -> List<U32>:
  Nil{}

def push(x: U32, xs: List<U32>) -> List<U32>:
  Con{x, xs}

def finish(pending: Bool, s: U32) -> U32:
  match pending:
    case True{}:
      131075
    case False{}:
      s

def positions(xs: List<U32>, +s: U32) -> U32:
  match xs:
    case Nil{}:
      finish(U32.is_eq((s % 2 : U32), 1), s)
    case Con{x, rest}:
      positions(rest, advance(s, x))

def decisions(xs: List<U32>, s: U32) -> U32:
  match xs:
    case Nil{}:
      s
    case Con{x, rest}:
      decisions(rest, combine(s, x))
