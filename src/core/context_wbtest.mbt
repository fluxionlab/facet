///|
test "DEF-02 whitebox tri-backend: with_context_env isolates from active caller provider stack" {
  let theme : Context[String] = create_context("light")
  let level : Context[Int32] = create_context(0)

  let level9_frame : ContextFrame = {
    push: fn() { level.stack.push(9) },
    pop: fn() { ignore(level.stack.pop()) },
    parent: None,
  }

  let observed : Array[String] = []
  theme.with_value("dark", () => {
    level.with_value(2, () => {
      observed.push(
        "caller_before:" + theme.get() + ":" + level.get().to_string(),
      )
      // Re-entering an unprovided target (None) MUST NOT leak caller's theme="dark" or level=2!
      with_context_env(None, () => {
        observed.push(
          "reenter_none:" + theme.get() + ":" + level.get().to_string(),
        )
      })
      // Re-entering a partial target (only level=9) MUST NOT leak caller's theme="dark"!
      with_context_env(Some(level9_frame), () => {
        observed.push(
          "reenter_partial:" + theme.get() + ":" + level.get().to_string(),
        )
      })
      // After re-entry returns, caller's context MUST be fully restored!
      observed.push(
        "caller_after:" + theme.get() + ":" + level.get().to_string(),
      )
    })
  })
  assert_eq(theme.stack_depth(), 0)
  assert_eq(level.stack_depth(), 0)
  assert_eq(observed, [
    "caller_before:dark:2", "reenter_none:light:0", "reenter_partial:light:9", "caller_after:dark:2",
  ])
}
