import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const css = async (f: string) => readFile(new URL(`../src/${f}`, import.meta.url), 'utf8');

test('Duo layout is width-based: no posture or viewport-segment queries decide layout', async () => {
  for (const f of ['index.css', 'duo.css', 'final-polish.css', 'motion.css', 'beauty.css', 'duo-edges.css']) {
    // the widget corner (section 10) is the one place that may name the hinge query, to cover a real fold if a browser ever exposes it
    const s = (await css(f)).replace(/screen and \(horizontal-viewport-segments: 2\)/g, '');
    assert.doesNotMatch(s, /@media[^{]*(device-posture|viewport-segments)/, f);
  }
});

test('600-1023px swaps the phone dock for a rail instead of a stretched phone', async () => {
  const s = await css('duo.css');
  assert.match(s, /@media \(min-width: 600px\) and \(max-width: 1023\.98px\)/);
  assert.match(s, /\.mobile-dock \{ display: none !important; \}/);
  assert.match(s, /--rail-w/);
});

test('viewport never locks pinch-zoom', async () => {
  const html = await readFile(new URL('../index.html', import.meta.url), 'utf8');
  const meta = html.match(/<meta name="viewport"[^>]*>/)?.[0] ?? '';
  assert.match(meta, /viewport-fit=cover/);
  assert.doesNotMatch(meta, /user-scalable\s*=\s*no|maximum-scale/);
});

test('edge layer: per-side safe-area tokens, start/end swap in RTL, loaded last', async () => {
  const s = await css('duo-edges.css');
  for (const side of ['top', 'right', 'bottom', 'left']) assert.match(s, new RegExp(`env\\(safe-area-inset-${side}`));
  assert.match(s, /\[dir="rtl"\] \{ --sa-start: var\(--sa-r\); --sa-end: var\(--sa-l\); \}/);
  // The rail absorbs the START edge inset (it used to take the left inset on the right edge in RTL).
  assert.match(s, /width: calc\(var\(--rail-w\) \+ var\(--sa-start\)\) !important/);
  const main = await readFile(new URL('../src/main.tsx', import.meta.url), 'utf8');
  const imports = [...main.matchAll(/import '\.\/([\w-]+\.css)'/g)].map((m) => m[1]);
  // The Duo device layer (scoped to html[data-device="duo"]) follows it as the very last sheet.
  assert.deepEqual(imports.slice(-2), ['duo-edges.css', 'duo-device.css']);
});

test('compact height decides the rail: the folded screen held sideways is not a phone with two bars', async () => {
  const short = '(min-width: 520px) and (max-width: 599.98px) and (max-height: 480px)';
  for (const f of ['duo.css', 'beauty.css']) {
    const s = await css(f);
    const railBlocks = s.match(/@media \(min-width: 600px\) and \(max-width: [\d.]+px\)[^{]*\{/g) ?? [];
    assert.ok(railBlocks.length > 0, f);
    for (const q of railBlocks) assert.ok(q.includes(short), `${f}: ${q}`);
  }
});

test('sign-in fits short windows and touch targets hold at every width', async () => {
  const s = await css('duo-edges.css');
  assert.match(s, /@media \(max-height: 480px\) \{\s*\.auth-shell > main/);
  assert.match(s, /@media \(pointer: coarse\) \{[^}]*language-switcher[^}]*min-height: 44px/);
  assert.match(s, /:where\(\.min-h-screen\)[^{]*\{ min-height: 100dvh; \}/);
});

const BOOK = 'screen and (min-width: 721px) and (max-width: 1000px) and (min-height: 520px) and (max-height: 960px) and (orientation: landscape)';

test('book spread: the opened Duo reads as two pages around a spine (screen only, no posture queries)', async () => {
  const s = await css('duo-edges.css');
  assert.ok(s.split(`@media ${BOOK} {`).length - 1 >= 2, 'book query for the shell and the public side');
  assert.match(s, /--spine: 32px;/);
  assert.match(s, /--pg: calc\(50vw - var\(--spine\) \/ 2\);/);
  // the top bar is split: search on the reading page, tools on the context page
  assert.match(s, /\.app-topbar \.topbar-tools \{\s*position: absolute;/);
  // pages bring their context; one grid row track absorbs a tall context page
  assert.match(s, /\.duo-book \{\s*display: grid;[\s\S]*?grid-template-rows: repeat\(14, auto\) 1fr;/);
  assert.match(s, /\.duo-book > \.duo-aside, \.duo-book > \.duo-unwrap > \.duo-aside \{\s*grid-column: 2; grid-row: 1 \/ -1;/);
  // dialogs: the panel moves to a page, the scrim stays full-screen
  assert.match(s, /\[role="dialog"\]\[aria-modal="true"\]:not\(\.fixed\):not\(\.app-sidebar--mobile\)/);
  // every new block is screen-only, so print keeps its own layout
  for (const q of s.match(/@media [^{]*(min-width: 640px|max-height: 420px)[^{]*\{/g) ?? []) assert.match(q, /^@media screen and /, q);
});

test('laptop posture: content on top, one control bar at the bottom that never covers it', async () => {
  const s = await css('duo-edges.css');
  const block = s.slice(s.indexOf('@media screen and (min-width: 520px) and (max-width: 1023.98px) and (max-height: 420px) {'));
  assert.ok(block.length > 100);
  assert.match(block, /\.app-shell \.app-sidebar--desktop \{ display: none !important; \}/);
  assert.match(block, /\.app-shell \.app-topbar \{\s*position: fixed; top: auto; bottom: 0;/);
  assert.match(block, /\.app-shell \.mobile-dock \{\s*display: block !important;/);
  assert.match(block, /padding-bottom: calc\(var\(--lap-bar\) \+ var\(--sa-b\) \+ 1\.25rem\) !important;/);
});

test('book pages: each page root marked .duo-book carries exactly one context page', async () => {
  const pages = ['MissionControl', 'ProfessorOS', 'RoleHome', 'Notifications', 'UploadAssignment', 'CurriculumTwin', 'AssignmentSubmissions', 'Passport', 'PlatformHub', 'Support', 'LearnStudio', 'CourseOS', 'ProjectWorkspace'];
  for (const p of pages) {
    const src = await readFile(new URL(`../src/pages/${p}.tsx`, import.meta.url), 'utf8');
    assert.equal((src.match(/\bduo-book\b/g) ?? []).length, 1, `${p}: duo-book`);
    assert.equal((src.match(/\bduo-aside\b/g) ?? []).length, 1, `${p}: duo-aside`);
  }
  // the top-bar tools wrapper is display:contents everywhere but the spread
  const layout = await readFile(new URL('../src/components/Layout.tsx', import.meta.url), 'utf8');
  assert.match(layout, /className="topbar-tools contents"/);
});

test('book/laptop layers: no stacked !important — each one answers an existing !important and says which', async () => {
  const s = await css('duo-edges.css');
  const fresh = s.slice(s.indexOf('7) Book spread'));
  const lines = fresh.split('\n').filter((l) => l.includes('!important'));
  assert.ok(lines.length <= 27, `${lines.length} !important in the book/laptop layers`);
  for (const l of lines) assert.match(l, /\/\* !important: .+ \*\//, l.trim());
});

/** Evaluate one simple `screen and (min/max-width|height) and (orientation)` query for a viewport. */
function matches(query: string, w: number, h: number): boolean {
  return query.split(',').some((part) => part.split(' and ').every((c) => {
    c = c.trim();
    if (c === 'screen') return true;
    const m = c.match(/^\((min|max)-(width|height): ([\d.]+)px\)$/);
    if (m) { const v = m[2] === 'width' ? w : h; return m[1] === 'min' ? v >= Number(m[3]) : v <= Number(m[3]); }
    const o = c.match(/^\(orientation: (landscape|portrait)\)$/);
    if (o) return (o[1] === 'landscape') === (w >= h);
    throw new Error(`unsupported condition ${c}`);
  }));
}

test('book = landscape only: portrait inner screen is a single column, iPads and phones are untouched', async () => {
  const s = await css('duo-edges.css');
  const spreads = (s.match(/@media[^{]*min-width: 721px[^{]*\{/g) ?? []).filter((q) => q.includes('min-height: 520px') && !q.includes('(orientation: portrait)'));
  assert.ok(spreads.length >= 2, 'book queries found');
  for (const q of spreads) assert.equal(q.replace(/^@media /, '').replace(/\s*\{$/, ''), BOOK);
  // no book/spread branch for 640-720 portrait survives in any stylesheet
  for (const f of ['duo-edges.css', 'beauty.css', 'duo.css', 'index.css']) {
    const t = await css(f);
    assert.doesNotMatch(t.replace(/\/\*[\s\S]*?\*\//g, ''), /min-aspect-ratio: 4\/3/, f);
  }
  const book = BOOK.replace(/^@media /, '');
  for (const [w, h] of [[951, 669], [951, 585], [722, 585], [880, 700], [1000, 600], [722, 521], [960, 940]]) assert.ok(matches(book, w, h), `${w}x${h} is a book`);
  for (const [w, h] of [[669, 867], [720, 900], [660, 800], [382, 580], [367, 740], [390, 844], [844, 390], [951, 350], [744, 1024], [768, 1024], [834, 1194], [1024, 768], [1280, 800], [1440, 900]]) assert.ok(!matches(book, w, h), `${w}x${h} is not a book`);
  // laptop posture is height-driven and screen-scoped
  for (const q of s.match(/@media[^{]*max-height: 420px[^{]*\{/g) ?? []) assert.match(q, /^@media screen and /, q);
  const beauty = await css('beauty.css');
  assert.doesNotMatch(beauty, /min-width: 761px/);
});

test('widget corner: three tokens, 0 outside the Duo set, physical right through --sa-r (no inline-end)', async () => {
  const s = await css('duo-edges.css');
  const sec = s.slice(s.indexOf('10) System widget keep-out'));
  // defaults are 0 and come BEFORE the Duo block (same specificity: the later one wins)
  const zero = s.indexOf('--duo-widget-w: 0px;');
  const duo = s.indexOf('--duo-widget-w: 96px;');
  assert.ok(zero > 0 && duo > zero, 'defaults 0, then the Duo values');
  assert.equal((s.match(/--duo-widget-w: 96px;/g) ?? []).length, 1, 'values defined once');
  assert.match(s, /--duo-widget-gap: 8px;/);
  assert.match(s, /--duo-widget-h: clamp\(64px, 31vh, 270px\);/);
  assert.match(s, /--sa-r: max\(env\(safe-area-inset-right, 0px\), calc\(var\(--duo-widget-w\) \+ var\(--duo-widget-gap\)\)\);/);
  assert.doesNotMatch(s, /cutout/, 'the old 116px cut-out tokens are gone');
  // the Duo set, evaluated: portrait up to 700px, the two known landscape poses, the book query
  const head = s.slice(s.lastIndexOf('@media', duo), duo);
  const q = head.replace(/^@media /, '').replace(/,\s*screen and \(horizontal-viewport-segments: 2\)/, '').replace(/\s*\{\s*:root \{\s*$/, '');
  for (const [w, h] of [[720, 900], [951, 800], [1000, 960], [540, 400], [382, 580], [457, 678], [457, 760], [440, 660], [480, 720], [430, 932], [470, 780], [669, 867], [660, 800], [585, 951], [594, 368], [780, 470], [951, 585], [951, 669], [722, 585], [667, 375], [678, 457]]) assert.ok(matches(q, w, h), `${w}x${h} matches the size-only media layer (neutralised off the Duo below)`);
  for (const [w, h] of [[744, 1024], [721, 1100], [1001, 700], [820, 1180], [1024, 768], [1180, 820], [1280, 800], [1440, 900], [900, 250], [951, 1000]]) assert.ok(!matches(q, w, h), `${w}x${h} must not get the widget box`);
  // physical right only
  assert.doesNotMatch(sec.slice(sec.indexOf('*/')).replace(/\/\*[\s\S]*?\*\//g, ''), /inline-end|padding-inline-start/);
  assert.doesNotMatch(s.slice(s.indexOf('*/', s.indexOf('10) System widget keep-out'))).replace(/\/\*[\s\S]*?\*\//g, ''), /display-mode/);
});

test('fixed widget reservation is unreachable outside a real Duo: a higher-specificity reset follows every activation', async () => {
  const s = (await css('duo-edges.css')).replace(/\/\*[\s\S]*?\*\//g, '');
  const reset = s.match(/:root:not\(\[data-device="duo"\]\) \{([^}]*)\}/);
  assert.ok(reset, 'reset rule for every screen that is not the Duo');
  const resetAt = s.indexOf(reset![0]);
  const live = [...s.matchAll(/(--duo-widget-(?:w|gap|h)):\s*([^;]+);/g)].filter((m) => !/^0(px)?(\s*!important)?$/.test(m[2].trim()));
  assert.ok(live.length >= 3, 'the size-only activation is still there (the reset neutralises it)');
  for (const m of live) {
    assert.ok(m.index! < resetAt, `${m[1]}: ${m[2]} must come before the reset`);
    assert.match(reset![1], new RegExp(`${m[1]}:\\s*0px !important;`), `${m[1]} reset to 0, !important so the native inline value cannot reach it`);
  }
  // Only ":root" (0,1,0) sets the live values, so ":root:not([data-device=duo])" (0,2,0) always wins.
  for (const m of s.matchAll(/([^{}]+)\{[^{}]*--duo-widget-w:\s*96px/g)) assert.equal(m[1].trim(), ':root');
  // No other stylesheet brings the fixed box back.
  for (const f of ['index.css', 'duo.css', 'final-polish.css', 'motion.css', 'beauty.css', 'duo-device.css']) assert.doesNotMatch(await css(f), /--duo-widget-(w|gap|h):\s*(?!\s|0px)[^;]+;/, f);
});

test('the native shell fallback pages carry no width-only widget gutter', async () => {
  for (const name of ['index.html', 'offline.html']) {
    const page = (await readFile(new URL(`../apple/www/${name}`, import.meta.url), 'utf8')).replace(/\/\*[\s\S]*?\*\//g, '');
    assert.doesNotMatch(page, /104px|96px/, name);
    assert.doesNotMatch(page, /@media[^{]*max-width:\s*720px/, name);
  }
});

test('book pages size from the page: counters and rows follow the ~430px page, not the 951px window', async () => {
  const s = await css('duo-edges.css');
  assert.match(s, /\.duo-book \.grid\.grid-cols-3:not\(\.notif-rings\) \{ grid-template-columns: repeat\(2, minmax\(0, 1fr\)\); \}/);
  assert.match(s, /\.app-main \.studio-head \{ flex-direction: column;/);
  assert.match(s, /\.duo-aside \.workspace-more > div \{ position: static;/);
});

test('narrow phones (320-382px): grids cannot be widened by a child, toolbars wrap instead of hiding actions', async () => {
  const index = await css('index.css');
  // an implicit auto column (md:grid-cols-N only) grew to its widest child and clipped forms on the folded screen
  assert.match(index, /\.grid:not\(\[class\*="grid-flow-"\], \[class\*="auto-cols-"\]\) > \* \{ min-width: 0; \}/);
  const brand = await css('styles/brand.css');
  assert.match(brand, /\.onboard-shell \{[^}]*grid-template-columns: minmax\(0, 1fr\);/);
  assert.match(brand, /\.onboard-shell > \* \{ min-width: 0; \}/);
  const studio = await readFile(new URL('../src/components/project/ProjectWriterStudio.tsx', import.meta.url), 'utf8');
  assert.match(studio, /writer-toolbar[^"]*flex flex-wrap md:flex-nowrap/);
});

test('wrapped (non-ellipsis) .truncate items can still shrink inside flex rows', async () => {
  const index = await css('index.css');
  assert.match(index, /\.app-main \.truncate:not\(\.keep-truncate\) \{[^}]*min-width: 0;/);
});

test('workspace "more" summary shrinks to the screen and ellipsizes the active tool name', async () => {
  const index = await css('index.css');
  assert.match(index, /\.workspace-more > summary \{ max-width: 100%; \}/);
  assert.match(index, /\.workspace-more__current \{[^}]*text-overflow: ellipsis/);
});

test('Duo device layer: every rule is scoped to data-device="duo", so iPhone and iPad never change', async () => {
  const s = (await css('duo-device.css')).replace(/\/\*[\s\S]*?\*\//g, '');
  const selectors = [...s.matchAll(/(?:^|[;}])\s*([^@{};][^{};]*)\{/g)].map((m) => m[1].trim()).filter((x) => x && !x.startsWith('@'));
  assert.ok(selectors.length > 20);
  const topLevel = (sel: string) => { const out: string[] = []; let depth = 0, cur = ''; for (const ch of sel) { if (ch === '(') depth++; if (ch === ')') depth--; if (ch === ',' && depth === 0) { out.push(cur); cur = ''; } else cur += ch; } return [...out, cur]; };
  for (const sel of selectors) for (const part of topLevel(sel)) assert.match(part.trim(), /^(html|:root)\[data-device="duo"\]/, part);
  // Insets come from iOS only: no fixed widget reservation on the Duo.
  assert.match(s, /--duo-widget-w: 0px/);
  assert.match(s, /--sa-r: var\(--duo-in-r\)/);
});
