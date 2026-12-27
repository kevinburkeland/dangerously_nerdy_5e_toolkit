import fs from 'node:fs';
import path from 'node:path';
import { chromium } from 'playwright';

const CHECK_NAME = 'boot smoke: home screen shows and no failure page';
const INVITE_CHECK_NAME =
  'invite smoke: join dialog opens, address bar cleared, secret not sent';
const INVITE_TEST_BODY = 'K7M9P3Q5R8T2V4W6X9Y3Z7A2B4';
const JOIN_DIALOG_TITLE = 'Join Existing Campaign';
const BOOT_TIMEOUT_MS = 90_000;
const POLL_INTERVAL_MS = 1_000;
const MAX_SEMANTICS_CHARS = 400;
const MAX_CONSOLE_ERRORS_PRINTED = 10;
const FAILURE_TEXTS = ['Storage unavailable', "The app couldn't start"];
const LOG_SINK_ERROR_SUBSTRING = 'called before a LogSink was installed';
const HOME_SCREEN_TEXT = 'DangerouslyNerdy 5e Toolkit';
const CANVASKIT_PREFIX = '/flutter-canvaskit/';
const FIREBASEJS_PREFIX = '/firebasejs/';

function contentTypeFor(filePath) {
  const ext = path.extname(filePath).toLowerCase();
  switch (ext) {
    case '.js':
    case '.mjs':
      return 'application/javascript; charset=utf-8';
    case '.wasm':
      return 'application/wasm';
    case '.json':
      return 'application/json; charset=utf-8';
    case '.css':
      return 'text/css; charset=utf-8';
    case '.html':
      return 'text/html; charset=utf-8';
    default:
      return 'application/octet-stream';
  }
}

function resolveCanvaskitFile(buildDir, pathname) {
  if (!pathname.startsWith(CANVASKIT_PREFIX)) {
    return null;
  }
  const rest = pathname.slice(CANVASKIT_PREFIX.length);
  const slashIdx = rest.indexOf('/');
  if (slashIdx <= 0) {
    return null;
  }
  const relPath = rest.slice(slashIdx + 1);
  if (!relPath || relPath.includes('..') || path.isAbsolute(relPath)) {
    return null;
  }
  const canvaskitRoot = path.resolve(buildDir, 'canvaskit');
  const candidate = path.resolve(canvaskitRoot, relPath);
  if (!candidate.startsWith(canvaskitRoot + path.sep)) {
    return null;
  }
  if (!fs.existsSync(candidate) || !fs.statSync(candidate).isFile()) {
    return null;
  }
  return candidate;
}

async function main() {
  const url = process.argv[2];
  const buildDir = process.argv[3];
  const failureDir = process.argv[4];
  const printOnly = process.env.BOOT_SMOKE_PRINT_ONLY === '1';

  if (!url || !buildDir || !failureDir) {
    console.log(
      `FAIL: ${CHECK_NAME}: usage: node boot_smoke.mjs <url> <buildDir> <failureDir>`,
    );
    process.exit(1);
  }

  const abortedHosts = new Set();
  const consoleMessages = [];
  const consoleErrors = [];
  const pageErrors = [];

  let browser;
  let page;
  let semanticsText = '';

  try {
    browser = await chromium.launch({ headless: true });
    const context = await browser.newContext();

    await context.route('**/*', async (route) => {
      const reqUrl = new URL(route.request().url());
      if (reqUrl.hostname === '127.0.0.1') {
        await route.continue();
        return;
      }
      if (
        reqUrl.hostname === 'www.gstatic.com' &&
        reqUrl.pathname.startsWith(CANVASKIT_PREFIX)
      ) {
        const localFile = resolveCanvaskitFile(buildDir, reqUrl.pathname);
        if (localFile) {
          const body = fs.readFileSync(localFile);
          await route.fulfill({
            status: 200,
            contentType: contentTypeFor(localFile),
            body,
          });
          return;
        }
      }
      if (
        reqUrl.hostname === 'www.gstatic.com' &&
        reqUrl.pathname.startsWith(FIREBASEJS_PREFIX)
      ) {
        await route.continue();
        return;
      }
      abortedHosts.add(reqUrl.hostname);
      await route.abort();
    });

    page = await context.newPage();
    page.on('console', (msg) => {
      const entry = `[${msg.type()}] ${msg.text()}`;
      consoleMessages.push(entry);
      if (
        msg.type() === 'error' &&
        !msg.text().includes('net::ERR_FAILED')
      ) {
        consoleErrors.push(entry);
      }
    });
    page.on('pageerror', (err) => {
      const entry = `[pageerror] ${err?.message ?? String(err)}`;
      consoleMessages.push(entry);
      pageErrors.push(entry);
    });

    await page.goto(url, {
      waitUntil: 'domcontentloaded',
      timeout: BOOT_TIMEOUT_MS,
    });

    const deadline = Date.now() + BOOT_TIMEOUT_MS;
    let passed = false;
    let failureReason = '';

    while (Date.now() < deadline) {
      semanticsText = await page.evaluate(() => {
        const placeholder = document.querySelector('flt-semantics-placeholder');
        if (placeholder instanceof HTMLElement) {
          placeholder.click();
        }
        const host = document.querySelector('flt-semantics-host');
        if (!host) {
          return '';
        }
        const parts = [];
        const walker = document.createTreeWalker(
          host,
          NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT,
        );
        let node = walker.nextNode();
        while (node) {
          if (node.nodeType === Node.ELEMENT_NODE) {
            const label = node.getAttribute('aria-label');
            if (label && label.trim()) {
              parts.push(label.trim());
            }
          } else if (node.nodeType === Node.TEXT_NODE) {
            const text = node.textContent?.trim();
            if (text) {
              parts.push(text);
            }
          }
          node = walker.nextNode();
        }
        return parts.join(' | ');
      });

      const logSinkHit = [...consoleMessages, ...pageErrors].find((m) =>
        m.includes(LOG_SINK_ERROR_SUBSTRING),
      );
      if (logSinkHit) {
        failureReason = `saw LogSink error: ${logSinkHit}`;
        break;
      }

      const failureTextHit = FAILURE_TEXTS.find((t) =>
        semanticsText.includes(t),
      );
      if (failureTextHit) {
        failureReason = `saw failure page "${failureTextHit}"`;
        break;
      }

      if (semanticsText.includes(HOME_SCREEN_TEXT)) {
        passed = true;
        break;
      }

      await page.waitForTimeout(POLL_INTERVAL_MS);
    }

    if (!passed && !failureReason) {
      failureReason = `timed out after ${BOOT_TIMEOUT_MS}ms without showing "${HOME_SCREEN_TEXT}"`;
    }

    const sortedAbortedHosts = [...abortedHosts].sort();
    const compactSemantics = semanticsText
      .replace(/\s+/g, ' ')
      .trim()
      .slice(0, MAX_SEMANTICS_CHARS);
    console.log(`Semantics text (first ${MAX_SEMANTICS_CHARS} chars): ${compactSemantics || '(empty)'}`);
    if (printOnly) {
      console.log(`Full semantics text: ${semanticsText.replace(/\s+/g, ' ').trim()}`);
    }
    console.log(
      `Aborted hosts: ${sortedAbortedHosts.length > 0 ? sortedAbortedHosts.join(', ') : '(none)'}`,
    );
    const allErrors = [...pageErrors, ...consoleErrors];
    console.log(`Console/page errors (${allErrors.length} total):`);
    for (const err of allErrors.slice(0, MAX_CONSOLE_ERRORS_PRINTED)) {
      console.log(`  ${err.replace(/\s+/g, ' ').slice(0, 200)}`);
    }

    if (passed) {
      console.log(`PASS: ${CHECK_NAME}`);
    } else {
      try {
        fs.mkdirSync(failureDir, { recursive: true });
        await page.screenshot({
          path: path.join(failureDir, 'failure.png'),
          fullPage: true,
        });
        fs.writeFileSync(
          path.join(failureDir, 'console.log'),
          consoleMessages.join('\n') + '\n',
          'utf8',
        );
        console.log(`Failure artifacts saved to: ${failureDir}`);
      } catch (artifactErr) {
        console.log(`Could not save failure artifacts: ${artifactErr}`);
      }
      console.log(`FAIL: ${CHECK_NAME}: ${failureReason}`);
    }

    const invitePassed = await runInviteSmokeCheck(
      browser,
      url,
      buildDir,
      failureDir,
    );
    process.exitCode = passed && invitePassed ? 0 : 1;
  } catch (err) {
    console.log(`FAIL: ${CHECK_NAME}: unexpected error: ${err?.message ?? String(err)}`);
    process.exitCode = 1;
  } finally {
    if (browser) {
      await browser.close();
    }
  }
}

async function runInviteSmokeCheck(browser, baseUrl, buildDir, failureDir) {
  const inviteUrl = `${baseUrl}#join=JOIN-${INVITE_TEST_BODY}&kind=campaign`;
  const recordedRequests = [];
  const consoleMessages = [];
  const consoleErrors = [];
  const pageErrors = [];
  let page;
  let semanticsText = '';
  let currentHref = '';
  let passed = false;
  let failureReason = '';

  try {
    const context = await browser.newContext();
    await context.route('**/*', async (route) => {
      const request = route.request();
      const rawUrl = request.url();
      const headers = request.headers();
      const postData = request.postData() ?? '';
      recordedRequests.push({
        url: rawUrl,
        headers,
        postData,
      });

      const reqUrl = new URL(rawUrl);
      if (reqUrl.hostname === '127.0.0.1') {
        await route.continue();
        return;
      }
      if (
        reqUrl.hostname === 'www.gstatic.com' &&
        reqUrl.pathname.startsWith(CANVASKIT_PREFIX)
      ) {
        const localFile = resolveCanvaskitFile(buildDir, reqUrl.pathname);
        if (localFile) {
          const body = fs.readFileSync(localFile);
          await route.fulfill({
            status: 200,
            contentType: contentTypeFor(localFile),
            body,
          });
          return;
        }
      }
      if (
        reqUrl.hostname === 'www.gstatic.com' &&
        reqUrl.pathname.startsWith(FIREBASEJS_PREFIX)
      ) {
        await route.continue();
        return;
      }
      await route.abort();
    });

    page = await context.newPage();
    page.on('console', (msg) => {
      const entry = `[${msg.type()}] ${msg.text()}`;
      consoleMessages.push(entry);
      if (
        msg.type() === 'error' &&
        !msg.text().includes('net::ERR_FAILED')
      ) {
        consoleErrors.push(entry);
      }
    });
    page.on('pageerror', (err) => {
      const entry = `[pageerror] ${err?.message ?? String(err)}`;
      consoleMessages.push(entry);
      pageErrors.push(entry);
    });

    await page.goto(inviteUrl, {
      waitUntil: 'domcontentloaded',
      timeout: BOOT_TIMEOUT_MS,
    });

    const deadline = Date.now() + BOOT_TIMEOUT_MS;
    while (Date.now() < deadline) {
      const snapshot = await page.evaluate(() => {
        const placeholder = document.querySelector('flt-semantics-placeholder');
        if (placeholder instanceof HTMLElement) {
          placeholder.click();
        }
        const host = document.querySelector('flt-semantics-host');
        if (!host) {
          return { text: '', href: window.location.href };
        }
        const parts = [];
        const walker = document.createTreeWalker(
          host,
          NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT,
        );
        let node = walker.nextNode();
        while (node) {
          if (node.nodeType === Node.ELEMENT_NODE) {
            const label = node.getAttribute('aria-label');
            if (label && label.trim()) {
              parts.push(label.trim());
            }
          } else if (node.nodeType === Node.TEXT_NODE) {
            const text = node.textContent?.trim();
            if (text) {
              parts.push(text);
            }
          }
          node = walker.nextNode();
        }
        return { text: parts.join(' | '), href: window.location.href };
      });
      semanticsText = snapshot.text;
      currentHref = snapshot.href;

      const failureTextHit = FAILURE_TEXTS.find((t) =>
        semanticsText.includes(t),
      );
      if (failureTextHit) {
        failureReason = `saw failure page "${failureTextHit}"`;
        break;
      }

      if (semanticsText.includes(JOIN_DIALOG_TITLE)) {
        const leakedReq = recordedRequests.find((r) => {
          if (r.url.includes(INVITE_TEST_BODY)) return true;
          if (r.postData.includes(INVITE_TEST_BODY)) return true;
          for (const [k, v] of Object.entries(r.headers)) {
            if (
              String(k).includes(INVITE_TEST_BODY) ||
              String(v).includes(INVITE_TEST_BODY)
            ) {
              return true;
            }
          }
          return false;
        });
        const leakedConsole = consoleMessages.find((m) =>
          m.includes(INVITE_TEST_BODY),
        );
        const routeError = [...consoleErrors, ...pageErrors].find((m) =>
          /route/i.test(m),
        );

        if (currentHref.includes('#join') || currentHref.includes(INVITE_TEST_BODY)) {
          failureReason = `address bar was not cleared (href=${currentHref})`;
        } else if (semanticsText.includes(INVITE_TEST_BODY)) {
          failureReason = 'join secret body appeared in semantics text';
        } else if (leakedReq) {
          failureReason = `join secret body appeared in request to ${leakedReq.url}`;
        } else if (leakedConsole) {
          failureReason = 'join secret body appeared in console message';
        } else if (routeError) {
          failureReason = `console/page error mentioned a route: ${routeError}`;
        } else {
          passed = true;
        }
        break;
      }

      await page.waitForTimeout(POLL_INTERVAL_MS);
    }

    if (!passed && !failureReason) {
      failureReason = `timed out after ${BOOT_TIMEOUT_MS}ms without showing "${JOIN_DIALOG_TITLE}" (href=${currentHref})`;
    }

    console.log(
      `Invite smoke recorded request URLs (${recordedRequests.length}):`,
    );
    for (const r of recordedRequests) {
      console.log(`  ${r.url}`);
    }
    const allErrors = [...pageErrors, ...consoleErrors];
    console.log(`Invite smoke console/page errors (${allErrors.length} total):`);
    for (const err of allErrors.slice(0, MAX_CONSOLE_ERRORS_PRINTED)) {
      console.log(`  ${err.replace(/\s+/g, ' ').slice(0, 200)}`);
    }

    if (passed) {
      console.log(`PASS: ${INVITE_CHECK_NAME}`);
      return true;
    }

    try {
      fs.mkdirSync(failureDir, { recursive: true });
      await page.screenshot({
        path: path.join(failureDir, 'invite_failure.png'),
        fullPage: true,
      });
      fs.writeFileSync(
        path.join(failureDir, 'invite_console.log'),
        consoleMessages.join('\n') + '\n',
        'utf8',
      );
      console.log(`Invite failure artifacts saved to: ${failureDir}`);
    } catch (artifactErr) {
      console.log(`Could not save invite failure artifacts: ${artifactErr}`);
    }
    console.log(`FAIL: ${INVITE_CHECK_NAME}: ${failureReason}`);
    return false;
  } catch (err) {
    console.log(
      `FAIL: ${INVITE_CHECK_NAME}: unexpected error: ${err?.message ?? String(err)}`,
    );
    return false;
  }
}

await main();
