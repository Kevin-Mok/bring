// Tests for the phone page's exported decisions. Run: node --test web/page_test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const app = require('./app.js');

const event = (seq, kind, chat, text = '') => ({
  seq,
  at_ms: seq * 1000,
  kind,
  chat,
  task: '',
  text,
});

const chat = (id, last, extra = {}) => ({
  id,
  title: id.toUpperCase(),
  project: '',
  archived: false,
  last_ms: last,
  brain: { lane: 'Claude', model: 'sonnet', effort: 'low' },
  session: '',
  context_tokens: 0,
  busy: false,
  unread: 0,
  turns: [],
  ...extra,
});

const task = (id, state, extra = {}) => ({
  id,
  chat: '',
  project: 'quotarev',
  title: id,
  brief: '',
  check: 'true',
  state,
  lane: null,
  tries: 0,
  started_ms: 0,
  note: '',
  ...extra,
});

const state = (chats = [], tasks = []) => ({ seq: 0, paused: false, notes: [], chats, tasks });

test('chat order is newest first and leaves archived chats out', () => {
  const got = app.chatOrder([
    chat('a', 10),
    chat('b', 30, { archived: true }),
    chat('c', 20),
  ]);
  assert.deepEqual(got.map((c) => c.id), ['c', 'a']);
});

test('chat order is stable when two chats share a timestamp', () => {
  const got = app.chatOrder([chat('b', 10), chat('a', 10)]);
  assert.deepEqual(got.map((c) => c.id), ['a', 'b']);
});

test('counts reports approvals-needed tasks and archived chats', () => {
  const got = app.counts(
    state(
      [chat('a', 1), chat('b', 2, { archived: true }), chat('c', 3, { archived: true })],
      [task('one', 'Ready'), task('two', 'Failed'), task('three', 'Running'), task('four', 'Merged')],
    ),
  );
  assert.deepEqual(got, { inbox: 2, archived: 2 });
});

test('a project becomes its first letter and all projects become a star', () => {
  assert.equal(app.projectBadge(chat('a', 1, { project: 'quotarev' })), 'Q');
  assert.equal(app.projectBadge(chat('a', 1, { project: 'fondly' })), 'F');
  assert.equal(app.projectBadge(chat('a', 1, { project: '' })), '*');
  assert.equal(app.projectBadge(chat('a', 1, { project: '9lives' })), '9');
});

test('the brain label names the lane, model and effort', () => {
  assert.equal(app.brainLabel({ lane: 'Claude', model: 'sonnet', effort: 'low' }), 'claude sonnet low');
  assert.equal(app.brainLabel({ lane: 'Od', model: 'opendesign/deepseek-v4.1-flash-eco', effort: '' }), 'od opendesign/deepseek-v4.1-flash-eco');
  assert.equal(app.laneLabel('Free'), 'free');
  assert.equal(app.laneLabel('Claude'), 'claude');
});

test('the brain menu never offers agy', () => {
  const lanes = app.brainLanes();
  assert.equal(lanes.includes('Agy'), false);
  assert.deepEqual(lanes, ['Od', 'Codex', 'Zai', 'Free', 'Claude', 'Go']);
});

test('folding adds a message event to its own chat only', () => {
  const got = app.foldEvents([chat('a', 1), chat('b', 2)], [event(3, 'UserSaid', 'a', 'hi')], 2, 'a');
  assert.equal(got.lastSeq, 3);
  assert.equal(got.reload, false);
  assert.equal(got.chats.find((c) => c.id === 'a').turns.length, 1);
  assert.equal(got.chats.find((c) => c.id === 'a').turns[0].text, 'hi');
  assert.equal(got.chats.find((c) => c.id === 'b').turns.length, 0);
  assert.equal(got.chats.find((c) => c.id === 'a').last_ms, 3000);
});

test('folding adds agent text and a tool call without mixing chats', () => {
  const before = [chat('a', 1), chat('b', 2)];
  const got = app.foldEvents(
    before,
    [event(3, 'AgentText', 'b', 'done'), event(4, 'AgentTool', 'b', 'edit src/main.rs')],
    2,
    'a',
  );
  assert.equal(got.chats.find((c) => c.id === 'b').turns.length, 2);
  assert.equal(got.chats.find((c) => c.id === 'b').turns[1].text, 'edit src/main.rs');
  assert.equal(before[1].turns.length, 0, 'input chats are not changed');
});

test('an agent reply to a closed chat raises its unread count', () => {
  const got = app.foldEvents([chat('a', 1), chat('b', 2)], [event(3, 'AgentText', 'b', 'done')], 2, 'a');
  assert.equal(got.chats.find((c) => c.id === 'b').unread, 1);
  assert.equal(got.chats.find((c) => c.id === 'a').unread, 0);
});

test('folding ignores events already shown and never lowers the sequence', () => {
  const got = app.foldEvents([chat('a', 10)], [event(9, 'UserSaid', 'a', 'old'), event(11, 'UserSaid', 'a', 'new')], 10, 'a');
  assert.equal(got.lastSeq, 11);
  assert.deepEqual(got.chats[0].turns.map((t) => t.text), ['new']);
});

test('any other kind asks for a fresh state instead of being folded', () => {
  const got = app.foldEvents([chat('a', 1)], [event(2, 'TaskPassed', '', 'diff'), event(3, 'Paused', '')], 1, 'a');
  assert.equal(got.lastSeq, 3);
  assert.equal(got.reload, true);
  assert.equal(got.chats[0].turns.length, 0);
});

test('a message for an unknown chat asks for a fresh state', () => {
  const got = app.foldEvents([chat('a', 1)], [event(2, 'AgentText', 'ghost', 'boo')], 1, '');
  assert.equal(got.reload, true);
});

test('poll delay follows the open chat and the hidden tab', () => {
  assert.equal(app.pollDelay(true, false), 500);
  assert.equal(app.pollDelay(false, false), 2000);
  assert.equal(app.pollDelay(true, true), null);
  assert.equal(app.pollDelay(false, true), null);
});

test('an older state answer is refused', () => {
  assert.equal(app.freshState(10, { state: { seq: 10 } }), true);
  assert.equal(app.freshState(10, { state: { seq: 11 } }), true);
  assert.equal(app.freshState(10, { state: { seq: 9 } }), false);
  assert.equal(app.freshState(10, null), false);
  assert.equal(app.freshState(10, { state: {} }), false);
});

test('the token step reads the hash and leaves a clean address', () => {
  const got = app.parseToken('#token=abc', 'https://phone.example:8443/session');
  assert.deepEqual(got, { token: 'abc', href: 'https://phone.example:8443/session', found: true });
});

test('the token step decodes a token and drops the hash', () => {
  const got = app.parseToken('#token=a%20b', 'https://phone.example:8443/?x=1#token=a%20b');
  assert.equal(got.token, 'a b');
  assert.equal(got.href, 'https://phone.example:8443/?x=1');
  assert.equal(got.found, true);
});

test('the token step leaves an unrelated address alone', () => {
  assert.deepEqual(app.parseToken('', 'https://phone.example:8443/'), {
    token: '',
    href: 'https://phone.example:8443/',
    found: false,
  });
  assert.deepEqual(app.parseToken('#token=', 'https://phone.example:8443/'), {
    token: '',
    href: 'https://phone.example:8443/',
    found: false,
  });
});

test('a token that arrives after the first load is stored and cleared too', () => {
  const js = readFileSync(join(here, 'app.js'), 'utf8');
  // Tapping the link while the page is already up is a same-document hash change: without this
  // the hash stays in the address bar and back or forward shows the token again.
  assert.match(js, /addEventListener\(\s*'hashchange'/, 'a later link must still be taken and cleaned');
  assert.equal(js.includes('pushState'), false, 'the token entry is replaced, never added to history');
  assert.match(js, /history\.replaceState\(null, '', /, 'the address is cleaned with replaceState');
  assert.equal(/location\.hash\s*=/.test(js), false, 'setting the hash would leave a token entry behind');
});

test('each action maps to one API path and body', () => {
  assert.deepEqual(app.actionRequest('say', { chat: 'c1', text: 'hi' }), {
    path: '/v1/say',
    body: { chat: 'c1', text: 'hi' },
  });
  assert.deepEqual(app.actionRequest('read', { chat: 'c1' }), { path: '/v1/read', body: { chat: 'c1' } });
  assert.deepEqual(app.actionRequest('archive', { chat: 'c1', on: true }), {
    path: '/v1/archive',
    body: { chat: 'c1', on: true },
  });
  assert.deepEqual(app.actionRequest('brain', { chat: 'c1', lane: 'Codex' }), {
    path: '/v1/brain',
    body: { chat: 'c1', lane: 'Codex' },
  });
  assert.deepEqual(app.actionRequest('approve', { task: 't1' }), { path: '/v1/approve', body: { task: 't1' } });
  assert.deepEqual(app.actionRequest('pause', { on: false }), { path: '/v1/pause', body: { on: false } });
  assert.equal(app.actionRequest('nope', {}), null);
});

test('task tone never relies on colour alone', () => {
  assert.deepEqual(app.taskTone('Ready'), { label: 'Ready for approval', tone: 'ok' });
  assert.deepEqual(app.taskTone('Failed'), { label: 'Failed', tone: 'danger' });
  assert.deepEqual(app.taskTone('Running'), { label: 'Running', tone: 'warn' });
  assert.deepEqual(app.taskTone('Queued'), { label: 'Queued', tone: 'quiet' });
  assert.deepEqual(app.taskTone('Merged'), { label: 'Merged', tone: 'ok' });
});

test('a task is approvable only when it is ready', () => {
  assert.equal(app.canApprove('Ready'), true);
  assert.equal(app.canApprove('Failed'), false);
  assert.equal(app.canApprove('Running'), false);
});

test('an approve is deliberate: only for a ready task and only once', () => {
  assert.equal(app.approveReady('Ready', false), true);
  assert.equal(app.approveReady('Ready', true), false, 'a second tap while it is in flight must not fire');
  assert.equal(app.approveReady('Failed', false), false);
  assert.equal(app.approveReady('Running', false), false);
  assert.equal(app.approveReady('Merged', false), false);
  assert.equal(app.approveReady('Stopped', false), false);
  assert.equal(app.approveReady('Queued', false), false);
});

test('a draft leaves the composer only when the daemon accepted the message', () => {
  // Every failure keeps the typed text: an expired token, a denial, a server error, and no answer.
  assert.equal(app.keepsDraft(401), true);
  assert.equal(app.keepsDraft(403), true);
  assert.equal(app.keepsDraft(500), true);
  assert.equal(app.keepsDraft(503), true);
  assert.equal(app.keepsDraft(null), true, 'no answer at all: the network failed');
  assert.equal(app.keepsDraft(undefined), true);
  assert.equal(app.keepsDraft(200), false, 'only an accepted message clears it');
  assert.equal(app.keepsDraft(204), false);
});

test('the page has no innerHTML, eval or remote request', () => {
  const files = readdirSync(here).filter((name) => /\.(html|js|css|json|svg)$/.test(name) && name !== 'page_test.mjs');
  assert.ok(files.length >= 5, `found ${files.join(', ')}`);
  for (const name of files) {
    const text = readFileSync(join(here, name), 'utf8');
    for (const bad of ['innerHTML', 'outerHTML', 'insertAdjacentHTML', 'document.write', 'eval(', 'new Function']) {
      assert.equal(text.includes(bad), false, `${name} contains ${bad}`);
    }
    for (const bad of [/https?:\/\/[^\s"'<>]+/]) {
      const found = text.match(bad);
      // The SVG namespace is an identifier, not a request. Nothing else may be remote.
      if (found) assert.ok(found.every((u) => u.startsWith('http://www.w3.org/')), `${name} reaches ${found[0]}`);
    }
  }
  const html = readFileSync(join(here, 'index.html'), 'utf8');
  assert.match(html, /Content-Security-Policy/);
  assert.match(html, /default-src 'self'/);
  assert.equal(html.includes('unsafe-inline'), false);
  assert.equal(html.includes('unsafe-eval'), false);
});

test('the phone page declares its viewport, keyboard and safe areas', () => {
  const html = readFileSync(join(here, 'index.html'), 'utf8');
  assert.match(html, /interactive-widget=resizes-content/);
  assert.match(html, /viewport-fit=cover/);
  const css = readFileSync(join(here, 'style.css'), 'utf8');
  assert.match(css, /100dvh/);
  assert.match(css, /env\(safe-area-inset-bottom\)/);
  assert.match(css, /prefers-reduced-motion/);
  assert.match(css, /min-height:\s*44px/);
});

test('the chat header and the drawer edge hold their layout limits', () => {
  const css = readFileSync(join(here, 'style.css'), 'utf8');
  // One auto grid track grew past the viewport and pushed the chat 48 px sideways at 412 px.
  assert.match(css, /\.chat-head\s*\{[^}]*grid-template-columns:\s*minmax\(0, 1fr\)/);
  // The drawer edge is a tap target as well as a swipe strip, so it cannot be thinner than a thumb.
  assert.match(css, /\.edge\s*\{[^}]*width:\s*44px/);
});

test('the manifest installs the page to the home screen', () => {
  const m = JSON.parse(readFileSync(join(here, 'manifest.json'), 'utf8'));
  assert.equal(m.name, 'bring');
  assert.equal(m.start_url, '/');
  assert.equal(m.display, 'standalone');
  assert.equal(m.background_color, '#0d1117');
  assert.equal(m.theme_color, '#0d1117');
  assert.ok(m.icons.some((i) => i.src === '/icon.svg'));
});
