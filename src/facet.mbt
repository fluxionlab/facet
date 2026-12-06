///|
/// Package version of `fluxionlab/facet`.
pub fn version() -> String {
  "0.1.0"
}

///|
/// Underlying `fluxionlab/delta` kernel version linked into `facet`.
pub fn delta_version() -> String {
  @delta.version()
}
