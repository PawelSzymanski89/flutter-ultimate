#!/usr/bin/env node
const fs = require('fs');
const os = require('os');
const path = require('path');

const here = __dirname;
const cwd = process.cwd();

function isFlutterProject(dir) {
  let cur = dir;
  for (let i = 0; i < 5; i++) {
    const pubspec = path.join(cur, 'pubspec.yaml');
    if (fs.existsSync(pubspec)) {
      try {
        const content = fs.readFileSync(pubspec, 'utf8');
        // Match Flutter SDK declaration or flutter dependency
        if (/sdk:\s*flutter|flutter:\s*\n|flutter_test:/i.test(content)) {
          return true;
        }
      } catch (e) {}
    }
    const parent = path.dirname(cur);
    if (parent === cur) break;
    cur = parent;
  }
  return false;
}

const event = process.argv[2] || 'SessionStart';
const configDir = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude');

function modeText() {
  const modeFile = path.join(here, 'mode.md');
  if (!fs.existsSync(modeFile)) return '';
  return fs.readFileSync(modeFile, 'utf8').split('${CLAUDE_PLUGIN_ROOT}').join(path.dirname(here));
}

function offFile(input) {
  const id = input.session_id;
  return typeof id === 'string' && /^[A-Za-z0-9_-]+$/.test(id) ? path.join(configDir, 'flutter-ultimate-off', id) : null;
}

function switchMode(input) {
  const prompt = typeof input.prompt === 'string' ? input.prompt.trim().toLowerCase() : '';
  if (prompt !== 'flutter-ultimate off' && prompt !== 'flutter-ultimate on') return '';
  const turnOff = prompt.endsWith('off');
  try {
    const file = offFile(input);
    if (!file) throw new Error('no valid session_id');
    if (turnOff) {
      fs.mkdirSync(path.dirname(file), { recursive: true });
      fs.writeFileSync(file, '');
    } else if (fs.existsSync(file)) {
      fs.unlinkSync(file);
    }
  } catch (e) {
    return `flutter-ultimate: could not turn the mode ${turnOff ? 'off' : 'on'} (${e.message}).\n`;
  }
  return turnOff ? 'flutter-ultimate mode is off in this session; its rules no longer apply.\n' : modeText();
}

function output(input) {
  if (event === 'UserPromptSubmit') return switchMode(input);
  // Outside a Flutter project print nothing: SessionStart output lands in every session's context.
  if (!isFlutterProject(cwd)) return '';
  const file = offFile(input);
  if (file && fs.existsSync(file)) return '';
  if (event !== 'SubagentStart') return modeText();
  return JSON.stringify({ hookSpecificOutput: { hookEventName: event, additionalContext: modeText() } });
}

let raw = '';
let done = false;
function finish() {
  if (done) return;
  done = true;
  let input = null;
  try { input = JSON.parse(raw); } catch (e) {}
  // Exit only from the write callback: a hung stdin would keep the process alive, an earlier exit would cut the output.
  process.stdout.write(output(input || {}), () => process.exit(0));
}

setTimeout(finish, 1000);
try {
  process.stdin.setEncoding('utf8');
  process.stdin.on('data', (chunk) => { raw += chunk; }).on('end', finish).on('error', finish);
} catch (e) {
  finish();
}
