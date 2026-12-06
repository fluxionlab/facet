///|
/// Strongly-typed mutable reference cell holding an optional DOM element or component handle.
pub struct Ref[T] {
  mut current : T?
}

///|
/// Creates an empty `Ref[T]` initialized to `None`.
pub fn[T] create_ref() -> Ref[T] {
  { current: None, }
}

///|
/// Returns the current value of this `Ref[T]`.
pub fn[T] Ref::get(self : Ref[T]) -> T? {
  self.current
}

///|
/// Sets the current value of this `Ref[T]`.
pub fn[T] Ref::set(self : Ref[T], value : T?) -> Unit {
  self.current = value
}

///|
/// Strongly-typed reactive reference backed by `@delta.Atom[T?]`.
pub struct RxRef[T] {
  atom : @delta.Atom[T?]
}

///|
/// Creates an empty reactive `RxRef[T]` owned by the active `@delta.OwnerScope` (if any).
pub fn[T] create_rx_ref(rt : @delta.Runtime) -> RxRef[T] {
  // Use custom equality that always notifies on set unless both are None.
  let atom = @delta.atom_with_eq(rt, None, fn(a, b) {
    match (a, b) {
      (None, None) => true
      _ => false
    }
  })
  { atom, }
}

///|
/// Reads the current value of this `RxRef[T]` with dependency tracking.
pub fn[T] RxRef::get(self : RxRef[T]) -> T? {
  self.atom.get()
}

///|
/// Reads the current value of this `RxRef[T]` without dependency tracking.
pub fn[T] RxRef::peek(self : RxRef[T]) -> T? {
  self.atom.peek()
}

///|
/// Updates the current value of this `RxRef[T]`.
pub fn[T] RxRef::set(self : RxRef[T], value : T?) -> Unit {
  self.atom.set(value)
}

///|
/// Disposes the underlying `@delta.Atom[T?]`.
pub fn[T] RxRef::dispose(self : RxRef[T]) -> Unit {
  self.atom.dispose()
}
