///|
/// Pure MoonBit, tri-backend (`js` / `native` / `wasm-gc`) type-safe Context.
///
/// Uses an explicit stack per `Context[T]` instance paired with lightweight
/// mount-time `ContextFrame` closures (zero `extern "js"`, zero `Any`, zero
/// `hostPath` ancestor chain).
pub struct Context[T] {
  default_value : T
  priv stack : Array[T]
}

///|
/// Creates a new `Context[T]` with `default_value` returned whenever no
/// enclosing `Context::provide` is active.
pub fn[T] create_context(default_value : T) -> Context[T] {
  { default_value, stack: [], }
}

///|
/// Returns the default value of this context.
pub fn[T] Context::default_value(self : Context[T]) -> T {
  self.default_value
}

///|
/// Reads the nearest enclosing provided value in O(1), falling back to
/// `default_value` when no provider is active.
pub fn[T] Context::get(self : Context[T]) -> T {
  let len = self.stack.length()
  if len == 0 {
    self.default_value
  } else {
    self.stack[len - 1]
  }
}

///|
/// Returns the current active nesting depth on this context's stack.
/// Outside mounting/recomputing, this is strictly `0`.
pub fn[T] Context::stack_depth(self : Context[T]) -> Int32 {
  self.stack.length()
}

///|
/// Synchronously executes `f` with `value` pushed onto this context's stack,
/// updating the active `ContextFrame` chain and guaranteeing pop via `defer`.
pub fn[T, R] Context::with_value(
  self : Context[T],
  value : T,
  f : () -> R raise?,
) -> R raise? {
  push_context_frame(
    fn() { self.stack.push(value) },
    fn() { ignore(self.stack.pop()) },
    _frame => f(),
  )
}

///|
/// Top-level helper reading the nearest enclosing value of `ctx` in O(1).
pub fn[T] use_context(ctx : Context[T]) -> T {
  ctx.get()
}

///|
/// Host-decoupled blueprint representing a `Context::provide` scope over `child`.
/// Stores only typed push/pop closures and the child `ViewNode`.
pub(all) struct ContextProviderBlueprint {
  push : () -> Unit
  pop : () -> Unit
  child : ViewNode
}

///|
/// Wraps `child` in a `ViewNode::ContextProvider` supplying `value` to `child`
/// and all descendants (including delayed `FunctionHost` / `RxListHost` / `lazy`
/// recomputations).
pub fn[T] Context::provide(
  self : Context[T],
  value : T,
  child : ViewNode,
) -> ViewNode {
  ViewNode::ContextProvider({
    push: fn() { self.stack.push(value) },
    pop: fn() { ignore(self.stack.pop()) },
    child,
  })
}

///|
/// Convenience overload of `Context::provide` accepting an `ElementBuilder`.
pub fn[T] Context::provide_el(
  self : Context[T],
  value : T,
  builder : ElementBuilder,
) -> ViewNode {
  self.provide(value, builder.to_view())
}

///|
/// Immutable linked frame allocated ONLY when mounting a `ContextProvider`
/// or calling `Context::with_value` (zero allocation on ordinary elements and
/// components; NOT a `hostPath`).
priv struct ContextFrame {
  push : () -> Unit
  pop : () -> Unit
  parent : ContextFrame?
}

///|
/// Single source of truth for the currently active `ContextFrame` chain on the
/// call stack. At every instant, all `Context[T].stack` contents are isomorphic
/// to `active_context_state.current` pushed outermost -> innermost.
priv struct ActiveContextState {
  mut current : ContextFrame?
}

///|
let active_context_state : ActiveContextState = { current: None, }

///|
/// Collects a `ContextFrame` chain from innermost to outermost.
fn collect_context_frames(env : ContextFrame?) -> Array[ContextFrame] {
  let frames : Array[ContextFrame] = []
  let mut cur = env
  while cur is Some(fr) {
    frames.push(fr)
    cur = fr.parent
  }
  frames
}

///|
/// Pushes a single `ContextFrame` onto both its `Context[T]` stack and
/// `active_context_state`, restoring both via `defer` on exit.
fn[R] push_context_frame(
  push : () -> Unit,
  pop : () -> Unit,
  f : (ContextFrame) -> R raise?,
) -> R raise? {
  let prev = active_context_state.current
  let frame : ContextFrame = { push, pop, parent: prev, }
  push()
  active_context_state.current = Some(frame)
  defer {
    active_context_state.current = prev
    pop()
  }
  f(frame)
}

///|
/// Switches the active `Context` environment strictly to `env` (completely
/// isolating from any caller `ContextProvider` frames currently on the call
/// stack), executes `f`, and restores the caller's exact `Context` stack via
/// `defer`.
///
/// Fast path: when both current active env and target `env` are `None`,
/// executes `f()` directly with zero allocations.
fn[R] with_context_env(env : ContextFrame?, f : () -> R raise?) -> R raise? {
  let prev = active_context_state.current
  if prev is None && env is None {
    return f()
  }
  let prev_frames = collect_context_frames(prev)
  let plen = prev_frames.length()
  // Unwind active caller frames innermost -> outermost so no caller Context leaks.
  for i = 0; i < plen; i = i + 1 {
    (prev_frames[i].pop)()
  }
  let target_frames = collect_context_frames(env)
  let tlen = target_frames.length()
  // Replay target frames outermost -> innermost.
  for i = tlen - 1; i >= 0; i = i - 1 {
    (target_frames[i].push)()
  }
  active_context_state.current = env
  defer {
    // Unwind target frames innermost -> outermost.
    for i = 0; i < tlen; i = i + 1 {
      (target_frames[i].pop)()
    }
    // Restore caller frames outermost -> innermost.
    for i = plen - 1; i >= 0; i = i - 1 {
      (prev_frames[i].push)()
    }
    active_context_state.current = prev
  }
  f()
}
