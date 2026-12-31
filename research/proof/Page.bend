import Base
import ./Evidence.bend as E

def flag(line: Bool, colon: Bool) -> U32:
  match line colon:
    case True{} _:
      262144
    case False{} True{}:
      524288
    case False{} False{}:
      0

def delimiter(+u: U32) -> U32:
  line = (U32.is_ge(u, 10) && U32.is_le(u, 13)) || U32.is_eq(u, 133) || U32.is_eq(u, 8232) || U32.is_eq(u, 8233)
  flag(line, U32.is_eq(u, 58) || U32.is_eq(u, 65306))

# Return reversed marks so the walk is tail recursive.
def page(xs: List<U32>, s: U32, marks: List<U32>) -> List<U32>:
  match xs:
    case Nil{}:
      marks
    case Con{+x, rest}:
      +next = E.advance(s, x)
      page(rest, next, Con{(next + delimiter(x) : U32), marks})
