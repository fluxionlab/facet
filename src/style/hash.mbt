///|
/// Prefix shared by all content-addressed stylesheet class names (`axs-...`).
pub const CONTENT_STYLE_ID_PREFIX : String = "axs-"

///|
/// Computes the 53-bit deterministic `cyrb53` content hash over `str`'s UTF-16
/// code units using pure fixed-width `UInt` / `UInt64` arithmetic.
///
/// Produces bit-identical results across `js`, `native`, and `wasm-gc` backends
/// and matches the JS `cyrb53` reference implementation.
pub fn hash_style_content_u64(str : String) -> UInt64 {
  let mut h1 : UInt32 = 0xdeadbeefU
  let mut h2 : UInt32 = 0x41c6ce57U
  let len = str.length()
  for i = 0; i < len; i = i + 1 {
    let ch : UInt32 = str.code_unit_at(i).to_uint()
    h1 = (h1 ^ ch) * 2654435761U
    h2 = (h2 ^ ch) * 1597334677U
  }
  h1 = (h1 ^ (h1 >> 16)) * 2246822507U
  h1 = h1 ^ ((h2 ^ (h2 >> 13)) * 3266489909U)
  h2 = (h2 ^ (h2 >> 16)) * 2246822507U
  h2 = h2 ^ ((h1 ^ (h1 >> 13)) * 3266489909U)
  let high : UInt64 = (h2 & 2097151U).to_uint64()
  let low : UInt64 = h1.to_uint64()
  (high << 32) | low
}

///|
fn encode_base36_u64(value : UInt64) -> String {
  if value == 0UL {
    return "0"
  }
  let digits : Array[Char] = []
  let mut n = value
  while n > 0UL {
    let rem = (n % 36UL).to_int()
    let ch = if rem < 10 {
      (48 + rem).unsafe_to_char()
    } else {
      (87 + rem).unsafe_to_char()
    }
    digits.push(ch)
    n = n / 36UL
  }
  let len = digits.length()
  let buf = StringBuilder(capacity=len)
  for i = len - 1; i >= 0; i = i - 1 {
    buf.write_char(digits[i])
  }
  buf.to_string()
}

///|
/// Computes the lowercase base-36 53-bit `cyrb53` content hash of `str`.
pub fn hash_style_content(str : String) -> String {
  encode_base36_u64(hash_style_content_u64(str))
}

///|
/// Builds the deterministic content-addressed class name for `signature` and
/// `order_tier`: `axs-<hash53>F<tier>` (or `axs-<hash53>F_<abs>` for negative tiers).
pub fn content_style_id(signature : String, order_tier~ : Int32 = 0) -> String {
  let hash = hash_style_content(signature)
  if order_tier >= 0 {
    CONTENT_STYLE_ID_PREFIX + hash + "F" + order_tier.to_string()
  } else {
    let abs_tier = -order_tier.to_int64()
    CONTENT_STYLE_ID_PREFIX + hash + "F_" + abs_tier.to_string()
  }
}
