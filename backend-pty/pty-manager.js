/**
 * DevDrive — PTY Manager
 * Manages the lifecycle of a node-pty pseudo-terminal running claude-code.
 */

const pty = require('node-pty');
const path = require('path');
const fs = require('fs');
const { detectPrompt, stripAnsi, isTaskComplete } = require('./prompt-detector');

class PtyManager {
  constructor({ onOutput, onPrompt, onExit, onError }) {
    this.ptyProcess = null;
    this.outputBuffer = '';
    this.bufferFlushTimeout = null;
    this.isRunning = false;
    this.currentDir = null;
    this.currentFlags = [];

    // Callbacks
    this.onOutput = onOutput || (() => {});
    this.onPrompt = onPrompt || (() => {});
    this.onExit = onExit || (() => {});
    this.onError = onError || (() => {});
  }

  /**
   * Starts a new claude-code session.
   * @param {Object} options
   * @param {string} options.projectDir - Absolute path to the project directory
   * @param {string[]} options.flags - CLI flags for claude-code (e.g. ['--auto'])
   * @param {string} options.claudeBin - Path to claude binary (defaults to 'claude')
   */
  start({ projectDir, flags = [], claudeBin = 'claude' }) {
    if (this.isRunning) {
      this.stop();
    }

    // Validate project directory
    if (!fs.existsSync(projectDir)) {
      this.onError(`Projectmap niet gevonden: ${projectDir}`);
      return false;
    }

    this.currentDir = projectDir;
    this.currentFlags = flags;

    const args = [...flags];
    console.log(`[PTY] Starten: ${claudeBin} ${args.join(' ')} in ${projectDir}`);

    try {
      this.ptyProcess = pty.spawn(claudeBin, args, {
        name: 'xterm-color',
        cols: 120,
        rows: 30,
        cwd: projectDir,
        env: {
          ...process.env,
          TERM: 'xterm-color',
          COLORTERM: 'truecolor',
        },
      });

      this.isRunning = true;

      this.ptyProcess.onData((data) => {
        this._handleData(data);
      });

      this.ptyProcess.onExit(({ exitCode, signal }) => {
        this.isRunning = false;
        console.log(`[PTY] Beëindigd — exit code: ${exitCode}, signal: ${signal}`);
        this.onExit({ exitCode, signal });
      });

      return true;
    } catch (err) {
      this.onError(`Kon claude-code niet starten: ${err.message}`);
      return false;
    }
  }

  /**
   * Processes incoming PTY data, buffers it, and fires callbacks.
   */
  _handleData(data) {
    // Stream raw output immediately for live display
    this.onOutput({
      type: 'output',
      text: stripAnsi(data),
      raw: data,
      timestamp: Date.now(),
    });

    // Buffer for prompt detection (prompts often arrive in chunks)
    this.outputBuffer += data;

    // Clear the flush timer and reset it
    if (this.bufferFlushTimeout) {
      clearTimeout(this.bufferFlushTimeout);
    }

    this.bufferFlushTimeout = setTimeout(() => {
      this._analyzeBuffer();
      this.outputBuffer = '';
    }, 200); // 200ms debounce for chunked output
  }

  /**
   * Analyzes the current buffer for interactive prompts.
   */
  _analyzeBuffer() {
    if (!this.outputBuffer) return;

    const prompt = detectPrompt(this.outputBuffer);
    if (prompt) {
      console.log(`[PTY] Prompt gedetecteerd: ${prompt.type} — ${prompt.message}`);
      this.onPrompt(prompt);
    }
  }

  /**
   * Sends a text input to the PTY (e.g. a user command or prompt response).
   * @param {string} text
   */
  write(text) {
    if (!this.isRunning || !this.ptyProcess) {
      this.onError('Geen actieve sessie om naar te schrijven.');
      return false;
    }
    this.ptyProcess.write(text);
    return true;
  }

  /**
   * Sends 'y\n' to confirm a Claude prompt.
   */
  confirm() {
    return this.write('y\n');
  }

  /**
   * Sends 'n\n' to deny a Claude prompt.
   */
  deny() {
    return this.write('n\n');
  }

  /**
   * Sends a user command to the claude-code session.
   * @param {string} command
   */
  sendCommand(command) {
    const trimmed = command.trim();
    if (!trimmed) return false;
    console.log(`[PTY] Commando versturen: ${trimmed}`);
    return this.write(trimmed + '\n');
  }

  /**
   * Stops the active PTY session.
   */
  stop() {
    if (this.ptyProcess) {
      try {
        this.ptyProcess.kill();
      } catch (e) {
        // Already dead
      }
    }
    this.isRunning = false;
    this.outputBuffer = '';
    if (this.bufferFlushTimeout) {
      clearTimeout(this.bufferFlushTimeout);
    }
    console.log('[PTY] Sessie gestopt.');
  }

  /**
   * Returns current session info.
   */
  getStatus() {
    return {
      isRunning: this.isRunning,
      projectDir: this.currentDir,
      flags: this.currentFlags,
    };
  }
}

module.exports = PtyManager;
