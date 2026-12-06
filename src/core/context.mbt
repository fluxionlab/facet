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
/// guaranteeing pop via `defer` on exit.
pub fn[T, R] Context::with_value(
  self : Context[T],
  value : T,
  f : () -> R raise?,
) -> R raise? {
  self.stack.push(value)
  defer ignore(self.stack.pop())
  f()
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
/// (zero allocation on ordinary elements and components; NOT a `hostPath`).
priv struct ContextFrame {
  push : () -> Unit
  pop : () -> Unit
  parent : ContextFrame?
}

///|
/// Replays a captured `ContextFrame` chain from outermost to innermost before
/// executing `f`, and pops in exact reverse order via `defer`.
fn[R] with_context_env(env : ContextFrame?, f : () -> R) -> R {
  match env {
    None => f()
    Some(frame) => {
      let frames : Array[ContextFrame] = []
      let mut cur : ContextFrame? = Some(frame)
      while cur is Some(fr) {
        frames.push(fr)
        cur = fr.parent
      }
      let len = frames.length()
      for i = len - 1; i >= 0; i = i - 1 {
        (frames[i].push)()
      }
      defer (for i = 0; i < len; i = i + 1 {
        (frames[i].pop)()
      })
      f()
    }
  }
}
