///|
/// Pure deterministic 32-bit PRNG (Mulberry32) with zero dependency on host
/// clocks or `Math.random()`. Identical across JS, native, and wasm-gc targets.
pub struct DetPrng {
  priv mut state : UInt32
}

///|
/// Creates a new deterministic PRNG from `seed`.
pub fn DetPrng::new(seed : UInt32) -> DetPrng {
  { state: seed, }
}

///|
/// Advances the PRNG and returns the next pseudo-random `UInt32`.
pub fn DetPrng::next_u32(self : DetPrng) -> UInt32 {
  self.state = self.state + 0x6D2B_79F5U
  let mut t = self.state
  t = (t ^ (t >> 15)) * (t | 1U)
  t = t ^ (t + (t ^ (t >> 7)) * (t | 61U))
  t ^ (t >> 14)
}

///|
/// Returns a deterministic integer in `[0, bound)`. Returns `0` when `bound <= 1`.
pub fn DetPrng::next_int(self : DetPrng, bound : Int32) -> Int32 {
  if bound <= 1 {
    return 0
  }
  (self.next_u32() % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Returns a deterministic integer in `[min_inclusive, max_inclusive]`.
pub fn DetPrng::next_range(
  self : DetPrng,
  min_inclusive : Int32,
  max_inclusive : Int32,
) -> Int32 {
  if max_inclusive <= min_inclusive {
    return min_inclusive
  }
  min_inclusive + self.next_int(max_inclusive - min_inclusive + 1)
}

///|
/// Returns a deterministic boolean.
pub fn DetPrng::next_bool(self : DetPrng) -> Bool {
  (self.next_u32() & 1U) == 1U
}

///|
/// Builds a deterministic Fisher-Yates permutation moves array `[(old, new)]`
/// suitable for `@delta.RxList::reorder`.
pub fn DetPrng::make_permutation_moves(
  self : DetPrng,
  len : Int32,
) -> Array[(Int32, Int32)] {
  if len <= 1 {
    return []
  }
  let perm : Array[Int32] = Array(capacity=len)
  for i = 0; i < len; i = i + 1 {
    perm.push(i)
  }
  for i = len - 1; i > 0; i = i - 1 {
    let j = self.next_int(i + 1)
    let tmp = perm[i]
    perm[i] = perm[j]
    perm[j] = tmp
  }
  let moves : Array[(Int32, Int32)] = []
  for old_idx = 0; old_idx < len; old_idx = old_idx + 1 {
    let new_idx = perm[old_idx]
    if old_idx != new_idx {
      moves.push((old_idx, new_idx))
    }
  }
  moves
}
