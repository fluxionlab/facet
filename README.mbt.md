# fluxionlab/facet

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/fluxionlab/facet/main/docs/brand/facet-white.png">
  <img src="https://raw.githubusercontent.com/fluxionlab/facet/main/docs/brand/facet.png" alt="facet logo" width="112" height="112">
</picture>

Run-once, zero-VDOM web framework in MoonBit 1.0. Surgical DOM updates driven directly by `@delta` patches, with content-addressed styles, isomorphic SSR (`render_to_string`), and claim-based hydration (`hydrate_root` / `hydrate_root_with_styles`).

Import the root facade package `fluxionlab/facet` (`@facet`) alongside `fluxionlab/delta` (`@delta`) to access view builders, components, contexts, portals, content-addressed CSS, reactive DOM state, SSR, hydration, and retained diagnostics from a single entry point.

## 1. Quick Start: Cascade Builder DSL & `@delta.Atom`

Global static builders assemble host-agnostic `ViewNode` blueprints using MoonBit's `..` cascade operator, binding reactive `@delta.Atom` and `@delta.Computed` values directly to DOM text, attributes, classes, and properties:

```mbt check
///|
test "readme: quick start builder and atom" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let title = @delta.atom(rt, "facet")
    let count = @delta.atom(rt, 1)
    let summary = @delta.computed(rt, () => "\{title.get()} #\{count.get()}")
    let app = @facet.div()
      ..class("card")
      ..children([
        @facet.h1()..rx_text(title) |> @facet.view,
        @facet.p()..rx_text_computed(summary) |> @facet.view,
        @facet.button()
        ..text("Increment")
        ..on_click(_ => count.set(count.peek() + 1))
        |> @facet.view,
      ])
      |> @facet.view
    let initial = @facet.render_to_string(rt, app)
    assert_true(initial.html.contains("class=\"card\""))
    assert_true(initial.html.contains("facet #1"))
    count.set(2)
    let updated = @facet.render_to_string(rt, app)
    assert_true(updated.html.contains("facet #2"))
    // Browser mounting entry point (compile-checked here; runs in Chromium):
    let _mount_browser : (@facet.DomElement) -> @facet.Root = fn(container) {
      let root = @facet.create_root(rt, container)
      root.render(app)
      root
    }
    ignore(_mount_browser)
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
```

## 2. Reactive Lists (`@facet.rx_list` & `@delta.RxList`)

`@facet.rx_list` subscribes directly to `@delta.RxList` patch streams (`Splice`, `SetAt`, `Reorder`, `Clear`, `ReplaceAll`). Single-element rows automatically use the zero-comment `CompactElementHost` fast path, and `@delta.create_single_selection` gives $O(1)$ row highlight updates:

```mbt check
///|
test "readme: reactive list with rx_list and single selection" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let items = @delta.rx_list(rt, ["Alpha", "Beta", "Gamma"])
    let selected : @delta.Atom[String?] = @delta.atom(rt, Some("Beta"))
    let rows = @delta.create_single_selection(items, selected)
    let list_view = @facet.ul()..rx_list(rows, fn(pair) {
        let (label, is_sel) = pair
        @facet.li()..rx_class_toggle("selected", is_sel)..text(label)
        |> @facet.view
      })
      |> @facet.view
    let snap1 = @facet.render_to_string(rt, list_view)
    assert_true(
      snap1.html.contains("<li><!--facet:t-->Alpha<!--facet:/t--></li>"),
    )
    assert_true(
      snap1.html.contains(
        "<li class=\"selected\"><!--facet:t-->Beta<!--facet:/t--></li>",
      ),
    )
    assert_true(
      snap1.html.contains("<li><!--facet:t-->Gamma<!--facet:/t--></li>"),
    )
    items.push("Delta")
    selected.set(Some("Delta"))
    let snap2 = @facet.render_to_string(rt, list_view)
    assert_true(
      snap2.html.contains("<li><!--facet:t-->Beta<!--facet:/t--></li>"),
    )
    assert_true(
      snap2.html.contains(
        "<li class=\"selected\"><!--facet:t-->Delta<!--facet:/t--></li>",
      ),
    )
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
```

## 3. Strongly Typed Controlled Forms (`<input>` & `<select>`)

Instead of an untyped form aggregator, bind strongly typed `@delta.Atom` fields directly to native `<input>` and `<select>` elements with `rx_value`, `rx_checked`, `on_input`, and `on_change`:

```mbt check
///|
test "readme: strongly typed controlled form bindings" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let username = @delta.atom(rt, "Ada")
    let role = @delta.atom(rt, "admin")
    let newsletter = @delta.atom(rt, true)
    let form_view = @facet.form()..children([
        @facet.input()
        ..input_type("text")
        ..attr("name", "username")
        ..rx_value(username)
        ..on_input(ev => username.set(ev.target_value()))
        |> @facet.view,
        @facet.input()
        ..input_type("checkbox")
        ..attr("name", "newsletter")
        ..rx_checked(newsletter)
        ..on_change(ev => newsletter.set(ev.target_checked()))
        |> @facet.view,
        @facet.select()
        ..attr("name", "role")
        ..rx_value(role)
        ..on_change(ev => role.set(ev.target_value()))
        ..children([
          @facet.option()..value("user")..text("User") |> @facet.view,
          @facet.option()..value("admin")..text("Admin") |> @facet.view,
        ])
        |> @facet.view,
      ])
      |> @facet.view
    let s1 = @facet.render_to_string(rt, form_view)
    assert_true(s1.html.contains("value=\"Ada\""))
    assert_true(s1.html.contains("checked=\"true\""))
    assert_true(
      s1.html.contains(
        "<option value=\"admin\" selected=\"true\"><!--facet:t-->Admin<!--facet:/t--></option>",
      ),
    )
    username.set("Grace")
    role.set("user")
    newsletter.set(false)
    let s2 = @facet.render_to_string(rt, form_view)
    assert_true(s2.html.contains("value=\"Grace\""))
    assert_false(s2.html.contains("checked=\"true\""))
    assert_true(
      s2.html.contains(
        "<option value=\"user\" selected=\"true\"><!--facet:t-->User<!--facet:/t--></option>",
      ),
    )
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
```

## 4. Pure Function Components: Named Slots & `Modifier` (`.apply(...)`)

Components run once inside an isolated `@delta.OwnerScope`. Extend components with compile-time type safety via optional named `ViewNode` slots and `(@facet.ElementBuilder) -> Unit` modifier closures applied with `.apply(...)`:

```mbt check
///|
fn readme_card(
  body : @facet.ViewNode,
  header? : @facet.ViewNode,
  footer? : @facet.ViewNode,
  modify? : (@facet.ElementBuilder) -> Unit,
  on_run? : () -> Unit,
) -> @facet.ViewNode {
  @facet.component(name="Card", fn(_ctx) {
    match on_run {
      Some(f) => f()
      None => ()
    }
    @facet.section()
    ..class("card")
    ..apply(modify)
    ..child_opt(header)
    ..child(body)
    ..child_opt(footer)
    |> @facet.view
  })
}

///|
test "readme: pure components with named slots and modifier" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let mut render_runs = 0
  scope.with_scope(() => {
    let view = readme_card(
      @facet.p()..text("Main content") |> @facet.view,
      header=@facet.header()..text("Panel Title") |> @facet.view,
      footer=@facet.footer()..text("Status: Ready") |> @facet.view,
      modify=fn(el) {
        el.class("elevated")
        el.attr("data-theme", "dark")
      },
      on_run=fn() { render_runs += 1 },
    )
    let res = @facet.render_to_string(rt, view)
    assert_eq(render_runs, 1)
    assert_true(res.html.contains("class=\"card elevated\""))
    assert_true(res.html.contains("data-theme=\"dark\""))
    assert_true(
      res.html.contains(
        "<header><!--facet:t-->Panel Title<!--facet:/t--></header>",
      ),
    )
    assert_true(
      res.html.contains("<p><!--facet:t-->Main content<!--facet:/t--></p>"),
    )
    assert_true(
      res.html.contains(
        "<footer><!--facet:t-->Status: Ready<!--facet:/t--></footer>",
      ),
    )
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
```

## 5. Content-Addressed Styles (`@facet.css(...)` with Pseudo-Classes & `@media`)

`@facet.css(...)` produces deterministic 53-bit content-hashed class names (`axs-...`) with nested pseudo-classes (`&:hover`), auto-px numeric units, and `@media` queries—completely decoupled from component hierarchy paths and portable across SSR and browser DOM:

```mbt check
///|
test "readme: content-addressed css with hover and media query" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let btn_style = @facet.css([
    @facet.prop("display", "inline-flex"),
    @facet.prop_int("padding", 12),
    @facet.prop("color", "white"),
    @facet.nest("&:hover", [@facet.prop("opacity", "0.85")]),
    @facet.media("(min-width: 768px)", [@facet.prop_int("padding", 16)]),
  ])
  let btn_style_same = @facet.css([
    @facet.prop("display", "inline-flex"),
    @facet.prop_int("padding", 12),
    @facet.prop("color", "white"),
    @facet.nest("&:hover", [@facet.prop("opacity", "0.85")]),
    @facet.media("(min-width: 768px)", [@facet.prop_int("padding", 16)]),
  ])
  assert_true(btn_style.class_name.has_prefix(@facet.CONTENT_STYLE_ID_PREFIX))
  assert_eq(btn_style.class_name, btn_style_same.class_name)
  scope.with_scope(() => {
    let view = @facet.component(name="StyledButton", fn(ctx) {
      @facet.button()
      ..apply_fn(@facet.apply_style(ctx.runtime(), btn_style))
      ..text("Save")
      |> @facet.view
    })
    let res = @facet.render_to_string(rt, view)
    assert_true(res.html.contains(btn_style.class_name))
    assert_true(res.styles.contains(":hover"))
    assert_true(res.styles.contains("opacity:0.85"))
    assert_true(res.styles.contains("@media (min-width: 768px)"))
    assert_true(res.styles.contains("padding:16px"))
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(@facet.get_style_diagnostics().is_clean())
}
```

## 6. Isomorphic SSR (`render_to_string`) & Claim-Based Hydration (`hydrate_root` / `hydrate_root_with_styles`)

The same component tree renders to `{ html, styles, portals }` via `@facet.render_to_string` on the server (with zero DOM dependency across `js`, `native`, and `wasm-gc`) and activates in place on the client via `@facet.hydrate_root` or `@facet.hydrate_root_with_styles`:

```mbt check
///|
test "readme: isomorphic ssr portals styles and hydration signatures" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  let theme_ctx = @facet.create_context("light")
  let shell_style = @facet.css([@facet.prop("display", "block")])
  let modal_style = @facet.css([@facet.prop("position", "fixed")])
  let build_app = fn() -> @facet.ViewNode {
    theme_ctx.provide(
      "solarized",
      @facet.component(name="AppShell", fn(ctx) {
        let theme = ctx.use_context(theme_ctx)
        @facet.main_el()
        ..apply_fn(@facet.apply_style(ctx.runtime(), shell_style))
        ..children([
          @facet.span()..text("Theme: \{theme}") |> @facet.view,
          @facet.portal_to_id(
            "modal-root",
            @facet.div()
            ..apply_fn(@facet.apply_style(ctx.runtime(), modal_style))
            ..text("Portal Dialog (\{theme})")
            |> @facet.view,
          ),
        ])
        |> @facet.view
      }),
    )
  }
  scope.with_scope(() => {
    let ssr = @facet.render_to_string(rt, build_app())
    assert_true(ssr.html.contains("Theme: solarized"))
    assert_true(ssr.html.contains(shell_style.class_name))
    assert_true(ssr.styles.contains(shell_style.class_name))
    match ssr.portals.get("modal-root") {
      Some(modal) => {
        assert_true(modal.html.contains("Portal Dialog (solarized)"))
        assert_true(modal.html.contains(modal_style.class_name))
        assert_true(modal.styles.contains(modal_style.class_name))
      }
      None => abort("expected modal-root portal payload")
    }
    // Client hydration entry points (compile-checked here; runs in Chromium):
    let _hydrate_plain : (@facet.DomElement, @facet.DomElement) -> @facet.Root = fn(
      app_el,
      modal_el,
    ) {
      let opts = @facet.HydrateOptions::new(
        portals={ "modal-root": modal_el },
        on_mismatch=fn(m) { abort("unexpected mismatch: \{m.kind.name()}") },
      )
      @facet.hydrate_root(rt, app_el, build_app(), options=opts)
    }
    let _hydrate_with_styles : (@facet.DomElement, @facet.DomElement) -> @facet.Root = fn(
      app_el,
      modal_el,
    ) {
      let opts = @facet.HydrateOptions::new(portals={ "modal-root": modal_el })
      @facet.hydrate_root_with_styles(rt, app_el, build_app(), options=opts, extra_containers=[
        modal_el,
      ])
    }
    ignore(_hydrate_plain)
    ignore(_hydrate_with_styles)
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(@facet.get_style_diagnostics().is_clean())
}
```

## Development Gates

```bash
bash scripts/ci.sh
moon test --target js --release ./src
```
