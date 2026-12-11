import assert from 'node:assert/strict';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import axe from 'axe-core';
import { JSDOM } from 'jsdom';
import { chromium } from 'playwright';

const origin = process.env.APP_URL || 'http://127.0.0.1:5080';
const browserMode = process.argv.includes('--browser');
const tags = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'];
const cases = [
    { name: 'Default', path: '/', counties: ['Sacramento', 'Sonoma', 'San Francisco'] },
    { name: 'Filtered', path: '/?County=49&Month=1&Site=29143', counties: ['Sonoma'] },
    { name: 'Empty', path: '/?County=38&Month=1&Site=29143', counties: [] }
];
const findings = [];
const browser = browserMode ? await chromium.launch() : null;

async function localAsset(path) {
    const response = await fetch(new URL(path, origin));
    assert.equal(response.status, 200);
    return response.text();
}

function checkPage(document, fixture) {
    const table = document.querySelector('.county-table');
    const rows = [...table.querySelectorAll('tbody th')].map(header => [
        header.textContent.trim(), header.parentElement.lastElementChild.textContent.trim()
    ]);
    assert.deepEqual(rows.map(([county]) => county), fixture.counties);
    const weights = new Map(rows);
    if (fixture.counties.length === 0)
        assert.match(table.textContent, /No use records match/);
    const features = JSON.parse(document.querySelector('#map-data').textContent).features;
    assert.equal(features.length, 58);
    for (const { properties: { county, pounds } } of features) {
        let displayed = 'Unavailable';
        if (pounds !== null) {
            displayed = pounds > 0 && pounds < 0.01 ? '<0.01' : pounds.toLocaleString('en-US', {
                minimumFractionDigits: 2, maximumFractionDigits: 2, roundingMode: 'halfEven'
            });
        }
        assert.equal(displayed, weights.get(county) ?? 'Unavailable', `Active ingredient pounds for ${county}`);
    }
    const shaded = features
        .filter(({ properties }) => properties.pounds !== null)
        .map(({ properties }) => properties.county)
        .sort();
    assert.deepEqual(shaded, rows.filter(([, weight]) => weight !== 'Unavailable').map(([county]) => county).sort());
    assert.equal(document.querySelector('#county-map').getAttribute('aria-hidden'), 'true');
    assert.equal(document.querySelector('a[href="#main"]').textContent, 'Skip to main content');
}

try {
    if (browser) {
        const page = await browser.newPage();
        for (const fixture of cases) {
            const response = await page.goto(new URL(fixture.path, origin).href);
            assert.equal(response.status(), 200);
            await page.waitForSelector('#county-map svg path');
            checkPage(new JSDOM(await page.content()).window.document, fixture);
            await page.addScriptTag({ content: axe.source });
            findings.push({ page: fixture.name, ...(await page.evaluate(
                runOnly => window.axe.run({ runOnly }), tags)) });
        }
        await page.goto(origin);
        await page.keyboard.press('Tab');
        assert.equal(await page.locator(':focus').textContent(), 'Skip to main content');
        await page.keyboard.press('Enter');
        assert.equal(await page.locator(':focus').getAttribute('id'), 'main');
        await page.locator('#County').selectOption('49');
        await page.locator('#Month').selectOption('1');
        await page.locator('#Site').selectOption('29143');
        await Promise.all([
            page.waitForURL(url => url.searchParams.get('Site') === '29143'),
            page.getByRole('button', { name: 'Apply filters' }).click()
        ]);
        assert.equal(await page.locator('.county-table tbody th').textContent(), 'Sonoma');
        await page.setViewportSize({ width: 320, height: 800 });
        assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
        await page.close();
    } else {
        const [css, leaflet, map] = await Promise.all([
            localAsset('/site.css'), localAsset('/vendor/leaflet/leaflet.js'), localAsset('/map.js')
        ]);
        for (const fixture of cases) {
            const url = new URL(fixture.path, origin);
            const response = await fetch(url);
            assert.equal(response.status, 200);
            const dom = new JSDOM(await response.text(), { url: url.href, runScripts: 'outside-only' });
            try {
                checkPage(dom.window.document, fixture);
                const document = dom.window.document;
                const style = document.createElement('style');
                style.textContent = css;
                document.head.append(style);
                // jsdom has no layout. Give Leaflet a viewport and an SVG capability probe.
                dom.window.SVGSVGElement.prototype.createSVGRect = () => ({});
                const mapElement = document.querySelector('#county-map');
                Object.defineProperties(mapElement, {
                    clientWidth: { value: 580 },
                    clientHeight: { value: 320 }
                });
                dom.window.eval(leaflet);
                dom.window.eval(map);
                assert.equal(mapElement.querySelectorAll('svg path').length, 58);
                dom.window.eval(axe.source);
                findings.push({ page: fixture.name, ...(await dom.window.axe.run({
                    runOnly: tags,
                    rules: { 'color-contrast': { enabled: false } }
                })) });
            } finally {
                dom.window.close();
            }
        }
    }
} finally {
    await browser?.close();
}

// Check the authored palette independently of the accessibility engine's layout support.
const css = await readFile(new URL('../app/wwwroot/site.css', import.meta.url), 'utf8');
const token = name => css.match(new RegExp(`--${name}: (#[0-9a-f]{6});`))[1];
const luminance = color => color.slice(1).match(/../g).map(channel => {
    const component = parseInt(channel, 16) / 255;
    return component <= .04045 ? component / 12.92 : ((component + .055) / 1.055) ** 2.4;
}).reduce((total, component, index) => total + component * [.2126, .7152, .0722][index], 0);
const palette = [
    ['Body text', token('ink'), token('canvas'), 4.5],
    ['Muted text', token('muted'), token('canvas'), 4.5],
    ['Inline links', '#104d40', token('canvas'), 4.5],
    ['Button text', '#ffffff', token('green'), 4.5],
    ['Header text', '#d4e6dd', '#102f28', 4.5],
    ['Select border', '#778b82', '#ffffff', 3],
    ['Focus outline', '#913500', token('canvas'), 3],
    ['Header focus outline', '#ffe19a', '#102f28', 3]
].map(([element, foreground, background, minimum]) => {
    const [dark, light] = [luminance(foreground), luminance(background)].sort((a, b) => a - b);
    const ratio = (light + .05) / (dark + .05);
    assert.ok(ratio >= minimum, `${element} has contrast ${ratio.toFixed(2)}`);
    return { element, ratio: Number(ratio.toFixed(2)), minimum };
});

const result = {
    engine: `axe-core ${axe.version} via ${browserMode ? 'Playwright Chromium' : 'jsdom'}`,
    pages: findings.map(({ page, violations, incomplete }) => ({
        page,
        violations: violations.map(({ id, nodes }) => ({ id, targets: nodes.map(node => node.target) })),
        review: incomplete.map(({ id }) => id)
    })),
    palette
};
const outputDirectory = new URL('../data/', import.meta.url);
await mkdir(outputDirectory, { recursive: true });
await writeFile(new URL('accessibility.json', outputDirectory), JSON.stringify(result, null, 2) + '\n');
for (const page of result.pages) {
    console.log(`${page.page}: ${page.violations.length ? page.violations.map(v => v.id).join(', ') : 'no axe violations'} (${result.engine})`);
}
console.log('Authored palette contrast passed. Evidence saved to data/accessibility.json.');
assert.ok(result.pages.every(page => page.violations.length === 0), 'Review axe violations in accessibility.json');
