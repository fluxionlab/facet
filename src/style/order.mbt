///|
/// Deterministic stylesheet cascade ordering tuple aligned 1:1 with
/// `src/ssr/ssr.mbt::compare_style_entries`: `(order_tier, order_sub, order_key, class_name)`.
#derive(Eq, Debug)
pub(all) struct StyleSheetOrder {
  order_tier : Int32
  order_sub : Int32
  order_key : String
  class_name : String
}

///|
/// Extracts the cascade ordering tuple from a `@core.StyleSheetEntry`.
pub fn style_sheet_order(entry : @core.StyleSheetEntry) -> StyleSheetOrder {
  {
    order_tier: entry.order_tier,
    order_sub: entry.order_sub,
    order_key: entry.order_key,
    class_name: entry.class_name,
  }
}

///|
/// Total deterministic comparator over `StyleSheetOrder`:
/// 1. lower `order_tier` comes before higher `order_tier` (higher tier wins);
/// 2. `order_sub = 0` (direct declarations / animation) comes before `order_sub = 1`
///    (purely nested rules), preserving parent nested precedence at equal specificity;
/// 3. lexicographic `order_key`;
/// 4. lexicographic `class_name`.
pub fn compare_style_sheet_order(
  a : StyleSheetOrder,
  b : StyleSheetOrder,
) -> Int32 {
  if a.order_tier != b.order_tier {
    return if a.order_tier < b.order_tier { -1 } else { 1 }
  }
  if a.order_sub != b.order_sub {
    return if a.order_sub < b.order_sub { -1 } else { 1 }
  }
  let key_cmp = a.order_key.compare(b.order_key)
  if key_cmp != 0 {
    return key_cmp
  }
  a.class_name.compare(b.class_name)
}

///|
/// Total deterministic comparator directly over `@core.StyleSheetEntry`.
pub fn compare_entries(
  a : @core.StyleSheetEntry,
  b : @core.StyleSheetEntry,
) -> Int32 {
  compare_style_sheet_order(style_sheet_order(a), style_sheet_order(b))
}
