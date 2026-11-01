const fs = require('fs');
const path = require('path');
const parser = require('luaparse');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = path.resolve(__dirname, '..');
const addons = ['EverCore', 'EverFrames', 'EverHeals', 'EverPlates', 'EverTips', 'EverBags', 'EverPanel', 'EverBars', 'EverMeter', 'EverMaps', 'EverChat'];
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
  ...['minimal', 'detailed', 'native', 'both', 'hidden'].map(mode => ({
    name: 'Information display: ' + mode, addons, detailsOnly: true,
    setup: `__seedDetails("${mode}")`,
  })),
  { name: 'Detailed standalone frames', addons: ['EverCore', 'EverFrames'], detailsOnly: true, setup: '__seedDetails("detailed")' },
  { name: 'Detailed standalone heals', addons: ['EverCore', 'EverHeals'], detailsOnly: true, setup: '__seedDetails("detailed")' },
  { name: 'Missing cast API', addons, setup: 'UnitCastingInfo = nil; __missingCastAPI = true' },
  { name: 'Aura failure during setup', addons, detailsOnly: true, setup: `
      __auraError, __initialAuraFailure = true, true
      __units.raid1 = {name = "Raid member", health = 70}
    ` },
  { name: 'Native child with Ever parent', addons, detailsOnly: true, setup: `
      __seedDetails("native")
      EverSuiteDB.profiles.Default.EverFrames.frames.target.display = "ever"
      __mixedTarget = true
    ` },
  { name: 'Optional solo healing frame', addons, setup: `
      EverSuiteDB = {schema = 2, profiles = {Default = {EverHeals = {partyGrid = {showSolo = true}}}}}
    ` },
  { name: 'Native Edit Mode events', addons, setup: '__createEditMode(true)' },
  { name: 'Native Edit Mode frame fallback', addons, setup: '__createEditMode(false, true)' },
  { name: 'Native Edit Mode events without state API', addons, setup: '__createEditMode(true, true)' },
  { name: 'Edit Mode open during login', addons, compatOnly: true, setup: `
      __initialEditMode = true
      __createEditMode(true):Show()
    ` },
  { name: 'Styled client UI', addons, ui: true },
  { name: 'Audit regressions', addons, ui: true, audit: true },
  { name: 'Standalone frame layout regressions',
    addons: ['EverCore', 'EverFrames', 'EverPanel', 'EverBars', 'EverMeter', 'EverChat'],
    ui: true, audit: true },
  { name: 'Styled client UI in combat login', addons, ui: true, setup: '__inCombat = true' },
  { name: 'Styled client UI with secret meter', addons, ui: true, setup: '__meterSecret = true' },
  ...['EverBars', 'EverMeter', 'EverMaps', 'EverChat'].map(addon => ({ name: addon + ' styled standalone', addons: ['EverCore', addon], ui: true })),
  { name: 'EverBars native layout opt-out', addons: ['EverCore', 'EverBars'], ui: true, setup: `
      __barsOptOut = true
      EverSuiteDB = {schema = 2, profiles = {Default = {EverBars = {
          cleanLayout = false, manageProgress = false, buttonSize = 40
      }}}}
    ` },
  { name: 'Saved shared skin', addons, compatOnly: true, setup: `
      __expectedSkin = true
      EverSuiteDB = {schema = 2, profileKeys = {["Player-TestRealm"] = "Styled"}, profiles = {
          Default = {EverCore = {skin = {palette = "midnight", accent = "violet"}}},
          Styled = {EverCore = {skin = {palette = "charcoal", accent = "cyan"}}},
      }}
    ` },
];
let total = 0;
const selected = process.argv.length > 2
  ? scenarios.filter(scenario => process.argv.slice(2).includes(scenario.name))
  : scenarios;
if (!selected.length) throw new Error('No matching test scenarios');
for (const scenario of selected) {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  try {
    execute(L, fs.readFileSync(path.join(__dirname, 'mock.lua'), 'utf8'), 'mock.lua');
    if (scenario.ui) execute(L, fs.readFileSync(path.join(__dirname, 'ui-mock.lua'), 'utf8'), 'ui-mock.lua');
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
    if (!scenario.compatOnly) {
      if (!scenario.detailsOnly) execute(L, fs.readFileSync(path.join(__dirname, 'suite.lua'), 'utf8'), 'suite.lua');
      execute(L, fs.readFileSync(path.join(__dirname, 'details.lua'), 'utf8'), 'details.lua');
      execute(L, fs.readFileSync(path.join(__dirname, 'panel-layout.lua'), 'utf8'), 'panel-layout.lua');
    }
    execute(L, fs.readFileSync(path.join(__dirname, 'edit-mode.lua'), 'utf8'), 'edit-mode.lua');
    execute(L, fs.readFileSync(path.join(__dirname, 'solo-visibility.lua'), 'utf8'), 'solo-visibility.lua');
    execute(L, fs.readFileSync(path.join(__dirname, 'live-settings.lua'), 'utf8'), 'live-settings.lua');
    execute(L, fs.readFileSync(path.join(__dirname, 'skin.lua'), 'utf8'), 'skin.lua');
    execute(L, fs.readFileSync(path.join(__dirname, 'nameplates.lua'), 'utf8'), 'nameplates.lua');
    execute(L, fs.readFileSync(path.join(__dirname, 'modules.lua'), 'utf8'), 'modules.lua');
    execute(L, fs.readFileSync(path.join(__dirname, 'bars-layout.lua'), 'utf8'), 'bars-layout.lua');
    if (scenario.audit) execute(L, fs.readFileSync(path.join(__dirname, 'audit-regressions.lua'), 'utf8'), 'audit-regressions.lua');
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
console.log(`${selected.length} scenarios, ${total} passing checks`);
