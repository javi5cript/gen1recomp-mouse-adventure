const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { spawn } = require('child_process');
const luaparse = require('luaparse');

const root = path.resolve(__dirname, '..', '..');
const runtimeFiles = ['manifest.json', 'main.lua', 'mouse_ui.lua', 'mouse_targets.lua',
  'README.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md'];
const driverFiles = ['driver.lua', 'extended.lua', 'progression.lua', 'safari.lua', 'trades.lua', 'options.lua',
      'gyms.lua', 'gates.lua', 'rematch.lua', 'pewter.lua'];
const routes = {
  tour: { end: 'gyms-tour-restored', minutes: 300, setup: 'native give/warp' },
  league: { end: 'road-gates-restored', minutes: 360, setup: 'native give/warp' },
  pewter: { end: 'pewter-restored', minutes: 420 },
  opening: { end: 'gary-battle-completed', minutes: 10 },
  extended: { end: 'save-restored', minutes: 30 },
  healing: { end: 'healing-restored', minutes: 90 },
  progression: { end: 'postgame-restored', minutes: 180, setup: 'native give/warp' },
  safari: { end: 'safari-restored', minutes: 90, setup: 'one gate warp' },
  trades: { end: 'trade-restored', minutes: 130, setup: 'native give and an in-memory link partner' },
};
const sha256 = file => crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');

async function runGame(exe, game, runRoot, scenario, speed) {
  const { end, minutes, setup } = routes[scenario];
  const identity = `mouse-adventure-smoke-${game}-${crypto.randomUUID()}`;
  const isolated = path.join(process.env.APPDATA, identity);
  const output = path.join(runRoot, game);
  const sourceCache = path.join(process.env.APPDATA, 'pokemon-love2d', game);
  if (!fs.existsSync(path.join(sourceCache, 'rom-cache.complete'))) {
    throw new Error(`Import your ${game} game in Gen1Recomp first; its cache is missing.`);
  }
  // A fresh identity contains no real saves, settings, other mods or links
  // back to live data. Copy cache data, never share a writable junction.
  fs.mkdirSync(isolated);
  fs.mkdirSync(output);
  const cache = path.join(isolated, game);
  fs.mkdirSync(cache);
  for (const name of ['data', 'assets', 'rom-cache.complete']) {
    fs.cpSync(path.join(sourceCache, name), path.join(cache, name), {
      recursive: true, errorOnExist: true, force: false,
      filter: source => {
        if (fs.lstatSync(source).isSymbolicLink()) {
          throw new Error(`Refusing linked cache content: ${source}`);
        }
        return true;
      },
    });
  }
  const mod = path.join(isolated, 'mods', 'click_to_move');
  fs.mkdirSync(mod, { recursive: true });
  for (const name of runtimeFiles) fs.copyFileSync(path.join(runRoot, 'package', name), path.join(mod, name));
  const driver = path.join(runRoot, 'driver');
  fs.copyFileSync(path.join(driver, 'options.lua'), path.join(isolated, 'options.lua'));
  const metadata = {
    game, scenario, speed: Number(speed), identity, isolated, startedAt: new Date().toISOString(),
    engineSha256: sha256(exe),
    driverFiles: Object.fromEntries(driverFiles.map(name => [name, sha256(path.join(driver, name))])),
    files: Object.fromEntries(runtimeFiles.map(name => [name, sha256(path.join(mod, name))])),
    cacheMarkerSha256: sha256(path.join(cache, 'rom-cache.complete')),
    input: setup
      ? `LOVE mouse callbacks; ${setup} for isolated scenario setup only (see setup log)`
      : 'LOVE mouse callbacks; native POKEPORT_DRIVER; no gameplay-state writes',
  };
  fs.writeFileSync(path.join(output, 'environment.json'), JSON.stringify(metadata, null, 2));
  const env = { ...process.env };
  // Inherited developer shortcuts must not skip startup or select real saves.
  for (const key of Object.keys(env)) if (/^POKEPORT_/i.test(key)) delete env[key];
  Object.assign(env, {
    POKEPORT_DRIVER: path.join(driver, 'driver.lua'),
    POKEPORT_IDENTITY: identity,
    POKEPORT_VERSION: game,
    POKEPORT_SPEED: speed,
    MOUSE_ADVENTURE_SCENARIO: scenario,
    MOUSE_ADVENTURE_REPORT: path.join(output, 'result.json'),
  });
  console.log(`SMOKE ${game} (${scenario}, ${speed}x): isolated profile ${isolated}`);
  const log = fs.openSync(path.join(output, 'engine.log'), 'w');
  let code;
  try {
    code = await new Promise((resolve, reject) => {
      const child = spawn(exe, [`--game=${game}`], {
        cwd: path.dirname(exe), env, stdio: ['ignore', log, log], windowsHide: false,
      });
      let timedOut = false;
      const timer = setTimeout(() => {
        timedOut = true;
        child.kill();
      }, minutes * 60000);
      child.once('error', error => { clearTimeout(timer); reject(error); });
      child.once('exit', status => {
        clearTimeout(timer);
        if (timedOut) reject(new Error(`${game} exceeded ${minutes} minutes; its isolated test process was stopped.`));
        else resolve(status);
      });
    });
  } finally {
    fs.closeSync(log);
    const screenshots = path.join(isolated, 'smoke');
    if (fs.existsSync(screenshots)) fs.cpSync(screenshots, path.join(output, 'screenshots'), { recursive: true });
  }
  const reportFile = path.join(output, 'result.json');
  if (!fs.existsSync(reportFile)) {
    throw new Error(`${game} exited (${code}) without a report. Inspect ${path.join(output, 'engine.log')}`);
  }
  const result = JSON.parse(fs.readFileSync(reportFile, 'utf8'));
  if (code !== 0 || result.status !== 'passed') {
    const reason = code !== 0 ? `engine exited with code ${code}` : result.status;
    throw new Error(`${game}: ${reason}${result.error ? ' ' + result.error : ''}; report: ${reportFile}`);
  }
  if (result.game !== game || result.scenario !== scenario || result.speed !== Number(speed) ||
      result.state?.stage !== 'complete' ||
      result.milestones?.at(-1)?.name !== end) {
    throw new Error(`The requested ${game} ${scenario} route did not reach ${end}. See ${reportFile}`);
  }
  for (const [i, checkpoint] of result.milestones.entries()) {
    const name = String(i + 1).padStart(2, '0') + '-' + checkpoint.name + '.png';
    if (!fs.statSync(path.join(output, 'screenshots', name), { throwIfNoEntry: false })?.size) {
      throw new Error(`Missing screenshot for ${checkpoint.name}. See ${reportFile}`);
    }
  }
  if (['tour', 'league', 'pewter'].includes(scenario)) require('./verify')(runRoot, game);
  if (scenario === 'healing') {
    const verifyHealing = require('./healing');
    verifyHealing(result, fs.readFileSync(path.join(output, 'engine.log'), 'utf8'));
  }
  if (scenario === 'trades') {
    if (result.trades?.earlyConfirm !== false || result.trades?.receipts?.length !== 4) {
      throw new Error(`Missing trade checks in ${reportFile}`);
    }
    for (let i = 1; i <= 4; i++) {
      for (const phase of ['received', 'evolved']) {
        const file = path.join(output, `trade-${i}-${phase}.snapshot`);
        if (!fs.statSync(file, { throwIfNoEntry: false })?.size) throw new Error(`Missing trade evidence: ${file}`);
      }
    }
  }
  console.log(`SMOKE ${game}: PASS (${result.milestones.length} milestones); ${reportFile}`);
  return result;
}

(async () => {
  if (process.platform !== 'win32' || !process.env.APPDATA) throw new Error('Windows with APPDATA is required.');
  const [exeArg, game = 'all', scenario = 'opening', snapshot, speed = '1'] = process.argv.slice(2);
  if (!exeArg || !['all', 'red', 'blue', 'yellow'].includes(game) ||
      !Object.hasOwn(routes, scenario) || !['1', '10'].includes(speed)) {
    throw new Error('Use scripts\\dev.ps1 -Task Smoke -AllGames (or -Game red|blue|yellow) [-Extended|-Healing|-Progression|-Safari|-Trades|-Tour|-League|-Pewter] [-Fast].');
  }
  if (scenario === 'pewter' && game !== 'blue') {
    throw new Error('The Pewter route requires -Game blue.');
  }
  if (scenario === 'healing' && game !== 'yellow') {
    throw new Error('The healing route requires -Game yellow.');
  }
  const exe = fs.realpathSync(exeArg);
  for (const directory of [path.dirname(exe), process.cwd()]) {
    if (fs.existsSync(path.join(directory, 'portable.txt'))) {
      throw new Error('Portable mode bypasses save identity isolation. Use a non-portable game installation.');
    }
  }
  const runRoot = snapshot ? path.resolve(snapshot) : path.join(root, '.dev-cache', 'smoke',
    new Date().toISOString().replace(/[:.]/g, '-') + '-' + crypto.randomUUID().slice(0, 8));
  // Direct Node invocations still work from a checkout without a build.
  if (!snapshot) {
    const dest = path.join(runRoot, 'package');
    fs.mkdirSync(dest, { recursive: true });
    for (const name of runtimeFiles) fs.copyFileSync(path.join(root, name), path.join(dest, name));
  }
  const driver = path.join(runRoot, 'driver');
  fs.mkdirSync(driver);
  for (const name of driverFiles) {
    const source = fs.readFileSync(path.join(__dirname, name));
    luaparse.parse(source.toString('utf8'), { luaVersion: '5.1' });
    fs.writeFileSync(path.join(driver, name), source);
  }
  console.log(`SMOKE reports: ${runRoot}`);
  const results = [];
  for (const version of game === 'all' ? ['red', 'blue', 'yellow'] : [game]) {
    try {
      results.push(await runGame(exe, version, runRoot, scenario, speed));
    } catch (error) {
      console.error(`SMOKE ${version}: FAIL: ${error.message}`);
      results.push({ game: version, status: 'failed', error: error.message });
    }
    fs.writeFileSync(path.join(runRoot, 'summary.json'), JSON.stringify(results, null, 2));
  }
  if (results.some(result => result.status !== 'passed')) process.exitCode = 1;
})().catch(error => { console.error(error.stack); process.exitCode = 1; });
