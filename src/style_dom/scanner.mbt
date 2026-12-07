///|
fn is_style_id_char(cu : UInt16) -> Bool {
  (cu >= 48 && cu <= 57) || // '0'-'9'
  (cu >= 65 && cu <= 90) || // 'A'-'Z'
  (cu >= 97 && cu <= 122) || // 'a'-'z'
  cu == 95 || // '_'
  cu == 45 // '-'
}

///|
fn is_css_ident_char(cu : UInt16) -> Bool {
  is_style_id_char(cu) || cu >= 128
}

///|
fn ascii_lower_cu(cu : UInt16) -> UInt16 {
  if cu >= 65 && cu <= 90 {
    cu + 32
  } else {
    cu
  }
}

///|
fn matches_unquoted_url_open(css : String, idx : Int32, len : Int32) -> Bool {
  if idx + 3 >= len {
    return false
  }
  if idx > 0 && is_css_ident_char(css.code_unit_at(idx - 1)) {
    return false
  }
  ascii_lower_cu(css.code_unit_at(idx)) == 117 && // 'u'
  ascii_lower_cu(css.code_unit_at(idx + 1)) == 114 && // 'r'
  ascii_lower_cu(css.code_unit_at(idx + 2)) == 108 && // 'l'
  css.code_unit_at(idx + 3) == 40 // '('
}

///|
fn is_ascii_ws(cu : UInt16) -> Bool {
  cu == 32 || cu == 9 || cu == 10 || cu == 13 || cu == 12
}

///|
/// Lexically safe scanner that extracts unique content-addressed class names
/// matching `axs-[0-9a-zA-Z_-]+` from CSS class selectors in `<style data-facet-ssr>`
/// content, skipping CSS string literals (`"..."`, `'...'` with `\` escapes),
/// `/* ... */` comments, backslash escapes, and unquoted `url(...)` payloads.
pub fn scan_ssr_style_classes(css_text : String) -> Array[String] {
  let len = css_text.length()
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let mut i : Int32 = 0
  while i < len {
    let cu = css_text.code_unit_at(i)
    // Skip CSS block comments: /* ... */
    if cu == 47 && i + 1 < len && css_text.code_unit_at(i + 1) == 42 {
      i = i + 2
      while i < len {
        if css_text.code_unit_at(i) == 42 &&
          i + 1 < len &&
          css_text.code_unit_at(i + 1) == 47 {
          i = i + 2
          break
        }
        i = i + 1
      }
      continue
    }
    // Skip quoted string literals with backslash escapes
    if cu == 34 || cu == 39 {
      let quote = cu
      i = i + 1
      while i < len {
        let ch = css_text.code_unit_at(i)
        if ch == 92 {
          i = i + 2
          continue
        }
        if ch == quote {
          i = i + 1
          break
        }
        i = i + 1
      }
      continue
    }
    // Skip CSS backslash escape outside strings/comments
    if cu == 92 {
      i = i + 2
      continue
    }
    // Skip unquoted url(...) payloads so filenames like `foo.axs-bar.png` are not claimed
    if matches_unquoted_url_open(css_text, i, len) {
      let mut j = i + 4
      while j < len && is_ascii_ws(css_text.code_unit_at(j)) {
        j = j + 1
      }
      if j < len {
        let next = css_text.code_unit_at(j)
        if next == 34 || next == 39 {
          // Quoted url("...") — advance to opening quote and let string scanner skip it
          i = j
          continue
        }
        // Unquoted url(...) — scan until unescaped ')'
        while j < len {
          let ch = css_text.code_unit_at(j)
          if ch == 92 {
            j = j + 2
            continue
          }
          if ch == 41 {
            j = j + 1
            break
          }
          j = j + 1
        }
        i = j
        continue
      }
    }
    // Match class selector `.axs-[0-9a-zA-Z_-]+`
    if cu == 46 && // '.'
      i + 5 < len &&
      css_text.code_unit_at(i + 1) == 97 && // 'a'
      css_text.code_unit_at(i + 2) == 120 && // 'x'
      css_text.code_unit_at(i + 3) == 115 && // 's'
      css_text.code_unit_at(i + 4) == 45 && // '-'
      is_style_id_char(css_text.code_unit_at(i + 5)) {
      let start = i + 1
      let mut end = i + 6
      while end < len && is_style_id_char(css_text.code_unit_at(end)) {
        end = end + 1
      }
      let cls = css_text[start:end].to_owned()
      if !seen.contains(cls) {
        seen[cls] = true
        out.push(cls)
      }
      i = end
      continue
    }
    i = i + 1
  }
  out
}
