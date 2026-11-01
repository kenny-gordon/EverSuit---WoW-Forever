const fs = require('fs');
const path = require('path');
const parser = require('luaparse');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = path.resolve(__dirname, '..');
const addons = ['EverCore', 'EverFrames', 'EverHeals', 'EverPlates', 'EverTips', 'EverBags', 'EverPanel'];
const sources = new Map();
let count = 0;
for (const addon of addons) {
  const toc = fs.readFileSync(path.join(root, addon, addon + '.toc'), 'utf8');
  const files = toc.split(/\r?\n/).map(s => s.trim()).filter(s => s && !s.startsWith('#'));
  sources.set(addon, files.map(file => {
    const text = fs.readFileSync(path.join(root, addon, file), 'utf8');
    parser.parse(text, { luaVersion: '5.1' });
    count++;
    return { file, text };
  }));
}
console.log(`Lua 5.1 syntax: ${count} files passed`);

function execute(L, text, name) {
  const status = lauxlib.luaL_loadbuffer(L, to_luastring(text), null, to_luastring('@' + name));
  if (status !== lua.LUA_OK || lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) {
    throw new Error(`${name}: ${lua.lua_tojsstring(L, -1)}`);
  }
}
const scenarios = [
  { name: 'Full suite', addons },
  { name: 'Core only', addons: ['EverCore'] },
  ...addons.slice(1).map(addon => ({ name: addon + ' standalone', addons: ['EverCore', addon] })),
  { name: 'Frames + Heals', addons: ['EverCore', 'EverFrames', 'EverHeals'] },
  { name: 'Reversed group load order', addons: ['EverCore', 'EverHeals', 'EverFrames'] },
  { name: 'Reversed full load order', addons: ['EverCore', ...addons.slice(1).reverse()] },
  { name: 'Legacy settings migration', addons, setup: '__migration = "stock"; __seedLegacy()' },
  { name: 'Custom settings migration', addons, setup: '__migration = "custom"; __seedLegacy(); EverSuiteDB.profiles.Default.EverHeal.grid.x = 245' },
  { name: 'Unversioned settings migration', addons, setup: '__migration = "stock"; __seedLegacy(); EverSuiteDB.schema = nil' },
  { name: 'Standalone legacy raid placement', addons: ['EverCore', 'EverFrames'], setup: `
      __framesMigration = true
      EverSuiteDB = { schema = 1, profiles = { Default = { EverFrames = {
          party = {point = "LEFT", relPoint = "LEFT", x = 88, y = -20},
          raid = {point = "TOPLEFT", relPoint = "TOPLEFT", x = 30, y = -40}
      } } } }
    ` },
  { name: 'Missing aura API', addons, setup: 'C_UnitAuras.GetAuraDataByIndex = nil' },
  { name: 'Combat login', addons, setup: '__inCombat = true' },
  { name: 'Higher-weight group provider', addons, beforeLogin: `
      EverCore:RegisterModule("TestProvider", { provides = { partyFrames = 200, raidFrames = 200 } })
      __override = true
    ` },
];
let total = 0;
for (const scenario of scenarios) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  try {
    execute(L, fs.readFileSync(path.join(__dirname, 'mock.lua'), 'utf8'), 'mock.lua');
    if (scenario.setup) execute(L, scenario.setup, 'scenario setup');
    for (const addon of scenario.addons) {
      execute(L, `__namespaces[${JSON.stringify(addon)}] = {}`, 'namespace');
      for (const { file, text } of sources.get(addon)) {
        execute(L, `do local function loadAddon(...)\n${text}\nend\nloadAddon(${JSON.stringify(addon)}, __namespaces[${JSON.stringify(addon)}]) end`, addon + '\\' + file);
      }
      execute(L, `__fire("ADDON_LOADED", ${JSON.stringify(addon)})`, 'addon loaded');
    }
    if (scenario.beforeLogin) execute(L, scenario.beforeLogin, 'provider setup');
    execute(L, '__fire("PLAYER_LOGIN"); __advance(); __fire("PLAYER_ENTERING_WORLD")', 'login');
    execute(L, fs.readFileSync(path.join(__dirname, 'suite.lua'), 'utf8'), 'suite.lua');
    lua.lua_getglobal(L, to_luastring('__checks'));
    const checks = lua.lua_tointeger(L, -1);
    total += checks;
    console.log(`PASS ${scenario.name}: ${checks} checks`);
  } catch (error) {
    console.error(`FAIL ${scenario.name}: ${error.message}`);
    process.exitCode = 1;
  } finally {
    lua.lua_close(L);
  }
}
console.log(`${scenarios.length} scenarios, ${total} passing checks`);
