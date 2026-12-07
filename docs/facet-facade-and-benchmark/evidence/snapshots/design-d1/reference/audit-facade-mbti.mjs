#!/usr/bin/env node
/**
 * Authoritative facade `.mbti` surface & leakage auditor for `fluxionlab/facet`.
 *
 * Population (Concept 2):
 *   1. All top-level exported symbols (values, types, errors, traits, type aliases)
 *      parsed from the target `src/pkg.generated.mbti`.
 *   2. Cross-checked against the structural symbol universe parsed from the 7
 *      subpackages (`dom`, `core`, `ssr`, `hydration`, `style`, `style_dom`, `dom_state`).
 *
 * Classification:
 *   - `approved_facade`: curated user-facing API surface.
 *   - `forbidden_internal`: internal Host/Blueprint/Binding/HydrateAdapter/plumbing symbols.
 *   - `unknown`: any exported symbol not classified above -> FAILS (unknown => fail).
 *   - `missing_required`: required facade symbols absent from `src/pkg.generated.mbti` -> FAILS.
 */
import fs from 'node:fs'
import path from 'node:path'

const ROOT_DIR = process.cwd()
const SUBPKGS = ['dom', 'core', 'ssr', 'hydration', 'style', 'style_dom', 'dom_state']

export const APPROVED_FACADE_SYMBOLS = new Set([
  // Root package metadata
  'version',
  'delta_version',

  // User-facing DOM handles & lookup helpers (`src/dom`)
  'DomElement',
  'DomEvent',
  'DomNode',
  'DomText',
  'DomComment',
  'get_element_by_id',
  'document_body',

  // Core types (`src/core`)
  'ViewNode',
  'ElementBuilder',
  'ComponentCtx',
  'Context',
  'Ref',
  'RxRef',
  'ReusableHandle',
  'LazyComponent',
  'LazyComponentWith',
  'PortalTarget',
  'Root',
  'StyleSheetEntry',
  'HostKind',
  'RetainedDiagnosticsSnapshot',

  // Core global static HTML / SVG builders & combinators (`src/core`)
  'el',
  'html_el',
  'svg_el',
  'view',
  'text',
  'bool_text',
  'empty',
  'fragment',
  'static_array',
  'atom_text',
  'atom_text_opt',
  'atom_int_text',
  'atom_bool_text',
  'computed_text',
  'computed_text_opt',
  'computed_int_text',
  'computed_bool_text',
  'fn_text',
  'fn_text_opt',
  'dynamic',
  'show',
  'rx_list',
  'rx_list_indexed',
  'rx_list_views',
  'component',
  'create_reusable',
  'reusable',
  'create_context',
  'use_context',
  'create_ref',
  'create_rx_ref',
  'lazy_component',
  'lazy_component_with',
  'portal',
  'portal_to_element',
  'portal_to_id',
  'portal_to_selector',
  'create_root',
  // HTML tag constructors
  'div',
  'span',
  'p',
  'a',
  'button',
  'input',
  'textarea',
  'select',
  'option',
  'optgroup',
  'label',
  'form',
  'ul',
  'ol',
  'li',
  'table',
  'thead',
  'tbody',
  'tr',
  'th',
  'td',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'header',
  'footer',
  'main_el',
  'nav',
  'section',
  'article',
  'aside',
  'img',
  'br',
  'hr',
  'pre',
  'code',
  'strong',
  'em',
  // SVG tag constructors
  'svg',
  'g',
  'path',
  'circle',
  'rect',
  'line',
  'polyline',
  'polygon',
  'svg_text',
  // Core diagnostics
  'enable_retained_diagnostics',
  'disable_retained_diagnostics',
  'reset_retained_diagnostics',
  'get_retained_diagnostics',
  'is_diagnostics_enabled',
  'set_diagnostics_enabled',
  'is_dev_diagnostics_enabled',
  'set_dev_diagnostics_enabled',

  // SSR (`src/ssr`)
  'SsrError',
  'SsrResult',
  'PortalSsrPayload',
  'render_to_string',
  'render_to_string_el',
  'render_to_string_stateless',

  // Hydration (`src/hydration`)
  'HydrateOptions',
  'HydrationMismatch',
  'HydrationMismatchKind',
  'hydrate_root',
  'hydrate_root_el',
  'hydrate_into_root',

  // Content-addressed Style (`src/style`)
  'CONTENT_STYLE_ID_PREFIX',
  'StyleDecl',
  'StyleSheetOrder',
  'css',
  'css_layers',
  'prop',
  'prop_int',
  'prop_num',
  'prop_opt',
  'prop_list',
  'prop_unit',
  'prop_unit_int',
  'nest',
  'media',
  'at_rule',
  'keyframes',
  'group',
  'when',
  'content_style_id',
  'hash_style_content',
  'style_sheet_order',

  // Browser Style DOM (`src/style_dom`)
  'StyleManager',
  'StyleHandle',
  'StyleRetainedDiagnostics',
  'default_style_manager',
  'use_style',
  'use_style_in',
  'apply_style',
  'apply_style_in',
  'apply_styles',
  'apply_styles_in',
  'apply_rx_style',
  'apply_rx_style_in',
  'apply_rx_style_atom',
  'apply_rx_style_atom_in',
  'apply_rx_style_computed',
  'apply_rx_style_computed_in',
  'claim_ssr_styles',
  'finish_ssr_handoff',
  'hydrate_root_with_styles',
  'hydrate_root_el_with_styles',
  'hydrate_into_root_with_styles',
  'get_style_diagnostics',

  // Reactive DOM State (`src/dom_state`)
  'DomTarget',
  'RectObject',
  'SizeObject',
  'ScrollPosition',
  'IntersectionState',
  'IntersectionOptions',
  'RectTrigger',
  'RectEventTarget',
  'RectEventTrigger',
  'IntersectionTrigger',
  'RxDOMRect',
  'RxDOMSize',
  'RxDOMScroll',
  'RxDOMFocus',
  'RxDOMHover',
  'RxDOMIntersection',
  'DomStateDiagnostics',
  'get_dom_state_diagnostics',
  'reset_dom_state_diagnostics',
])

// Required minimum symbols spanning all 7 domains (`R-01` & `R-02`)
export const REQUIRED_FACADE_SYMBOLS = [
  // dom
  'DomElement',
  'DomEvent',
  'DomNode',
  'get_element_by_id',
  // core
  'ViewNode',
  'ElementBuilder',
  'ComponentCtx',
  'Context',
  'Ref',
  'RxRef',
  'ReusableHandle',
  'LazyComponent',
  'PortalTarget',
  'Root',
  'StyleSheetEntry',
  'HostKind',
  'RetainedDiagnosticsSnapshot',
  'div',
  'span',
  'button',
  'input',
  'select',
  'option',
  'table',
  'tbody',
  'tr',
  'td',
  'text',
  'empty',
  'fragment',
  'atom_text',
  'computed_text',
  'dynamic',
  'show',
  'rx_list',
  'component',
  'create_context',
  'use_context',
  'create_ref',
  'create_rx_ref',
  'create_reusable',
  'reusable',
  'lazy_component',
  'portal',
  'portal_to_id',
  'create_root',
  'enable_retained_diagnostics',
  'get_retained_diagnostics',
  // ssr
  'SsrError',
  'SsrResult',
  'PortalSsrPayload',
  'render_to_string',
  'render_to_string_el',
  'render_to_string_stateless',
  // hydration
  'HydrateOptions',
  'HydrationMismatch',
  'HydrationMismatchKind',
  'hydrate_root',
  'hydrate_root_el',
  'hydrate_into_root',
  // style
  'StyleDecl',
  'css',
  'prop',
  'prop_int',
  'nest',
  'media',
  'keyframes',
  // style_dom
  'StyleManager',
  'StyleHandle',
  'StyleRetainedDiagnostics',
  'default_style_manager',
  'use_style',
  'apply_style',
  'apply_rx_style',
  'claim_ssr_styles',
  'finish_ssr_handoff',
  'hydrate_root_with_styles',
  'hydrate_root_el_with_styles',
  'get_style_diagnostics',
  // dom_state
  'DomTarget',
  'RectObject',
  'SizeObject',
  'ScrollPosition',
  'IntersectionState',
  'IntersectionOptions',
  'RectTrigger',
  'RxDOMRect',
  'RxDOMSize',
  'RxDOMScroll',
  'RxDOMFocus',
  'RxDOMHover',
  'RxDOMIntersection',
  'DomStateDiagnostics',
  'get_dom_state_diagnostics',
  'reset_dom_state_diagnostics',
]

// Structurally forbidden internal / protocol / plumbing symbols
export const FORBIDDEN_INTERNAL_SYMBOLS = new Set([
  // Host implementations & trait
  'Host',
  'StaticHost',
  'CompactElementHost',
  'PrimitiveHost',
  'EmptyHost',
  'StaticArrayHost',
  'AtomHost',
  'FunctionHost',
  'ComponentHost',
  'ReusableHost',
  'RxListHost',
  'PortalHost',
  // Internal blueprint & binding IR
  'ElementBlueprint',
  'ComponentBlueprint',
  'ContextProviderBlueprint',
  'PortalBlueprint',
  'RxListBlueprint',
  'AtomTextSource',
  'AttrBinding',
  'ClassBinding',
  'ElementRefBinding',
  'EventBinding',
  'FormBinding',
  'StyleBinding',
  'StyleSheetBinding',
  'LightBindingEffect',
  'ElementChildrenMode',
  'ElementTextMode',
  // Hydration internal adapter protocol
  'HydrateAdapter',
  'ClaimElementResult',
  'SlotEnter',
  'PortalHydrateTarget',
  // Low-level plumbing functions
  'ascii_lower_tag',
  'canonical_attr_key',
  'element_text_mode',
  'emit_ssr_style',
  'extract_static_id',
  'has_active_ssr_style_sink',
  'is_ssr_mode',
  'resolve_csr_portal_target',
  'ssr_slot_close_anchor',
  'ssr_slot_open_marker',
  'table_needs_tbody_wrap',
  'with_ssr_mode',
  'with_ssr_style_sink',
  'assert_no_raw_text_terminator',
  'scan_ssr_style_classes',
  'hash_style_content_u64',
  'is_acceptable_single_css_rule',
  'compare_entries',
  'compare_style_sheet_order',
  'DomStateBase',
  'same_dom_target',
  // Low-level DOM plumbing
  'DomFragment',
  'DomRange',
  'EventListenerHandle',
  'EventSpec',
  'SmartAttrAction',
  'SVG_NAMESPACE',
  'XLINK_NAMESPACE',
  'create_comment',
  'create_document_fragment',
  'create_element',
  'create_html_element',
  'create_range',
  'create_svg_element',
  'create_text_node',
  'delete_node_range',
  'insert_range_before',
  'move_range_to_fragment',
  'run_catching_abort',
])

export function parseMbtiSymbols(content) {
  const symbols = []
  for (const rawLine of content.split('\n')) {
    const line = rawLine.trim()
    if (!line || line.startsWith('//')) continue
    // pub using @pkg {type Foo} / pub using @pkg {trait Bar} / pub using @pkg {val}
    const usingMatch = line.match(/^pub\s+using\s+@[A-Za-z0-9_/]+\s+\{([^}]+)\}/)
    if (usingMatch) {
      for (const item of usingMatch[1].split(',')) {
        const cleaned = item.trim().replace(/^(type|trait)\s+/, '')
        if (cleaned) symbols.push(cleaned)
      }
      continue
    }
    // pub fn / pub struct / pub enum / pub suberror / pub trait / pub const / pub type
    const declMatch = line.match(
      /^pub(?:\(all\)|\(open\))?\s+(?:fn(?:\[[^\]]*\])?|struct|enum|suberror|trait|const|type)\s+([A-Za-z0-9_:]+)/,
    )
    if (declMatch) {
      const name = declMatch[1]
      if (!name.includes('::')) {
        symbols.push(name)
      }
    }
  }
  return [...new Set(symbols)]
}

export function collectSubpkgUniverse(rootDir) {
  const universe = new Map()
  for (const pkg of SUBPKGS) {
    const p = path.join(rootDir, 'src', pkg, 'pkg.generated.mbti')
    if (!fs.existsSync(p)) continue
    for (const sym of parseMbtiSymbols(fs.readFileSync(p, 'utf8'))) {
      universe.set(sym, pkg)
    }
  }
  return universe
}

export function auditMbtiContent(content, rootDir = ROOT_DIR) {
  const exported = parseMbtiSymbols(content)
  const exportedSet = new Set(exported)
  const subpkgUniverse = collectSubpkgUniverse(rootDir)

  const approved = []
  const forbidden = []
  const unknown = []
  for (const sym of exported) {
    if (FORBIDDEN_INTERNAL_SYMBOLS.has(sym)) {
      forbidden.push(sym)
    } else if (APPROVED_FACADE_SYMBOLS.has(sym)) {
      approved.push(sym)
    } else {
      unknown.push({ symbol: sym, origin: subpkgUniverse.get(sym) || 'root/untracked' })
    }
  }

  const missingRequired = REQUIRED_FACADE_SYMBOLS.filter((sym) => !exportedSet.has(sym))

  const passed =
    forbidden.length === 0 && unknown.length === 0 && missingRequired.length === 0

  return {
    passed,
    counts: {
      exported: exported.length,
      approved: approved.length,
      forbidden: forbidden.length,
      unknown: unknown.length,
      missing_required: missingRequired.length,
      subpkg_universe: subpkgUniverse.size,
    },
    forbidden,
    unknown,
    missingRequired,
  }
}

function runQualificationTests() {
  // 1. Positive fixture: all required facade symbols present, zero forbidden/unknown
  const positiveMbti = REQUIRED_FACADE_SYMBOLS.map((s) => `pub using @core {${s}}`).join('\n')
  const pos = auditMbtiContent(positiveMbti)
  if (!pos.passed) {
    throw new Error(`Qualification positive failed: ${JSON.stringify(pos)}`)
  }
  // 2. Negative fixture A: leaked internal Host type
  const negForbidden = auditMbtiContent(positiveMbti + '\npub using @core {type StaticHost}\n')
  if (negForbidden.passed || !negForbidden.forbidden.includes('StaticHost')) {
    throw new Error(`Qualification negForbidden failed: ${JSON.stringify(negForbidden)}`)
  }
  // 3. Negative fixture B: unclassified unknown symbol -> must fail
  const negUnknown = auditMbtiContent(positiveMbti + '\npub fn secret_helper() -> Unit\n')
  if (negUnknown.passed || negUnknown.unknown.length !== 1) {
    throw new Error(`Qualification negUnknown failed: ${JSON.stringify(negUnknown)}`)
  }
  // 4. Negative fixture C: missing required symbol (e.g. render_to_string omitted)
  const negMissing = auditMbtiContent(
    REQUIRED_FACADE_SYMBOLS.filter((s) => s !== 'render_to_string')
      .map((s) => `pub using @core {${s}}`)
      .join('\n'),
  )
  if (negMissing.passed || !negMissing.missingRequired.includes('render_to_string')) {
    throw new Error(`Qualification negMissing failed: ${JSON.stringify(negMissing)}`)
  }
  return {
    positive: pos.counts,
    negForbidden: negForbidden.forbidden,
    negUnknown: negUnknown.unknown,
    negMissing: negMissing.missingRequired,
  }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const args = process.argv.slice(2)
  if (args.includes('--qualify')) {
    const q = runQualificationTests()
    console.log(JSON.stringify({ qualification: 'PASS', ...q }, null, 2))
    process.exit(0)
  }
  const target = args[0] || path.join(ROOT_DIR, 'src', 'pkg.generated.mbti')
  const content = fs.readFileSync(target, 'utf8')
  const report = auditMbtiContent(content, ROOT_DIR)
  console.log(JSON.stringify(report, null, 2))
  if (!report.passed) {
    process.exit(1)
  }
}
