#!/usr/bin/env node
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const rootDir = path.resolve(__dirname, '..')

function findPlaywrightEntry() {
  const candidates = [
    path.join(rootDir, '.deps', 'playwright', 'index.mjs'),
    process.env.PLAYWRIGHT_MODULE_DIR
      ? path.join(process.env.PLAYWRIGHT_MODULE_DIR, 'index.mjs')
      : '',
    '/Users/camus/Work/axii/axii/node_modules/playwright/index.mjs',
  ].filter(Boolean)

  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) return candidate
  }
  throw new Error(
    `Cannot locate playwright/index.mjs. Run 'bash scripts/ensure-deps.sh' first.`,
  )
}

function discoverBrowserSuites(srcDir) {
  const suites = []
  function walk(dir) {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (!entry.isDirectory()) continue
      const full = path.join(dir, entry.name)
      const pkgFile = path.join(full, 'moon.pkg')
      if (fs.existsSync(pkgFile)) {
        const content = fs.readFileSync(pkgFile, 'utf8')
        const relPkg = path.relative(srcDir, full).split(path.sep).join('/')
        const baseName = path.basename(full)
        const isBrowserSuite =
          baseName.startsWith('browser_') || baseName.endsWith('_browser_test')
        if (content.includes('kind: "executable"') && isBrowserSuite) {
          suites.push({ dir: full, relPkg, baseName })
        }
      }
      walk(full)
    }
  }
  walk(srcDir)
  return suites.sort((a, b) => a.relPkg.localeCompare(b.relPkg))
}

function parseCliArgs(argv) {
  let isRelease = false
  for (const arg of argv) {
    if (arg === '--release') {
      isRelease = true
    } else {
      throw new Error(`Unknown argument for browser-test.mjs: ${arg}`)
    }
  }
  return { isRelease }
}

async function main() {
  const { isRelease } = parseCliArgs(process.argv.slice(2))
  const buildProfile = isRelease ? 'release' : 'debug'
  const modeTag = isRelease ? ' [release]' : ''

  const srcDir = path.join(rootDir, 'src')
  const suites = discoverBrowserSuites(srcDir)
  if (suites.length === 0) {
    console.error('error: no browser test suites discovered under src/')
    process.exit(1)
  }

  const { chromium } = await import(pathToFileURL(findPlaywrightEntry()).href)
  const browser = await chromium.launch({ headless: true })

  let totalPassed = 0
  let totalFailed = 0

  try {
    for (const suite of suites) {
      const relFromRoot = path.relative(rootDir, suite.dir)
      const buildArgs = ['build', '--deny-warn', '--target', 'js']
      if (isRelease) {
        buildArgs.push('--release')
      }
      buildArgs.push(`./${relFromRoot}`)
      execFileSync('moon', buildArgs, {
        cwd: rootDir,
        stdio: 'inherit',
      })

      const jsPath = path.join(
        rootDir,
        '_build',
        'js',
        buildProfile,
        'build',
        'fluxionlab',
        'facet',
        ...suite.relPkg.split('/'),
        `${suite.baseName}.js`,
      )
      if (!fs.existsSync(jsPath)) {
        throw new Error(`Expected built JS bundle not found: ${jsPath}`)
      }

      const page = await browser.newPage({ viewport: { width: 1024, height: 768 } })
      const pageErrors = []
      page.on('pageerror', (err) => pageErrors.push(String(err?.stack || err)))

      await page.setContent(
        `<!doctype html><html><head><meta charset="utf-8"></head><body><div id="app"></div><div id="portal-root"></div></body></html>`,
      )
      await page.addScriptTag({ path: jsPath })

      await page.waitForFunction(
        () => Boolean(window.__FACET_BROWSER_SUMMARY__),
        null,
        { timeout: 15000 },
      )

      const summary = await page.evaluate(() => window.__FACET_BROWSER_SUMMARY__)
      await page.close()

      const passed = Number(summary?.passed ?? 0)
      const failed = Number(summary?.failed ?? 0) + pageErrors.length
      totalPassed += passed
      totalFailed += failed

      console.log(
        `  [chromium${modeTag}] ${suite.relPkg}: passed=${passed} failed=${failed}`,
      )
      if (Array.isArray(summary?.metrics)) {
        for (const metric of summary.metrics) {
          console.log(`    metric: ${metric}`)
        }
      } else if (summary?.metrics && typeof summary.metrics === 'object') {
        for (const [k, v] of Object.entries(summary.metrics)) {
          console.log(`    metric: ${k}=${v}`)
        }
      }
      if (Array.isArray(summary?.failures)) {
        for (const f of summary.failures) {
          console.error(`    FAIL: ${f}`)
        }
      }
      for (const pe of pageErrors) {
        console.error(`    PAGEERROR: ${pe}`)
      }
      if (passed <= 0 && failed === 0) {
        console.error(`    FAIL: suite ${suite.relPkg} reported 0 assertions`)
        totalFailed += 1
      }
    }
  } finally {
    await browser.close()
  }

  console.log(
    `==> Headless Chromium${modeTag} summary: suites=${suites.length} passed=${totalPassed} failed=${totalFailed}`,
  )
  if (totalFailed > 0) {
    process.exit(1)
  }
}

main().catch((err) => {
  console.error(err)
  process.exit(1)
})
