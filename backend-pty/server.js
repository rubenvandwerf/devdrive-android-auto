/**
 * DevDrive — WebSocket Server
 * Bridges the Flutter/web client with the local PTY running claude-code.
 *
 * Message Protocol (JSON):
 *
 * CLIENT → SERVER:
 *   { type: 'auth', token: string }
 *   { type: 'start_session', dir: string, flags: string[] }
 *   { type: 'stop_session' }
 *   { type: 'send_command', text: string }
 *   { type: 'respond_prompt', response: 'yes' | 'no' }
 *   { type: 'ping' }
 *
 * SERVER → CLIENT:
 *   { type: 'auth_ok' }
 *   { type: 'auth_error', message: string }
 *   { type: 'session_started', dir: string, flags: string[] }
 *   { type: 'session_stopped' }
 *   { type: 'output', text: string, timestamp: number }
 *   { type: 'prompt', prompt_type: string, message: string }
 *   { type: 'prompt_resolved' }
 *   { type: 'error', message: string }
 *   { type: 'status', session: object }
 *   { type: 'pong' }
 */

require('dotenv').config();

const WebSocket = require('ws');
const PtyManager = require('./pty-manager');

const PORT = parseInt(process.env.WS_PORT || '3001', 10);
const AUTH_TOKEN = process.env.AUTH_TOKEN || 'devdrive-dev-token';
const PROJECTS_ROOT = process.env.PROJECTS_ROOT || process.env.HOME + '/Sites';
const CLAUDE_BIN = process.env.CLAUDE_BIN || 'claude';

// --- Server Setup ---
const wss = new WebSocket.Server({ port: PORT });
console.log(`\n🚗 DevDrive Backend gestart op ws://localhost:${PORT}`);
console.log(`📁 Projectsroot: ${PROJECTS_ROOT}`);
console.log(`🔑 Auth token: ${AUTH_TOKEN === 'devdrive-dev-token' ? '(dev modus — stel AUTH_TOKEN in .env in)' : '✓ ingesteld'}\n`);

// Track authenticated clients
const clients = new Map(); // ws → { authenticated, pty }

// Single shared PTY (one session at a time)
let activePty = null;

// --- Helpers ---
function send(ws, payload) {
  if (ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(payload));
  }
}

function broadcast(payload, excludeWs = null) {
  clients.forEach((_, ws) => {
    if (ws !== excludeWs && clients.get(ws)?.authenticated) {
      send(ws, payload);
    }
  });
}

function broadcastAll(payload) {
  clients.forEach((_, ws) => {
    if (clients.get(ws)?.authenticated) {
      send(ws, payload);
    }
  });
}

// --- Connection Handler ---
wss.on('connection', (ws, req) => {
  const ip = req.socket.remoteAddress;
  console.log(`[WS] Nieuwe verbinding van ${ip}`);

  clients.set(ws, { authenticated: false });

  ws.on('message', (rawMessage) => {
    let msg;
    try {
      msg = JSON.parse(rawMessage.toString());
    } catch {
      send(ws, { type: 'error', message: 'Ongeldig JSON bericht' });
      return;
    }

    handleMessage(ws, msg);
  });

  ws.on('close', () => {
    console.log(`[WS] Verbinding verbroken: ${ip}`);
    clients.delete(ws);
  });

  ws.on('error', (err) => {
    console.error(`[WS] Fout: ${err.message}`);
    clients.delete(ws);
  });

  // Request auth on connect
  send(ws, { type: 'auth_required', message: 'Stuur auth token om door te gaan.' });
});

// --- Message Handler ---
function handleMessage(ws, msg) {
  const client = clients.get(ws);

  // Handle auth first
  if (msg.type === 'auth') {
    if (msg.token === AUTH_TOKEN) {
      client.authenticated = true;
      console.log('[WS] Client geauthenticeerd');
      send(ws, { type: 'auth_ok', status: activePty ? activePty.getStatus() : null });
    } else {
      send(ws, { type: 'auth_error', message: 'Ongeldig token' });
      ws.close();
    }
    return;
  }

  // All other messages require auth
  if (!client?.authenticated) {
    send(ws, { type: 'auth_error', message: 'Niet geauthenticeerd' });
    return;
  }

  switch (msg.type) {
    case 'ping':
      send(ws, { type: 'pong' });
      break;

    case 'status':
      send(ws, {
        type: 'status',
        session: activePty ? activePty.getStatus() : null,
      });
      break;

    case 'start_session': {
      if (activePty?.isRunning) {
        activePty.stop();
      }

      const dir = msg.dir || PROJECTS_ROOT;
      const flags = Array.isArray(msg.flags) ? msg.flags : [];

      console.log(`[PTY] Sessie starten in: ${dir} met flags: ${flags.join(' ')}`);

      activePty = new PtyManager({
        onOutput: (data) => {
          broadcastAll({
            type: 'output',
            text: data.text,
            timestamp: data.timestamp,
          });
        },
        onPrompt: (prompt) => {
          console.log(`[PTY] 🔔 Prompt: ${prompt.message}`);
          broadcastAll({
            type: 'prompt',
            prompt_type: prompt.type,
            message: prompt.message,
          });
        },
        onExit: ({ exitCode }) => {
          broadcastAll({ type: 'session_stopped', exitCode });
        },
        onError: (message) => {
          broadcastAll({ type: 'error', message });
        },
      });

      const started = activePty.start({
        projectDir: dir,
        flags,
        claudeBin: CLAUDE_BIN,
      });

      if (started) {
        broadcastAll({
          type: 'session_started',
          dir,
          flags,
        });
      }
      break;
    }

    case 'stop_session':
      if (activePty) {
        activePty.stop();
        activePty = null;
        broadcastAll({ type: 'session_stopped', exitCode: 0 });
      }
      break;

    case 'send_command':
      if (!activePty?.isRunning) {
        send(ws, { type: 'error', message: 'Geen actieve sessie' });
        return;
      }
      activePty.sendCommand(msg.text || '');
      break;

    case 'respond_prompt':
      if (!activePty?.isRunning) {
        send(ws, { type: 'error', message: 'Geen actieve sessie' });
        return;
      }
      if (msg.response === 'yes') {
        activePty.confirm();
      } else {
        activePty.deny();
      }
      broadcastAll({ type: 'prompt_resolved', response: msg.response });
      break;

    default:
      send(ws, { type: 'error', message: `Onbekend berichttype: ${msg.type}` });
  }
}

// --- Graceful Shutdown ---
process.on('SIGINT', () => {
  console.log('\n[Server] Afsluiten...');
  if (activePty) activePty.stop();
  wss.close(() => {
    console.log('[Server] WebSocket server gesloten.');
    process.exit(0);
  });
});
