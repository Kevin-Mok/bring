// The bring phone page. Plain ES module, no build step, no outside requests.
// Pure decisions are exported at the top and tested by page_test.mjs.
// Everything below the line only runs when a document is present.

const POLL_BUSY_MS = 500;
const POLL_IDLE_MS = 2000;
const STATE_MIN_GAP_MS = 1000;
const MAX_RENDERED_TURNS = 500;
const TOKEN_KEY = 'bring.token';

const LANES = ['Od', 'Codex', 'Zai', 'Free', 'Claude', 'Go'];
const MESSAGE_KINDS = ['UserSaid', 'AgentText', 'AgentTool'];
const INBOX_STATES = ['Ready', 'Failed'];
const ACTIVE_STATES = ['Queued', 'Running', 'Checking'];

function laneLabel(lane) {
  return String(lane || '').toLowerCase();
}

function brainLabel(brain) {
  if (!brain) return 'no brain';
  const parts = [laneLabel(brain.lane), String(brain.model || '').trim()];
  if (String(brain.effort || '').trim()) parts.push(String(brain.effort).trim());
  return parts.filter(Boolean).join(' ');
}

function brainLanes() {
  return LANES.slice();
}

function chatOrder(chats) {
  return (chats || [])
    .filter((c) => c && !c.archived)
    .slice()
    .sort((a, b) => (Number(b.last_ms) || 0) - (Number(a.last_ms) || 0) || String(a.id).localeCompare(String(b.id)));
}

function counts(state) {
  const chats = (state && state.chats) || [];
  const tasks = (state && state.tasks) || [];
  return {
    inbox: tasks.filter((t) => INBOX_STATES.includes(String(t.state))).length,
    archived: chats.filter((c) => c && c.archived).length,
  };
}

function projectBadge(chat) {
  const name = String((chat && chat.project) || '');
  if (!name) return '*';
  return name.slice(0, 1).toUpperCase();
}

function taskTone(state) {
  const name = String(state || '');
  if (name === 'Ready') return { label: 'Ready for approval', tone: 'ok' };
  if (name === 'Failed') return { label: 'Failed', tone: 'danger' };
  if (name === 'Running') return { label: 'Running', tone: 'warn' };
  if (name === 'Checking') return { label: 'Checking', tone: 'warn' };
  if (name === 'Merged') return { label: 'Merged', tone: 'ok' };
  if (name === 'Stopped') return { label: 'Stopped', tone: 'quiet' };
  return { label: 'Queued', tone: 'quiet' };
}

function canApprove(state) {
  return String(state || '') === 'Ready';
}

// An approval is deliberate: a ready task, and never a second tap while one is in flight.
function approveReady(state, sending) {
  return canApprove(state) && !sending;
}

// A draft leaves the composer only when the daemon accepted the message. Every other answer,
// including no answer at all, keeps the typed text so it can be sent again.
function keepsDraft(status) {
  const code = Number(status);
  return !(Number.isFinite(code) && code >= 200 && code < 300);
}

function foldEvents(chats, events, lastSeq, openChat) {
  const next = (chats || []).map((c) => ({ ...c, turns: [...((c && c.turns) || [])] }));
  let seq = Number(lastSeq) || 0;
  let reload = false;
  for (const e of events || []) {
    if (!e) continue;
    const n = Number(e.seq) || 0;
    if (n <= seq) continue;
    seq = n;
    const kind = String(e.kind || '');
    if (MESSAGE_KINDS.includes(kind)) {
      const target = next.find((c) => c.id === e.chat);
      if (!target) {
        reload = true;
        continue;
      }
      target.turns.push(e);
      if (typeof e.at_ms === 'number') target.last_ms = e.at_ms;
      if (kind === 'AgentText' && e.chat !== openChat) target.unread = (Number(target.unread) || 0) + 1;
    } else {
      reload = true;
    }
  }
  return { chats: next, lastSeq: seq, reload };
}

function pollDelay(busy, hidden) {
  if (hidden) return null;
  return busy ? POLL_BUSY_MS : POLL_IDLE_MS;
}

function freshState(currentSeq, snapshot) {
  if (!snapshot || !snapshot.state) return false;
  const incoming = Number(snapshot.state.seq);
  return Number.isFinite(incoming) && incoming >= (Number(currentSeq) || 0);
}

function parseToken(hash, href) {
  const raw = String(hash || '');
  const full = String(href || '');
  if (!raw.startsWith('#token=')) return { token: '', href: full, found: false };
  let token = '';
  try {
    token = new URLSearchParams(raw.slice(1)).get('token') || '';
  } catch {
    token = '';
  }
  if (!token) return { token: '', href: full, found: false };
  return { token, href: full.split('#')[0], found: true };
}

function actionRequest(name, payload = {}) {
  switch (String(name || '')) {
    case 'newChat':
      return { path: '/v1/chat', body: { project: payload.project || '', text: payload.text || '' } };
    case 'title':
      return { path: '/v1/title', body: { chat: payload.chat, title: payload.title } };
    case 'archive':
      return { path: '/v1/archive', body: { chat: payload.chat, on: Boolean(payload.on) } };
    case 'read':
      return { path: '/v1/read', body: { chat: payload.chat } };
    case 'note':
      return { path: '/v1/note', body: { text: payload.text } };
    case 'say':
      return { path: '/v1/say', body: { chat: payload.chat, text: payload.text } };
    case 'task':
      return {
        path: '/v1/task',
        body: {
          chat: payload.chat,
          project: payload.project,
          title: payload.title,
          brief: payload.brief,
          check: payload.check,
        },
      };
    case 'stop':
      return { path: '/v1/stop', body: { task: payload.task } };
    case 'brain':
      return { path: '/v1/brain', body: { chat: payload.chat, lane: payload.lane } };
    case 'approve':
      return { path: '/v1/approve', body: { task: payload.task } };
    case 'pause':
      return { path: '/v1/pause', body: { on: Boolean(payload.on) } };
    default:
      return null;
  }
}

const api = {
  POLL_BUSY_MS,
  POLL_IDLE_MS,
  STATE_MIN_GAP_MS,
  MAX_RENDERED_TURNS,
  TOKEN_KEY,
  MESSAGE_KINDS,
  laneLabel,
  brainLabel,
  brainLanes,
  chatOrder,
  counts,
  projectBadge,
  taskTone,
  canApprove,
  approveReady,
  keepsDraft,
  foldEvents,
  pollDelay,
  freshState,
  parseToken,
  actionRequest,
};

if (typeof module !== 'undefined' && module.exports) module.exports = api;

// ---------- runtime ----------

if (typeof document !== 'undefined') {
  const $ = (id) => document.getElementById(id);

  let db = { state: { seq: 0, paused: false, notes: [], chats: [], tasks: [] }, lanes: [], projects: [] };
  let token = '';
  let tokenMissing = false;
  let connected = true;
  let lastSeq = 0;
  let lastStateAt = 0;
  let pendingReload = false;
  let openChat = '';
  let view = 'home';
  let drawerOpen = false;
  let searchOpen = false;
  let searchText = '';
  let sheet = null;
  let sheetDraft = '';
  let timer = null;
  let noticeTimer = null;

  const drawer = $('drawer');
  const scrim = $('scrim');
  const chatScreen = $('chat-screen');
  const inboxScreen = $('inbox-screen');
  const archivedScreen = $('archived-screen');
  const homeHint = $('home-screen');
  const messages = $('messages');
  const composer = $('composer');
  const composerText = $('composer-text');
  const chatTitle = $('chat-title');
  const chatBrain = $('chat-brain');
  const chatProject = $('chat-project');
  const chatArchive = $('chat-archive');
  const composerMeta = $('composer-meta');
  const connection = $('connection');
  const sheetEl = $('sheet');
  const noticeEl = $('notice');

  function el(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text !== undefined) node.textContent = String(text);
    return node;
  }

  function currentChat() {
    return db.state.chats.find((c) => c.id === openChat) || null;
  }

  function currentTask(id) {
    return db.state.tasks.find((t) => t.id === id) || null;
  }

  function projectName(chat) {
    return (chat && chat.project) || 'all projects';
  }

  function showNotice(text) {
    noticeEl.textContent = String(text || '');
    noticeEl.hidden = false;
    clearTimeout(noticeTimer);
    noticeTimer = setTimeout(() => {
      noticeEl.hidden = true;
    }, 4000);
  }

  function setConnected(on) {
    connected = Boolean(on);
    renderConnection();
  }

  function renderConnection() {
    if (tokenMissing) {
      connection.textContent = 'No token. Open the link from scripts/phone.';
      connection.hidden = false;
      return;
    }
    connection.textContent = connected ? '' : 'Not connected. Retrying.';
    connection.hidden = Boolean(connected);
  }

  function saveToken(value) {
    token = String(value || '');
    tokenMissing = !token;
    try {
      if (token) localStorage.setItem(TOKEN_KEY, token);
      else localStorage.removeItem(TOKEN_KEY);
    } catch {
      // A private window may refuse storage; the in-memory token still works.
    }
  }

  function readToken() {
    let stored = '';
    try {
      stored = localStorage.getItem(TOKEN_KEY) || '';
    } catch {
      stored = '';
    }
    return stored;
  }

  // Takes the token out of a link, stores it, and replaces the entry so the address and the
  // history never show it again. True when the address carried one.
  function takeToken(hash, href) {
    const step = parseToken(hash, href);
    if (!step.found) return false;
    saveToken(step.token);
    try {
      history.replaceState(null, '', step.href);
    } catch {
      // Some browser modes refuse history edits; the token is already stored.
    }
    return true;
  }

  function startTokenStep() {
    if (takeToken(location.hash, location.href)) return;
    saveToken(readToken());
  }

  function lostToken() {
    saveToken('');
    renderConnection();
    renderAll();
  }

  async function request(path, options = {}) {
    if (!token) throw new Error('No token');
    const headers = { Authorization: 'Bearer ' + token };
    if (options.body !== undefined) headers['Content-Type'] = 'application/json';
    let res;
    try {
      res = await fetch(path, {
        method: options.method || 'GET',
        headers,
        body: options.body === undefined ? undefined : JSON.stringify(options.body),
      });
    } catch (e) {
      setConnected(false);
      throw new Error('Not connected');
    }
    if (res.status === 401) {
      lostToken();
      throw new Error('The token expired. Open a new link.');
    }
    let data = null;
    try {
      data = await res.json();
    } catch {
      data = null;
    }
    if (!res.ok) {
      setConnected(true);
      throw new Error((data && data.error) || 'Request failed (' + res.status + ')');
    }
    setConnected(true);
    return data;
  }

  async function post(name, payload) {
    const req = actionRequest(name, payload);
    if (!req) throw new Error('Unknown action');
    return request(req.path, { method: 'POST', body: req.body });
  }

  function normalizeState(snap) {
    const state = (snap && snap.state) || {};
    return {
      state: {
        seq: Number(state.seq) || 0,
        paused: Boolean(state.paused),
        notes: Array.isArray(state.notes) ? state.notes : [],
        chats: Array.isArray(state.chats) ? state.chats : [],
        tasks: Array.isArray(state.tasks) ? state.tasks : [],
      },
      lanes: Array.isArray(snap && snap.lanes) ? snap.lanes : [],
      projects: Array.isArray(snap && snap.projects) ? snap.projects : [],
    };
  }

  async function loadState() {
    const raw = await request('/v1/state');
    if (!raw || !raw.state) throw new Error('The daemon sent no state.');
    const snap = normalizeState(raw);
    const incoming = Number(snap.state.seq) || 0;
    if (!freshState(Number(lastSeq) || 0, snap) && lastSeq > 0) return;
    lastStateAt = Date.now();
    pendingReload = false;
    db = snap;
    lastSeq = Math.max(Number(lastSeq) || 0, incoming);
    if (openChat && !currentChat()) {
      openChat = '';
      if (view === 'chat') view = 'home';
    }
    renderAll();
  }

  function schedule(ms) {
    clearTimeout(timer);
    if (document.hidden || !token) return;
    timer = setTimeout(tick, ms);
  }

  async function tick() {
    if (document.hidden || !token) return;
    try {
      if (pendingReload && Date.now() - lastStateAt >= STATE_MIN_GAP_MS) {
        await loadState();
      } else {
        const since = Number(lastSeq) || 0;
        const events = await request('/v1/events?since=' + since);
        if (Array.isArray(events) && events.length) {
          const folded = foldEvents(db.state.chats, events, lastSeq, openChat);
          lastSeq = folded.lastSeq;
          if (folded.reload) {
            if (Date.now() - lastStateAt >= STATE_MIN_GAP_MS) await loadState();
            else pendingReload = true;
          } else {
            db.state.chats = folded.chats;
            renderDrawer();
            if (view === 'chat' && !sheet) renderChat();
            else if (!sheet) renderTaskSection();
          }
        }
      }
      setConnected(true);
    } catch (e) {
      if (e && e.message === 'The token expired. Open a new link.') {
        tokenMissing = true;
        renderConnection();
        renderAll();
        return;
      }
      setConnected(false);
    }
    const chat = currentChat();
    schedule(pollDelay(Boolean(chat && chat.busy), false));
  }

  function renderAll() {
    renderDrawer();
    renderView();
    renderChat();
    renderInbox();
    renderArchived();
    renderSheet();
  }

  function renderDrawer() {
    const meta = counts(db.state);
    $('inbox-count').textContent = String(meta.inbox);
    $('archived-count').textContent = String(meta.archived);
    renderConnection();
    renderChatList();
    renderTaskSection();
  }

  function renderChatList() {
    const list = $('chat-list');
    const query = searchText.trim().toLowerCase();
    list.replaceChildren();
    const chats = chatOrder(db.state.chats).filter((c) => {
      if (!query) return true;
      return String(c.title || '').toLowerCase().includes(query);
    });
    if (!chats.length) {
      list.append(
        el(
          'li',
          'empty',
          tokenMissing ? 'Open the link from scripts/phone.' : query ? 'No chat matches that search.' : 'No chats yet. Tap New chat.',
        ),
      );
      return;
    }
    for (const chat of chats) {
      const li = el('li');
      const button = el('button', 'chat-row');
      button.type = 'button';
      button.setAttribute('aria-label', chat.title + ', ' + projectName(chat));
      const badge = el('span', 'badge', projectBadge(chat));
      const title = el('span', 'chat-name', chat.title || 'Untitled chat');
      const dot = el('span', 'dot');
      dot.hidden = !(Number(chat.unread) > 0);
      dot.setAttribute('aria-label', 'Unread');
      button.append(badge, title, dot);
      button.addEventListener('click', () => openChatAndRender(chat.id));
      li.append(button);
      list.append(li);
    }
  }

  function renderTaskSection() {
    const section = $('task-section');
    const list = $('task-list');
    const active = db.state.tasks.filter((t) => ACTIVE_STATES.includes(String(t.state)));
    section.hidden = active.length === 0;
    list.replaceChildren();
    for (const task of active) {
      const li = el('li');
      const row = el('div', 'task-row');
      const badge = el('span', 'badge', task.project ? task.project.slice(0, 1).toUpperCase() : '*');
      const body = el('span', 'task-body');
      body.append(el('span', 'task-title', task.title || task.id));
      body.append(el('span', 'quiet small', projectName({ project: task.project }) + ' · ' + taskTone(task.state).label));
      const stop = el('button', 'small-button', 'Stop');
      stop.type = 'button';
      stop.setAttribute('aria-label', 'Stop task ' + (task.title || task.id));
      stop.addEventListener('click', () => run(() => post('stop', { task: task.id }).then(() => loadState())));
      row.append(badge, body, stop);
      li.append(row);
      list.append(li);
    }
  }

  function renderView() {
    const isChat = view === 'chat' && Boolean(currentChat());
    if (!isChat && view === 'chat') view = 'home';
    document.body.classList.toggle('view-chat', view === 'chat');
    document.body.classList.toggle('view-panel', view === 'inbox' || view === 'archived');
    document.body.classList.toggle('home', view === 'home');
    document.body.classList.toggle('drawer-open', drawerOpen && view === 'chat');
    chatScreen.hidden = view !== 'chat';
    inboxScreen.hidden = view !== 'inbox';
    archivedScreen.hidden = view !== 'archived';
    homeHint.hidden = view !== 'home';
    scrim.hidden = !(drawerOpen && view === 'chat');
  }

  function renderChat() {
    const chat = currentChat();
    if (!chat) {
      chatTitle.textContent = '';
      return;
    }
    const label = chat.title || 'Untitled chat';
    chatTitle.textContent = label;
    chatTitle.setAttribute('aria-label', 'Rename ' + label);
    chatProject.textContent = projectName(chat);
    composerMeta.textContent = projectName(chat) + ' · ' + brainLabel(chat.brain);
    chatArchive.textContent = chat.archived ? 'Restore' : 'Archive';
    chatArchive.setAttribute('aria-label', (chat.archived ? 'Restore ' : 'Archive ') + label);
    if (chatBrain.options.length !== LANES.length) {
      chatBrain.replaceChildren();
      for (const lane of LANES) {
        const option = el('option', '', laneLabel(lane));
        option.value = lane;
        chatBrain.append(option);
      }
    }
    chatBrain.value = String((chat.brain && chat.brain.lane) || 'Claude');

    const wasAtBottom = messages.scrollTop + messages.clientHeight >= messages.scrollHeight - 20;
    messages.replaceChildren();
    const shown = (chat.turns || []).filter((t) => MESSAGE_KINDS.includes(String(t.kind)));
    if (shown.length > MAX_RENDERED_TURNS) {
      messages.append(el('p', 'quiet small', 'Earlier messages are hidden.'));
    }
    const visible = shown.slice(-MAX_RENDERED_TURNS);
    for (const turn of visible) {
      const kind = String(turn.kind);
      const row = el('article', 'msg ' + (kind === 'UserSaid' ? 'from-user' : kind === 'AgentTool' ? 'from-tool' : 'from-agent'));
      row.append(el('p', 'msg-who', kind === 'UserSaid' ? 'You' : kind === 'AgentTool' ? 'Tool' : 'CTO'));
      row.append(el('p', kind === 'AgentTool' ? 'msg-text mono' : 'msg-text', turn.text || ''));
      messages.append(row);
    }
    if (!visible.length) messages.append(el('p', 'empty', 'No messages yet. Type below.'));
    if (wasAtBottom) messages.scrollTop = messages.scrollHeight;
  }

  function renderInbox() {
    const list = $('inbox-list');
    list.replaceChildren();
    const tasks = db.state.tasks.filter((t) => INBOX_STATES.includes(String(t.state)));
    if (!tasks.length) {
      list.append(el('p', 'empty', 'Nothing waiting for you.'));
      return;
    }
    for (const task of tasks) {
      list.append(taskCard(task));
    }
  }

  function taskCard(task) {
    const card = el('article', 'card');
    const top = el('div', 'card-top');
    top.append(el('span', 'badge', task.project ? task.project.slice(0, 1).toUpperCase() : '*'));
    top.append(el('span', 'quiet small', projectName({ project: task.project })));
    const tone = taskTone(task.state);
    top.append(el('span', 'tone ' + tone.tone, tone.label));
    card.append(top);
    card.append(el('h3', 'card-title', task.title || task.id));
    const note = el('p', 'card-note', (task.note || '').slice(0, 140) || 'No note yet.');
    card.append(note);
    const buttons = el('div', 'card-actions');
    const review = el('button', 'small-button', canApprove(task.state) ? 'Review and approve' : 'Show whole note');
    review.type = 'button';
    review.setAttribute('aria-label', 'Show task ' + (task.title || task.id));
    review.addEventListener('click', () => {
      sheetDraft = '';
      sheet = { kind: 'task', task: task.id };
      renderSheet();
    });
    buttons.append(review);
    if (canApprove(task.state)) {
      const stop = el('button', 'small-button quiet-button', 'Stop');
      stop.type = 'button';
      stop.addEventListener('click', () => run(() => post('stop', { task: task.id }).then(() => loadState())));
      buttons.append(stop);
    }
    card.append(buttons);
    return card;
  }

  function renderArchived() {
    const list = $('archived-list');
    list.replaceChildren();
    const chats = db.state.chats.filter((c) => c.archived).slice().sort((a, b) => (Number(b.last_ms) || 0) - (Number(a.last_ms) || 0));
    if (!chats.length) {
      list.append(el('p', 'empty', 'No archived chats.'));
      return;
    }
    for (const chat of chats) {
      const card = el('article', 'card');
      const top = el('div', 'card-top');
      top.append(el('span', 'badge', projectBadge(chat)));
      top.append(el('span', 'quiet small', projectName(chat)));
      card.append(top);
      card.append(el('h3', 'card-title', chat.title || 'Untitled chat'));
      const buttons = el('div', 'card-actions');
      const open = el('button', 'small-button', 'Open');
      open.type = 'button';
      open.addEventListener('click', () => openChatAndRender(chat.id));
      const restore = el('button', 'small-button quiet-button', 'Restore');
      restore.type = 'button';
      restore.setAttribute('aria-label', 'Restore ' + (chat.title || 'chat'));
      restore.addEventListener('click', () => run(() => post('archive', { chat: chat.id, on: false }).then(() => loadState())));
      buttons.append(open, restore);
      card.append(buttons);
      list.append(card);
    }
  }

  function renderSheet() {
    if (!sheet) {
      if (sheetEl.open) sheetEl.close();
      sheetEl.replaceChildren();
      return;
    }
    sheetEl.replaceChildren();
    const body = el('div', 'sheet-body');
    const title = el('h2', 'sheet-title', sheetTitle());
    const head = el('div', 'sheet-head');
    head.append(title);
    const close = el('button', 'small-button quiet-button', 'Close');
    close.type = 'button';
    close.setAttribute('aria-label', 'Close');
    close.addEventListener('click', closeSheet);
    head.append(close);
    body.replaceChildren(head, sheetContent());
    sheetEl.append(body);
    if (!sheetEl.open) sheetEl.showModal();
    const focus = sheetEl.querySelector('input, textarea, select') || sheetEl.querySelector('button');
    if (focus) focus.focus();
  }

  function sheetTitle() {
    if (!sheet) return '';
    if (sheet.kind === 'new') return 'New chat';
    if (sheet.kind === 'rename') return 'Rename chat';
    if (sheet.kind === 'task') return 'Task';
    if (sheet.kind === 'settings') return 'Settings';
    return '';
  }

  function sheetContent() {
    const body = el('div', 'sheet-content');
    if (sheet.kind === 'new') {
      const labelProject = el('label', 'field', 'Project');
      const select = el('select', 'input');
      const all = el('option', '', 'All projects');
      all.value = '';
      select.append(all);
      for (const project of db.projects) {
        const option = el('option', '', project.name);
        option.value = project.name;
        select.append(option);
      }
      if (sheet.project) select.value = sheet.project;
      labelProject.append(select);
      body.append(labelProject);
      const labelText = el('label', 'field', 'First message');
      const text = el('textarea', 'input', sheetDraft);
      text.rows = 4;
      text.addEventListener('input', () => {
        sheetDraft = text.value;
      });
      labelText.append(text);
      body.append(labelText);
      const create = el('button', 'primary-button', 'Start chat');
      create.type = 'button';
      create.addEventListener('click', () => {
        const message = sheetDraft.trim();
        if (!message) {
          showNotice('Type a first message.');
          return;
        }
        run(async () => {
          const answer = await post('newChat', { project: select.value, text: message });
          sheet = null;
          sheetDraft = '';
          renderSheet();
          await loadState();
          if (answer && answer.id) openChatAndRender(answer.id);
        });
      });
      body.append(create);
      return body;
    }
    if (sheet.kind === 'rename') {
      const input = el('input', 'input');
      input.value = sheetDraft || sheet.title || '';
      input.maxLength = 120;
      input.addEventListener('input', () => {
        sheetDraft = input.value;
      });
      body.append(input);
      const save = el('button', 'primary-button', 'Save title');
      save.type = 'button';
      save.addEventListener('click', () => {
        const title = sheetDraft.trim();
        if (!title) {
          showNotice('A chat needs a title.');
          return;
        }
        run(async () => {
          await post('title', { chat: sheet.chat, title });
          sheet = null;
          renderSheet();
          await loadState();
        });
      });
      body.append(save);
      return body;
    }
    if (sheet.kind === 'task') {
      const task = currentTask(sheet.task);
      if (!task) {
        body.append(el('p', 'empty', 'That task is gone.'));
        return body;
      }
      body.append(el('p', 'quiet small', projectName({ project: task.project }) + ' · ' + taskTone(task.state).label));
      body.append(el('h3', 'card-title', task.title || task.id));
      const note = el('p', 'card-note whole-note', task.note || 'No note yet.');
      body.append(note);
      const why = task.check ? 'Check: ' + task.check : 'No check command.';
      body.append(el('p', 'quiet small mono', why));
      if (approveReady(task.state, Boolean(sheet && sheet.sending))) {
        const approve = el('button', 'primary-button', 'Approve and merge');
        approve.type = 'button';
        approve.setAttribute('aria-label', 'Approve and merge ' + (task.title || task.id));
        approve.addEventListener('click', () => {
          if (!sheet) return;
          // Check the latest state again: a stale sheet must not approve, and one tap approves once.
          const fresh = currentTask(task.id);
          if (!fresh || !approveReady(fresh.state, Boolean(sheet.sending))) {
            showNotice(fresh ? 'That task is not ready to approve any more.' : 'That task is gone.');
            run(() => loadState());
            return;
          }
          sheet.sending = true;
          approve.disabled = true;
          run(async () => {
            try {
              await post('approve', { task: fresh.id });
            } catch (e) {
              // The refusal stays on screen as text, and the sheet re-checks the task.
              showNotice((e && e.message) || 'The approval failed.');
              sheet.sending = false;
              await loadState();
              renderSheet();
              return;
            }
            sheet = null;
            renderSheet();
            await loadState();
          });
        });
        body.append(approve);
      }
      return body;
    }
    if (sheet.kind === 'settings') {
      body.append(el('p', 'field-label', 'Approvals'));
      body.append(el('p', 'quiet small', 'Merging waits for your keypress unless a project is set to auto.'));
      body.append(el('p', 'field-label', 'Launches'));
      const pause = el('button', 'primary-button', db.state.paused ? 'Resume launches' : 'Pause launches');
      pause.type = 'button';
      pause.addEventListener('click', () => run(() => post('pause', { on: !db.state.paused }).then(() => loadState())));
      body.append(pause);
      body.append(el('p', 'field-label', 'Token'));
      body.append(el('p', 'quiet small', token ? 'Stored on this phone.' : 'No token. Open the link from scripts/phone.'));
      body.append(el('p', 'field-label', 'Projects'));
      body.append(el('p', 'quiet small', db.projects.length ? db.projects.map((p) => p.name).join(', ') : 'No projects yet.'));
      return body;
    }
    return body;
  }

  function closeSheet() {
    sheet = null;
    sheetDraft = '';
    if (sheetEl.open) sheetEl.close();
    renderSheet();
    renderAll();
  }

  function openChatAndRender(id) {
    openChat = id;
    view = 'chat';
    drawerOpen = false;
    searchOpen = false;
    $('search-row').hidden = true;
    chatBrain.value = '';
    renderView();
    renderChat();
    const chat = currentChat();
    if (chat) chat.unread = 0;
    setTimeout(() => messages.scrollTop = messages.scrollHeight, 0);
    if (token) run(() => post('read', { chat: id }).catch(() => null));
    renderDrawer();
  }

  function goHome() {
    openChat = '';
    drawerOpen = false;
    view = 'home';
    renderView();
  }

  function toggleSearch() {
    searchOpen = !searchOpen;
    $('search-row').hidden = !searchOpen;
    const toggle = $('search-toggle');
    toggle.setAttribute('aria-expanded', searchOpen ? 'true' : 'false');
    if (searchOpen) $('search').focus();
    else {
      searchText = '';
      $('search').value = '';
      renderChatList();
    }
  }

  function run(fn) {
    Promise.resolve()
      .then(fn)
      .catch((e) => showNotice((e && e.message) || 'Something went wrong.'));
  }

  function bind() {
    $('search-toggle').addEventListener('click', toggleSearch);
    $('search').addEventListener('input', (e) => {
      searchText = e.target.value || '';
      renderChatList();
    });
    $('inbox-row').addEventListener('click', () => {
      view = 'inbox';
      drawerOpen = false;
      renderView();
    });
    $('archived-row').addEventListener('click', () => {
      view = 'archived';
      drawerOpen = false;
      renderView();
    });
    $('new-chat').addEventListener('click', () => {
      sheet = { kind: 'new', project: '' };
      sheetDraft = '';
      renderSheet();
    });
    $('settings').addEventListener('click', () => {
      sheet = { kind: 'settings' };
      sheetDraft = '';
      renderSheet();
    });
    $('chat-back').addEventListener('click', goHome);
    $('inbox-back').addEventListener('click', goHome);
    $('archived-back').addEventListener('click', goHome);
    chatTitle.addEventListener('click', () => {
      const chat = currentChat();
      if (!chat) return;
      sheet = { kind: 'rename', chat: chat.id, title: chat.title };
      sheetDraft = chat.title || '';
      renderSheet();
    });
    chatBrain.addEventListener('change', () => {
      const chat = currentChat();
      if (!chat) return;
      run(() => post('brain', { chat: chat.id, lane: chatBrain.value }).then(() => loadState()));
    });
    chatArchive.addEventListener('click', () => {
      const chat = currentChat();
      if (!chat) return;
      const on = !chat.archived;
      run(async () => {
        await post('archive', { chat: chat.id, on });
        if (on) goHome();
        await loadState();
      });
    });
    scrim.addEventListener('click', () => {
      drawerOpen = false;
      renderView();
    });
    $('drawer-edge').addEventListener('click', () => {
      drawerOpen = true;
      renderView();
    });
    composer.addEventListener('submit', (e) => {
      e.preventDefault();
      const text = composerText.value.trim();
      if (!text) return;
      const chat = currentChat();
      if (!chat) return;
      run(async () => {
        let status = null;
        try {
          await post('say', { chat: chat.id, text });
          status = 200;
        } finally {
          // The typed text stays after any failure, so it can be sent again.
          if (!keepsDraft(status)) {
            composerText.value = '';
            composerText.focus();
          }
        }
      });
    });
    composerText.addEventListener('keydown', (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key === 'Enter') composer.requestSubmit();
    });
    sheetEl.addEventListener('close', () => {
      sheet = null;
      sheetDraft = '';
    });
    // A link tapped while the page is already up only changes the hash, so the first load's
    // step never ran. Take the token and clean that history entry as well.
    window.addEventListener('hashchange', () => {
      if (!takeToken(location.hash, location.href)) return;
      renderConnection();
      renderAll();
      loadState().catch(() => setConnected(false));
      schedule(0);
    });
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) clearTimeout(timer);
      else schedule(0);
    });
    bindSwipe();
  }

  function bindSwipe() {
    let x0 = 0;
    let y0 = 0;
    document.addEventListener(
      'touchstart',
      (e) => {
        const touch = e.changedTouches[0];
        x0 = touch.clientX;
        y0 = touch.clientY;
      },
      { passive: true },
    );
    document.addEventListener(
      'touchend',
      (e) => {
        const touch = e.changedTouches[0];
        const dx = touch.clientX - x0;
        const dy = Math.abs(touch.clientY - y0);
        if (dy > 60) return;
        if (view === 'chat' && !drawerOpen && x0 <= 24 && dx >= 60) {
          drawerOpen = true;
          renderView();
        } else if (drawerOpen && dx <= -60) {
          drawerOpen = false;
          renderView();
        }
      },
      { passive: true },
    );
  }

  async function boot() {
    startTokenStep();
    bind();
    renderConnection();
    renderAll();
    if (!token) return;
    try {
      await loadState();
    } catch (e) {
      if (e && e.message === 'The token expired. Open a new link.') return;
      setConnected(false);
    }
    schedule(0);
  }

  boot();
}
