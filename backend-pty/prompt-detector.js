/**
 * DevDrive — Prompt Detector
 * Parses claude-code terminal output for interactive prompts that require user input.
 */

// Patterns that indicate Claude is waiting for user confirmation
const PROMPT_PATTERNS = [
  // Generic Y/n prompts
  {
    regex: /(.+?)\s*\[Y\/n\]\s*$/im,
    type: 'confirm',
    extract: (match) => match[1].trim(),
  },
  {
    regex: /(.+?)\s*\[y\/N\]\s*$/im,
    type: 'confirm_danger',
    extract: (match) => match[1].trim(),
  },
  {
    regex: /(.+?)\s*\[yes\/no\]\s*$/im,
    type: 'confirm',
    extract: (match) => match[1].trim(),
  },

  // Claude-code specific patterns
  {
    regex: /Run command:\s*(.+?)\s*\[Y\/n\]/im,
    type: 'run_command',
    extract: (match) => `Uitvoeren: ${match[1].trim()}`,
  },
  {
    regex: /Create file:\s*(.+?)\s*\[Y\/n\]/im,
    type: 'create_file',
    extract: (match) => `Aanmaken: ${match[1].trim()}`,
  },
  {
    regex: /Edit file:\s*(.+?)\s*\[Y\/n\]/im,
    type: 'edit_file',
    extract: (match) => `Bewerken: ${match[1].trim()}`,
  },
  {
    regex: /Delete file:\s*(.+?)\s*\[Y\/n\]/im,
    type: 'delete_file',
    extract: (match) => `Verwijderen: ${match[1].trim()}`,
  },
  {
    regex: /Continue\?/im,
    type: 'continue',
    extract: () => 'Claude wil doorgaan. Akkoord?',
  },

  // Budget warnings
  {
    regex: /Budget limit.*?(\$[\d.]+)/im,
    type: 'budget_warning',
    extract: (match) => `Budgetlimiet bereikt: ${match[1]}. Doorgaan?`,
  },

  // Press Enter / any key patterns
  {
    regex: /Press Enter to continue/im,
    type: 'press_enter',
    extract: () => 'Druk op Enter om door te gaan',
  },
];

/**
 * Detects if a buffer of terminal output contains an interactive prompt.
 * @param {string} buffer - Raw terminal output text
 * @returns {{ detected: boolean, type: string, message: string } | null}
 */
function detectPrompt(buffer) {
  // Clean ANSI escape codes for pattern matching
  const clean = buffer.replace(/\x1B\[[0-9;]*[mGKHF]/g, '').trim();

  for (const pattern of PROMPT_PATTERNS) {
    const match = clean.match(pattern.regex);
    if (match) {
      return {
        detected: true,
        type: pattern.type,
        message: pattern.extract(match),
        raw: clean,
      };
    }
  }

  return null;
}

/**
 * Strips ANSI escape codes from a string for clean display.
 * @param {string} str
 * @returns {string}
 */
function stripAnsi(str) {
  return str.replace(/\x1B\[[0-9;]*[mGKHF]/g, '');
}

/**
 * Checks if the output indicates Claude has finished its current task.
 * @param {string} output
 * @returns {boolean}
 */
function isTaskComplete(output) {
  const clean = stripAnsi(output);
  return />\s*$/.test(clean) || /claude>\s*$/.test(clean);
}

module.exports = { detectPrompt, stripAnsi, isTaskComplete };
