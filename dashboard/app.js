/**
 * DevDrive — Pre-Drive Dashboard App Logic
 * WebSocket client, terminal feed, session management
 */

'use strict';

// ─── State ─────────────────────────────────────────────────
let ws = null;
let isAuthenticated = false;
let isSessionRunning = false;
let promptPending = false;
let autoScrollEnabled = true;
let toastTimeout = null;

// ─── DOM Refs ──────────────────────────────────────────────
const statusDot      = document.getElementById('statusDot');
const statusLabel    = document.getElementById('statusLabel');
const terminal       = document.getElementById('terminal');
const termPlaceholder = document.getElementById('terminalPlaceholder');
const promptOverlay  = document.getElementById('promptOverlay');
const promptMessage  = document.getElementById('promptMessage');
const commandInput   = document.getElementById('commandInput');
const btnSend        = document.getElementById('btnSend');
const btnStart       = document.getElementById('btnStart');
const btnStop        = document.getElementById('btnStop');
const btnConnect     = document.getElementById('btnConnect');
const budgetSlider   = document.getElementById('budgetSlider');
const budgetDisplay  = document.getElementById('budgetDisplay');

// ─── Budget Slider ─────────────────────────────────────────
budgetSlider.addEventListener('input', () => {
  const val = parseFloat(budgetSlider.value);
  budgetDisplay.textContent = val >= 20 ? 'Geen limiet' : `$${val.toFixed(2)}`;
});

// ─── WebSocket Connection ──────────────────────────────────
function connectWs() {
  const url   = document.getElementById('wsUrl').value.trim();
  const token = document.getElementById('authToken').value.trim();

  if (!url) { showToast('Voer een WebSocket URL in', 'error'); return; }
  if (ws && ws.readyState === WebSocket.OPEN) { ws.close(); }

  setStatus('connecting', 'Verbinden...');
  btnConnect.disabled = true;

  try {
    ws = new WebSocket(url);
  } catch (e) {
    setStatus('error', 'Ongeldige URL');
    btnConnect.disabled = false;
    return;
  }

  ws.addEventListener('open', () => {
    appendLine('system', `✓ Verbonden met ${url}`);
    // Auth is requested by server, but send immediately
    send({ type: 'auth', token });
  });

  ws.addEventListener('message', (evt) => {
    let msg;
    try { msg = JSON.parse(evt.data); }
    catch { return; }
    handleServerMessage(msg);
  });

  ws.addEventListener('close', () => {
    isAuthenticated = false;
    isSessionRunning = false;
    setStatus('error', 'Verbinding verbroken');
    setSessionUI(false);
    appendLine('error', '✗ Verbinding verbroken');
    btnConnect.disabled = false;
    promptPending = false;
    closePrompt();
  });

  ws.addEventListener('error', () => {
    setStatus('error', 'Verbindingsfout');
    appendLine('error', '✗ Verbindingsfout — controleer de server');
    btnConnect.disabled = false;
  });
}

// ─── Server Message Handler ────────────────────────────────
function handleServerMessage(msg) {
  switch (msg.type) {
    case 'auth_required':
      // Server will send this on connect — we already sent auth in onopen
      break;

    case 'auth_ok':
      isAuthenticated = true;
      setStatus('connected', 'Verbonden');
      btnStart.disabled = false;
      btnConnect.disabled = false;
      appendLine('success', '✓ Geauthenticeerd — klaar om sessie te starten');
      if (msg.status?.isRunning) {
        isSessionRunning = true;
        setSessionUI(true);
        appendLine('system', `↺ Actieve sessie gevonden in: ${msg.status.projectDir}`);
      }
      break;

    case 'auth_error':
      appendLine('error', `✗ Auth mislukt: ${msg.message}`);
      setStatus('error', 'Auth mislukt');
      btnConnect.disabled = false;
      break;

    case 'session_started':
      isSessionRunning = true;
      setSessionUI(true);
      setStatus('running', `Actief: ${shortPath(msg.dir)}`);
      appendLine('success', `▶ Sessie gestart in: ${msg.dir}`);
      if (msg.flags?.length) {
        appendLine('system', `Flags: ${msg.flags.join(' ')}`);
      }
      break;

    case 'session_stopped':
      isSessionRunning = false;
      setSessionUI(false);
      setStatus('connected', 'Verbonden — sessie gestopt');
      appendLine('system', `⏹ Sessie beëindigd (exit: ${msg.exitCode ?? '—'})`);
      closePrompt();
      break;

    case 'output':
      appendLine('stdout', msg.text);
      break;

    case 'prompt':
      showPrompt(msg.message, msg.prompt_type);
      break;

    case 'prompt_resolved':
      closePrompt();
      appendLine('system', `→ Antwoord verstuurd: ${msg.response === 'yes' ? 'Ja ✓' : 'Nee ✗'}`);
      break;

    case 'error':
      appendLine('error', `✗ Fout: ${msg.message}`);
      showToast(msg.message, 'error');
      break;

    case 'pong':
      // Heartbeat ok
      break;

    case 'status':
      if (msg.session) {
        appendLine('system', `Status: ${msg.session.isRunning ? 'Actief' : 'Inactief'} — ${msg.session.projectDir || '—'}`);
      }
      break;
  }
}

// ─── Session Control ───────────────────────────────────────
function startSession() {
  if (!isAuthenticated) { showToast('Eerst verbinden', 'error'); return; }

  const dir   = document.getElementById('projectDir').value.trim();
  const flags = [];

  if (document.getElementById('flagAuto').checked)        flags.push('--auto');
  if (document.getElementById('flagDangerously').checked) flags.push('--dangerously-allow-all');

  const budget = parseFloat(budgetSlider.value);
  if (budget < 20) flags.push(`--budget`, budget.toFixed(2));

  if (!dir) { showToast('Voer een projectmap in', 'error'); return; }

  send({ type: 'start_session', dir, flags });
}

function stopSession() {
  send({ type: 'stop_session' });
}

function sendCommand() {
  const text = commandInput.value.trim();
  if (!text || !isSessionRunning) return;
  send({ type: 'send_command', text });
  appendLine('command', `› ${text}`);
  commandInput.value = '';
}

function respondPrompt(response) {
  send({ type: 'respond_prompt', response });
  promptPending = false;
}

// ─── UI Helpers ────────────────────────────────────────────
function setStatus(state, label) {
  statusDot.className = `status-dot ${state}`;
  statusLabel.textContent = label;
}

function setSessionUI(running) {
  btnStart.classList.toggle('hidden', running);
  btnStop.classList.toggle('hidden', !running);
  commandInput.disabled = !running;
  btnSend.disabled = !running;
}

function appendLine(cls, text) {
  if (!text) return;

  // Hide placeholder on first line
  if (termPlaceholder && !termPlaceholder.classList.contains('hidden')) {
    termPlaceholder.classList.add('hidden');
  }

  // Split multi-line text
  const lines = text.split('\n');
  lines.forEach(line => {
    if (!line && lines.length > 1) return; // skip empty lines in multi-line
    const el = document.createElement('span');
    el.className = `terminal-line ${cls}`;
    el.textContent = line;
    terminal.appendChild(el);
    terminal.appendChild(document.createElement('br'));
  });

  if (autoScrollEnabled) scrollToBottom();
}

function scrollToBottom() {
  terminal.scrollTop = terminal.scrollHeight;
}

function clearTerminal() {
  terminal.innerHTML = '';
  termPlaceholder.classList.remove('hidden');
  terminal.appendChild(termPlaceholder);
}

function showPrompt(message, type) {
  promptPending = true;
  promptMessage.textContent = message;
  promptOverlay.classList.remove('hidden');
  appendLine('prompt', `🔔 Claude vraagt: ${message}`);

  // TTS if browser supports it
  if ('speechSynthesis' in window) {
    const utt = new SpeechSynthesisUtterance(`Claude vraagt: ${message}. Druk Volgende voor Ja of Vorige voor Nee.`);
    utt.lang = 'nl-NL';
    window.speechSynthesis.speak(utt);
  }
}

function closePrompt() {
  promptOverlay.classList.add('hidden');
  promptPending = false;
}

function showToast(message, type = 'info') {
  const toast = document.getElementById('toast');
  toast.textContent = message;
  toast.className = `toast ${type}`;
  toast.classList.remove('hidden');
  clearTimeout(toastTimeout);
  toastTimeout = setTimeout(() => toast.classList.add('hidden'), 3500);
}

function shortPath(p) {
  if (!p) return '—';
  const parts = p.split('/');
  return parts.slice(-2).join('/');
}

function send(payload) {
  if (!ws || ws.readyState !== WebSocket.OPEN) {
    showToast('Niet verbonden', 'error');
    return;
  }
  ws.send(JSON.stringify(payload));
}

// ─── Keyboard Shortcuts ────────────────────────────────────
document.addEventListener('keydown', (e) => {
  // Enter in command input → send
  if (e.key === 'Enter' && document.activeElement === commandInput) {
    sendCommand();
    return;
  }

  // When prompt is visible: arrow keys → respond
  if (promptPending && !e.altKey && !e.ctrlKey && !e.metaKey) {
    if (e.key === 'ArrowRight' || e.key === 'y') { respondPrompt('yes'); }
    if (e.key === 'ArrowLeft'  || e.key === 'n') { respondPrompt('no'); }
  }

  // Escape → close prompt
  if (e.key === 'Escape' && promptPending) { respondPrompt('no'); }
});

// ─── Auto-scroll detection ─────────────────────────────────
terminal.addEventListener('scroll', () => {
  const distFromBottom = terminal.scrollHeight - terminal.scrollTop - terminal.clientHeight;
  autoScrollEnabled = distFromBottom < 60;
});

// ─── Heartbeat ─────────────────────────────────────────────
setInterval(() => {
  if (ws && ws.readyState === WebSocket.OPEN && isAuthenticated) {
    send({ type: 'ping' });
  }
}, 30_000);

// ─── Auto-connect on load (if URL is pre-filled) ──────────
window.addEventListener('load', () => {
  const url = document.getElementById('wsUrl').value;
  if (url) {
    // Small delay to let the page render first
    setTimeout(connectWs, 500);
  }
});
