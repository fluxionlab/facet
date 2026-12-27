<p align="center">
  <img src="https://raw.githubusercontent.com/fluxionlab/facet/refs/heads/main/docs/brand/facet.png" alt="facet logo" width="112" height="112">
</p>

<h1 align="center">facet</h1>

<p align="center"><strong>Web interfaces that touch only what changed.</strong></p>

<p align="center">
  A web framework for MoonBit. Your components run once,<br>
  and after that each piece of state updates its own spot on the page.
</p>

<p align="center">
  <a href="#see-it-work">See it work</a> ·
  <a href="#how-fast-is-it">How fast is it?</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="src/guide.mbt.md">Guide</a>
</p>

---

In many frameworks a click re-runs your component, builds a new tree, and compares it with the old one to find out what changed. Then you spend your time on memoization and dependency arrays to make it do less.

facet already knows what changed. A counter is bound to one piece of text, so a new count writes that text. Nothing else runs, and there is nothing to memoize.

## See it work

```mbt check
///|
fn counter(rt : @delta.Runtime) -> @facet.ViewNode {
  let count = @delta.atom(rt, 0)
  let label = @delta.computed(rt, () => "Clicked \{count.get()} times")
  @facet.div()
  ..class("card")
  ..children([
    @facet.p()..rx_text_computed(label) |> @facet.view,
    @facet.button()
    ..text("Click me")
    ..on_click(_ => count.set(count.peek() + 1))
    |> @facet.view,
  ])
  |> @facet.view
}

///|
test "readme: the same component renders on the server" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let page = @facet.render_to_string(rt, counter(rt))
    assert_true(page.html.contains("Clicked 0 times"))
  })
  scope.dispose()
}
```

In the browser, `@facet.create_root(rt, container).render(counter(rt))` puts it on the page.

## What you get

- **Components are plain functions.** No JSX, no compiler plugin, no hook rules. Slots and options are ordinary typed arguments, so a mistake is a compile error.
- **Lists that stay calm.** Add, remove or reorder rows and only those rows move. The rest of the list is left alone.
- **Server rendering included.** Render the same components to HTML, then bring the page to life in the browser. Existing elements are kept, not rebuilt.
- **Styles next to your code.** Hover states, media queries and animations, with generated class names that don't collide.
- **Forms with real types.** Bind inputs, checkboxes and selects straight to your state.
- **Nothing left behind.** Removing a component removes its listeners, effects and styles.

## How fast is it?

In the same class as the frameworks you already trust. We built three realistic apps (a data grid, a large form and a file tree) in facet, Solid 2, Svelte 5 and Vue 3.5, and timed 21 user actions in Chromium:

| | Solid | Svelte | **facet** | Vue |
| --- | ---: | ---: | ---: | ---: |
| Average time, relative to the fastest per action (lower is better) | 1.05× | 1.16× | **1.16×** | 1.22× |
| JavaScript shipped, compressed (Brotli) | 23 KB | 18 KB | **28–47 KB** | 26 KB |

facet was fastest at sorting, removing rows and live updates across a tree. Filtering a big table and download size are where it still has work to do. Every number, and the code behind it, is in [facet-benchmark](https://github.com/fluxionlab/facet-benchmark).

<sub>Geometric mean over 21 actions, 2026-12-09, Apple M5 Ultra, Chromium 159, no CPU throttling. Sizes vary by app.</sub>

## Get started

You need the [MoonBit toolchain](https://www.moonbitlang.com/download/). facet is not on mooncakes.io yet, so add it and its state library, [delta](https://github.com/fluxionlab/delta), as local checkouts. Use this exact delta version, because the current facet does not build with the newest one yet:

```bash
git clone https://github.com/fluxionlab/facet deps/facet
git clone https://github.com/fluxionlab/delta deps/delta
git -C deps/delta checkout d18c9f5
```

Create `moon.work` next to your `moon.mod`:

```text
members = [
  ".",
  "deps/facet",
  "deps/delta",
]
```

Add the dependencies to `moon.mod`, and `"fluxionlab/facet"` and `"fluxionlab/delta"` to the imports in your `moon.pkg`:

```text
import {
  "fluxionlab/facet@0.1.0",
  "fluxionlab/delta@0.1.0",
}
```

The [guide](src/guide.mbt.md) then walks through lists, forms, slots, styles, server rendering and hydration, each with a working example.

## Status

Version 0.1.0. The framework is tested in a real Chromium browser, but the API can still change before 1.0. A router, data fetching and streaming server rendering are not included. [Tell us what you're missing](https://github.com/fluxionlab/facet/issues).

## Part of FluxionLab

One language, [MoonBit](https://www.moonbitlang.com), from the database to the screen. Each project works on its own.

| Project | What it gives you |
| --- | --- |
| [delta](https://github.com/fluxionlab/delta) | State that updates itself, for values and collections |
| **facet** (you are here) | Web apps, without a virtual DOM |
| [basis](https://github.com/fluxionlab/basis) | iOS and Android apps with real native views |
| [prism](https://github.com/fluxionlab/prism) | macOS and Windows desktop apps |
| [axiom](https://github.com/fluxionlab/axiom) | Backends: declare the business rules, keep the data right |
| [layout](https://github.com/fluxionlab/layout) | Flexbox and Grid anywhere, no browser needed |
| [locus](https://github.com/fluxionlab/locus) | 2D scenes that redraw only what changed |
| [headless](https://github.com/fluxionlab/headless) | The hard logic behind lists, trees, text and popovers |
| [facet-benchmark](https://github.com/fluxionlab/facet-benchmark) | facet measured against Solid, Vue and Svelte |

## License

Apache-2.0
