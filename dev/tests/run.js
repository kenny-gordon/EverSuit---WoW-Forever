const fs = require('fs');
const path = require('path');
const parser = require('luaparse');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = path.resolve(__dirname, '..', '..');
const addons = ['EverCore', 'EverFrames', 'EverClick', 'EverPlates', 'EverTips', 'EverBags', 'EverPanel', 'EverBars', 'EverMeter', 'EverMaps', 'EverChat'];
const sources = new Map();
// Every addon ships in lockstep with the suite version.
const SUITE_VERSION = '0.2.0';
const tocMeta = {};
let count = 0;
for (const addon of addons) {
  const toc = fs.readFileSync(path.join(root, addon, addon + '.toc'), 'utf8');
  tocMeta[addon] = {};
  for (const match of toc.matchAll(/^## ([^:]+):\s*(.*?)\s*$/gm)) tocMeta[addon][match[1]] = match[2];
  if (tocMeta[addon].Version !== SUITE_VERSION) throw new Error(`${addon}.toc must declare Version ${SUITE_VERSION}`);
  if (!(tocMeta[addon].Notes || '').includes('EverUI')) {
    throw new Error(`${addon}.toc must identify the addon as part of EverUI`);
  }
  if (addon === 'EverCore' && tocMeta[addon].SavedVariables !== 'EverUIDB') {
    throw new Error('EverCore.toc must declare EverUIDB as its saved variable');
  }
  if (!/^Interface\\Icons\\\w+$/.test(tocMeta[addon].IconTexture || '')) {
    throw new Error(`${addon}.toc must declare an Interface\\Icons IconTexture`);
  }
  const entries = toc.split(/\r?\n/).map(s => s.trim()).filter(s => s && !s.startsWith('#'));
  // XML templates are client-only; the mock simulates what they declare.
  for (const file of entries.filter(f => /\.xml$/i.test(f))) {
    const xml = fs.readFileSync(path.join(root, addon, ...file.split('\\')), 'utf8');
    if (!/<Ui\b[\s\S]*<\/Ui>\s*$/.test(xml)) throw new Error(`${addon}\\${file} must be a complete <Ui> document`);
  }
  const files = entries.filter(f => !/\.xml$/i.test(f));
  sources.set(addon, files.map(file => {
    const text = fs.readFileSync(path.join(root, addon, ...file.split('\\')), 'utf8');
    parser.parse(text, { luaVersion: '5.1' });
    count++;
    return { file, text };
  }));
}
console.log(`Lua 5.1 syntax: ${count} files passed`);

// Modules communicate only through EverCore: no module code may name another module's
// global or fields (strings such as owner names and comments are allowed).
const modules = addons.slice(1);
const foreign = new RegExp(`\\b(${modules.join('|')})\\w*`, 'g');
for (const addon of modules) {
  for (const { file, text } of sources.get(addon)) {
    const code = text.replace(/--\[(=*)\[[\s\S]*?\]\1\]/g, '').replace(/--[^\n]*/g, '')
      .replace(/"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'/g, '""');
    for (const match of code.matchAll(foreign)) {
      if (match[1] !== addon) throw new Error(`${addon}\\${file} references ${match[0]}; use EverCore events or EC.Layout shared values`);
    }
    // Secret-value checks go through EverCore's helpers so one place tracks client changes.
    if (/\bissecretvalue\b/.test(code)) throw new Error(`${addon}\\${file} calls issecretvalue; use EC.IsSecret/SafeNumber/SafeString`);
  }
}
console.log(`Module boundaries: ${modules.length} modules isolated`);

// Every bundled EverCore font/texture path must ship, and every font must ship with its licence.
{
  const media = sources.get('EverCore').find(s => s.file === 'Media.lua').text;
  let bundled = 0;
  for (const match of media.matchAll(/\[\[Interface\\AddOns\\EverCore\\([^\]]+)\]\]/g)) {
    const parts = match[1].split('\\');
    let dir = path.join(root, 'EverCore');
    for (const part of parts) {
      // Windows matches case-insensitively, so compare against the real directory listing.
      if (!fs.existsSync(dir) || !fs.readdirSync(dir).includes(part)) {
        throw new Error(`EverCore media path does not match a file on disk (exact case): ${match[1]}`);
      }
      dir = path.join(dir, part);
    }
    bundled++;
  }
  if (/"Interface\\\\AddOns\\\\EverCore/.test(media)) throw new Error('EverCore media paths must use [[long brackets]]');
  const fontDir = path.join(root, 'EverCore', 'Media', 'Fonts');
  const licences = fs.readdirSync(fontDir).filter(f => /OFL\.txt$/.test(f));
  const fonts = fs.readdirSync(fontDir).filter(f => /\.ttf$/i.test(f));
  if (licences.length < fonts.length) throw new Error('every bundled font needs its OFL licence text');
  // WoW's font loader rejects variable fonts and CFF/WOFF containers; only static TrueType loads.
  for (const name of fonts) {
    const bytes = fs.readFileSync(path.join(fontDir, name));
    if (bytes.readUInt32BE(0) !== 0x00010000) throw new Error(`Bundled font is not TrueType: ${name}`);
    const tables = new Set();
    for (let i = 0, n = bytes.readUInt16BE(4); i < n; i++) tables.add(bytes.toString('latin1', 12 + i * 16, 16 + i * 16));
    if (!tables.has('glyf')) throw new Error(`Bundled font has no TrueType outlines: ${name}`);
    for (const tag of ['fvar', 'gvar']) {
      if (tables.has(tag)) throw new Error(`Bundled font is a variable font (${tag}); WoW rejects it: ${name}`);
    }
  }
  console.log(`Bundled media: ${bundled} files present`);
}

{
  // Flat symbols: white 32x32 straight-alpha TGAs with SVG source and attribution.
  const sets = [
    ['Chat', path.join(root, 'EverChat', 'Media'),
      ['menu', 'forum', 'expand_less', 'expand_more', 'keyboard_double_arrow_down', 'group']],
    ['Suite', path.join(root, 'EverCore', 'Media', 'Icons'),
      ['close', 'search', 'chevron_left', 'chevron_right', 'apps', 'sort', 'sell', 'bedtime', 'swords',
       'shield', 'sword', 'hospital']],
  ];
  for (const [label, media, icons] of sets) {
    const sources = fs.readFileSync(path.join(media, 'SOURCES.txt'), 'utf8');
    if (!fs.readFileSync(path.join(media, 'LICENSE.txt'), 'utf8').includes('Apache License') ||
        !sources.includes('Google Material Symbols')) {
      throw new Error(`${label} icons need their upstream license and attribution`);
    }
    if (label === 'Suite' && !sources.includes('Pictogrammers Material Design Icons')) {
      throw new Error('Role icons need Pictogrammers attribution');
    }
    for (const name of icons) {
      const bytes = fs.readFileSync(path.join(media, name + '.tga'));
      if (bytes.length !== 18 + 32 * 32 * 4 || bytes[2] !== 2 ||
          bytes.readUInt16LE(12) !== 32 || bytes.readUInt16LE(14) !== 32 ||
          bytes[16] !== 32 || bytes[17] !== 40) throw new Error(`Invalid ${label} icon TGA: ${name}`);
      const alpha = [];
      for (let i = 18; i < bytes.length; i += 4) {
        alpha.push(bytes[i + 3]);
        if (bytes[i + 3] && (bytes[i] !== 255 || bytes[i + 1] !== 255 || bytes[i + 2] !== 255)) {
          throw new Error(`${label} icon must be white for palette tinting: ${name}`);
        }
      }
      if (!alpha.includes(0) || !alpha.includes(255) || !alpha.some(a => a > 0 && a < 255)) {
        throw new Error(`${label} icon needs transparent, opaque and antialiased pixels: ${name}`);
      }
      if (!fs.readFileSync(path.join(media, name + '.svg'), 'utf8').includes('<svg')) {
        throw new Error(`Missing ${label} icon SVG source: ${name}`);
      }
      if (!new RegExp(`^\\s+${name}\\s`, 'm').test(sources)) {
        throw new Error(`${label} icon is not attributed in SOURCES.txt: ${name}`);
      }
    }
    for (const file of fs.readdirSync(media)) {
      const match = /^(.+)\.tga$/.exec(file);
      if (match && !icons.includes(match[1])) throw new Error(`Unvalidated ${label} icon: ${file}`);
    }
    console.log(`${label} icons: ${icons.length} licensed 32x32 textures validated`);
  }
}

function execute(L, text, name) {
  const status = lauxlib.luaL_loadbuffer(L, to_luastring(text), null, to_luastring('@' + name));
  if (status !== lua.LUA_OK || lua.lua_pcall(L, 0, 0, 0) !== lua.LUA_OK) {
    throw new Error(`${name}: ${lua.lua_tojsstring(L, -1)}`);
  }
}
const masqueSetup = `
  __masque = {buttons = {}}
  local masque = LibStub:NewLibrary("Masque", 1)
  function masque:Group(addon, group)
      __masque.addon, __masque.group = addon, group
      return {AddButton = function(_, button) __masque.buttons[#__masque.buttons + 1] = button end}
  end
`;
const splitMigrationSetup = `
  local function copy(value)
      if type(value) ~= "table" then return value end
      local result = {}
      for key, child in pairs(value) do result[key] = copy(child) end
      return result
  end
  local function legacy()
      return {enabled = true, hideBlizzard = false, appearance = {palette = "slate"},
          bindings = {left = {type = "spell", spell = "Legacy heal"},
              ["shift-left"] = {type = "spell", spell = "Legacy shift heal"}},
          partyGrid = {width = 151, height = 43, x = -127, y = 31, showSolo = true,
              orientation = "horizontal", growth = "up", perColumn = 3,
              details = {healthFormat = "missing"}},
          grid = {width = 109, height = 41, x = -129, y = 32,
              orientation = "vertical", growth = "down", perColumn = 8,
              details = {healthFormat = "current"}}}
  end
  local function destination()
      return {hideBlizzard = true, frames = {player = {width = 333}},
          appearance = {palette = "midnight"},
          party = {width = 190, x = -200, details = {showPortrait = true}},
          raid = {width = 120, x = -220, details = {showPortrait = false}}}
  end
  local profiles = {
      Default = {EverHeals = legacy(), EverFrames = destination(),
          EverClick = {enabled = false, appearance = {palette = "charcoal"},
              bindings = {left = {type = "spell", spell = "Destination heal"}}}},
      Inactive = {EverHeals = legacy()},
      DisabledLegacy = {EverHeals = legacy(), EverFrames = destination()},
      DisabledFrames = {EverHeals = legacy(), EverFrames = {enabled = false}},
      SparseLegacy = {EverHeals = legacy(), EverFrames = destination()},
      NoLegacy = {EverFrames = destination()},
  }
  profiles.DisabledLegacy.EverHeals.enabled = false
  profiles.SparseLegacy.EverHeals.partyGrid, profiles.SparseLegacy.EverHeals.grid = nil, nil
  __splitProfiles = copy(profiles)
  EverUIDB = {schema = 12, profiles = profiles}
`;
const scenarios = [
  { name: 'Split migration all profiles', addons: ['EverCore'], only: ['split-migration.lua'], setup: splitMigrationSetup },
  { name: 'Split registry core only', addons: ['EverCore'], only: ['frame-click-split.lua'] },
  { name: 'Split frames standalone', addons: ['EverCore', 'EverFrames'], only: ['frame-click-split.lua'] },
  { name: 'Split frames before click', addons: ['EverCore', 'EverFrames', 'EverClick'], only: ['frame-click-split.lua'],
    loginBefore: 'EverClick', beforeLoad: {EverClick: `
      assert(EverClick == nil, "frame registration must not depend on loading EverClick")
      __earlyRegistryCount = 0
      EverCore.ClickFrames:Each(function() __earlyRegistryCount = __earlyRegistryCount + 1 end)
    `} },
  { name: 'Split click before frames', addons: ['EverCore', 'EverClick', 'EverFrames'], only: ['frame-click-split.lua'] },
  { name: 'Split click loaded after login', addons: ['EverCore', 'EverFrames', 'EverClick'],
    loginBefore: 'EverClick', only: ['frame-click-split.lua'] },
  { name: 'Split frames loaded after login', addons: ['EverCore', 'EverClick', 'EverFrames'],
    loginBefore: 'EverFrames', only: ['frame-click-split.lua'] },
  { name: 'Split group provider conflicts', addons: ['EverCore', 'EverFrames', 'EverClick'],
    only: ['group-provider-conflicts.lua'] },
  { name: 'Split native standalone discovery', addons: ['EverCore', 'EverClick'], only: ['frame-click-split.lua'], setup: `
      PlayerFrame = CreateFrame("Button", "PlayerFrame", UIParent, "SecureUnitButtonTemplate")
      PlayerFrame:SetAttribute("unit", "player")
      PlayerFrame:SetAttribute("type1", "target")
      PlayerFrame.RegisterForClicks = function() error("EverClick must not change native click timing") end
      CompactUnitFrame_SetUnit = function() end
      __nativeSecureCount = __secureTemplates
    ` },
  { name: 'EverUI layout editor', addons, ui: true, only: ['layout-editor.lua'], setup: `
      function GameTooltip:IsClampedToScreen() return self.clamped or false end
      function GameTooltip:SetClampedToScreen(value) self.clamped = value end
      function GameTooltip_SetDefaultAnchor(tt, parent)
          tt:SetOwner(parent, "ANCHOR_NONE")
          tt:ClearAllPoints()
          tt:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 20)
      end
    ` },
  { name: 'Cleaner pending visibility', addons: ['EverCore'], only: ['cleaner-pending.lua'] },
  { name: 'Mover lifecycle', addons, ui: true, only: ['movers.lua'] },
  { name: 'Global layout and alignment aids', addons, ui: true, only: ['global-layout.lua'] },
  { name: 'EverFrames player auras', addons, ui: true, only: ['player-auras.lua'] },
  { name: 'Screenshot layout defaults', addons, ui: true, only: ['default-layout.lua'], setup: 'EverUIDB = nil' },
  { name: 'Raised V layout migration', addons, ui: true, only: ['default-layout.lua'], setup: `
      local function profile()
          local frames = {}
          for unit, pos in pairs({
              player = {-260, 385}, target = {260, 385}, pet = {-260, 330},
              targettarget = {260, 330}, focus = {0, 285}, focustarget = {0, 232},
          }) do
              frames[unit] = {point = "BOTTOM", relPoint = "BOTTOM", x = pos[1], y = pos[2]}
          end
          return {EverFrames = {frames = frames,
              castbar = {point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 440}}}
      end
      local inactive, custom = profile(), profile()
      inactive.EverFrames.frames.player.width = 333
      custom.EverFrames.frames.player.x = -300
      custom.EverFrames.frames.target.y = 400
      custom.EverFrames.frames.focus.point = "CENTER"
      custom.EverFrames.frames.pet.relPoint = "TOP"
      custom.EverFrames.castbar.y = 460
      EverUIDB = {schema = 10, profiles = {Default = profile(), Inactive = inactive, Custom = custom}}
      __raisedLayout = true
    ` },
  { name: 'Screenshot layout migration', addons, ui: true, only: ['default-layout.lua'], setup: `
      local function profile()
          return {
              EverPanel = {position = "TOP", fontSize = 13},
              EverMaps = {managePosition = false, hideDiel = false,
                  position = {point = "CENTER", x = 10, y = 20}},
              EverBags = {point = "CENTER", x = 10, y = 20, perRow = 8},
              EverFrames = {
                  frames = {player = {point = "CENTER", x = 10, y = 20, width = 333}},
                  boss = {point = "CENTER", x = 10, y = 20},
                  playerAuras = {buffs = {docked = false, point = "CENTER", x = 10, y = 20}},
              },
              EverHeals = {grid = {point = "CENTER", x = 10, y = 20, fontSize = 12}},
              EverChat = {dock = false, padding = 6, layout = {point = "CENTER", x = 10, y = 20}},
              EverMeter = {point = "CENTER", x = 10, y = 20, mode = "healing"},
              EverBars = {cleanLayout = false, bottomOffset = 100, buttonSize = 34,
                  position = {point = "CENTER", x = 10, y = 20}},
              custom = {kept = true},
          }
      end
      EverUIDB = {schema = 8, profiles = {Default = profile(), Inactive = profile()}}
      __layoutMigrated = true
    ` },
  { name: 'Missing player aura container API', addons: ['EverCore', 'EverFrames'], only: ['suite.lua'],
    setup: 'C_AuraContainerUtil = nil' },
  { name: 'Full suite', addons },
  { name: 'Click-casting standalone', addons: ['EverCore', 'EverClick'], ui: true, only: ['click-casting.lua'] },
  { name: 'Click-casting full suite', addons, ui: true, only: ['click-casting.lua'] },
  { name: 'Click-casting spell picker standalone', addons: ['EverCore', 'EverClick'], ui: true, only: ['click-casting-spells.lua'] },
  { name: 'Click-casting spell picker full suite', addons, ui: true, only: ['click-casting-spells.lua'] },
  { name: 'Raid sizes full suite', addons, ui: true, only: ['raid-sizes.lua'] },
  { name: 'Raid sizes standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['raid-sizes.lua'] },
  { name: 'EverPanel functionality regressions', addons: ['EverCore', 'EverPanel'], ui: true,
    only: ['interop.lua', 'panel.lua'] },
  { name: 'Panel progress bars standalone', addons: ['EverCore', 'EverPanel'], ui: true, only: ['panel-progress.lua'] },
  { name: 'Panel progress bars loaded after login', addons: ['EverCore', 'EverPanel'], ui: true,
    only: ['panel-progress.lua'], loginBefore: 'EverPanel' },
  { name: 'Panel progress bars full suite', addons, ui: true, only: ['panel-progress.lua'] },
  { name: 'Unit-frame component alignment', addons, ui: true, only: ['unit-frame-alignment.lua'] },
  { name: 'Unit-frame alignment standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['unit-frame-alignment.lua'] },
  { name: 'Meter row snapshots', addons: ['EverCore', 'EverMeter'], ui: true,
    only: ['meter-snapshot.lua'] },
  { name: 'EverPanel full-suite regressions', addons, ui: true,
    only: ['interop.lua', 'panel.lua'] },
  { name: 'EverPanel disabled login', addons: ['EverCore', 'EverPanel'], ui: true, only: ['panel.lua'],
    setup: `_G[__tocMeta.EverCore.SavedVariables] = {schema = 2, profiles = {Default = {EverPanel = {enabled = false, gold = false}}}}
      __panelDisabledLogin = true` },
  { name: 'EverPanel loaded after login', addons: ['EverCore', 'EverPanel'], ui: true,
    only: ['interop.lua', 'panel.lua'], loginBefore: 'EverPanel' },
  { name: 'Core only', addons: ['EverCore'] },
  { name: 'AceDB database adapter', addons: ['EverCore'], only: ['ace-database.lua'] },
  { name: 'First-run saved settings', addons, ui: true, aceUI: true,
    only: ['database-first-run.lua'], setup: 'EverUIDB = nil' },
  { name: 'EverUI core first-run', addons: ['EverCore'], ui: true, aceUI: true,
    only: ['database-first-run.lua'], setup: 'EverUIDB = nil' },
  { name: 'Future schema safe startup', addons, only: ['database-startup.lua'], setup: `
      EverUIDB = {
          schema = 99, profileKeys = {["Player-TestRealm"] = "Future"},
          profiles = {Future = {custom = {anchor = 123}}},
          global = {sentinel = 42, EverCoreMenu = {style = "blizzard", advanced = true}},
          probe = {sessions = 91},
      }
      __rejectedDatabase = EverUIDB
    ` },
  ...addons.slice(1).map(addon => ({ name: addon + ' standalone', addons: ['EverCore', addon] })),
  { name: 'Frames + Click', addons: ['EverCore', 'EverFrames', 'EverClick'] },
  { name: 'Reversed group load order', addons: ['EverCore', 'EverClick', 'EverFrames'] },
  { name: 'Reversed full load order', addons: ['EverCore', ...addons.slice(1).reverse()] },
  { name: 'Module API contract', addons, ui: true, only: ['module-api.lua'], beforeLogin: `
      __futureSetups = 0
      EverCore:RegisterModule("FutureModule", { minCoreApi = EverCore.apiVersion + 1,
          provides = { partyFrames = 999, futureOnly = 1 },
          setup = function() __futureSetups = __futureSetups + 1 end,
          setMoveMode = function() __futureSetups = __futureSetups + 1 end,
          commands = { { name = "go", run = function() __futureSetups = __futureSetups + 1 end } } })
      EverCore:RegisterModule("CurrentModule", { minCoreApi = EverCore.apiVersion,
          setup = function() __currentSetups = (__currentSetups or 0) + 1 end })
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
  { name: 'Missing cast API', addons, setup: 'UnitCastingInfo = nil; __missingCastAPI = true' },
  { name: 'Aura failure during setup', addons, detailsOnly: true, setup: `
      __auraError, __initialAuraFailure = true, true
      __units.raid1 = {name = "Raid member", health = 70}
    ` },
  { name: 'Native child with Ever parent', addons, detailsOnly: true, setup: `
      __seedDetails("native")
      EverUIDB.profiles.Default.EverFrames.frames.target.display = "ever"
      __mixedTarget = true
    ` },
  { name: 'Optional solo healing frame', addons, setup: `
      EverUIDB = {schema = 13, profiles = {Default = {EverFrames = {party = {showSolo = true}}}}}
    ` },
  { name: 'Native Edit Mode events', addons, setup: '__createEditMode(true)' },
  { name: 'Native Edit Mode frame fallback', addons, setup: '__createEditMode(false, true)' },
  { name: 'Native Edit Mode events without state API', addons, setup: '__createEditMode(true, true)' },
  { name: 'Edit Mode open during login', addons, compatOnly: true, setup: `
      __initialEditMode = true
      __createEditMode(true):Show()
    ` },
  { name: 'Styled client UI', addons, ui: true },
  { name: 'UI polish', addons, ui: true, only: ['ui-polish.lua'] },
  { name: 'Independent appearance and AceConfig', addons, ui: true, aceUI: true, only: ['appearance.lua'] },
  { name: 'Text outline and shadow', addons, ui: true, only: ['appearance-text.lua'] },
  { name: 'Scale controls and geometry', addons, ui: true, only: ['scale-controls.lua'] },
  { name: 'Scale standalone bags', addons: ['EverCore', 'EverBags'], ui: true, only: ['scale-controls.lua'] },
  { name: 'Scale standalone plates', addons: ['EverCore', 'EverPlates'], ui: true, only: ['scale-controls.lua'] },
  { name: 'Density presets and clearance', addons, ui: true, only: ['density.lua'] },
  { name: 'Readable stock sizing migration', addons, ui: true, only: ['density.lua'], setup: `
      local function profile()
          return {
              EverHeals = {grid = {width = 80, height = 34, fontSize = 10, auras = {iconSize = 10}},
                  partyGrid = {width = 120, height = 36, fontSize = 10, auras = {iconSize = 10}}},
              EverFrames = {raid = {width = 96, height = 38, fontSize = 10, auras = {iconSize = 12}},
                  party = {width = 170, height = 40, fontSize = 11, auras = {iconSize = 12}},
                  castbar = {fontSize = 0}, playerAuras = {perRow = 7}},
              EverBars = {buttonSize = 32, hotkeyFontSize = 10, countFontSize = 11},
              EverPanel = {fontSize = 11}, EverMeter = {fontSize = 11, barHeight = 18},
          }
      end
      local custom = profile()
      custom.EverHeals.grid.width, custom.EverHeals.grid.fontSize = 111, 13
      custom.EverHeals.grid.x, custom.EverHeals.grid.y = -71, 29
      custom.EverBars.buttonSize, custom.EverMeter.barHeight = 34, 24
      custom.EverFrames.playerAuras.perRow, custom.EverFrames.castbar.fontSize = 9, 15
      EverUIDB = {schema = 11, profiles = {Default = profile(), Inactive = profile(), Custom = custom}}
      __readableMigration = true
    ` },
  { name: 'Density standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['density.lua'] },
  { name: 'Unit-frame text contrast', addons, ui: true, only: ['text-contrast.lua'] },
  { name: 'Unit-frame Blizzard parity', addons, ui: true, only: ['unit-frame-parity.lua'] },
  { name: 'Native encounter aura and cast parity', addons, ui: true, only: ['native-parity.lua'] },
  { name: 'Native encounter parity standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['native-parity.lua'] },
  { name: 'Unit-frame parity standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['unit-frame-parity.lua'] },
  { name: 'Nameplate Blizzard parity', addons, ui: true, only: ['nameplates.lua', 'nameplate-parity.lua'] },
  { name: 'Nameplate parity standalone', addons: ['EverCore', 'EverPlates'], ui: true,
    only: ['nameplates.lua', 'nameplate-parity.lua'] },
  { name: 'Nameplate saved aura preference', addons: ['EverCore', 'EverPlates'], ui: true,
    only: ['nameplates.lua', 'nameplate-parity.lua'], setup: `
      EverUIDB = {schema = 12, profiles = {Default = {EverPlates = {nativeAuras = false}}}}
      __savedPlateAuras = true
    ` },
  { name: 'Unit role and state icons', addons, ui: true, only: ['unit-role-icons.lua'] },
  { name: 'Unit role icons standalone frames', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-role-icons.lua'] },
  { name: 'Player indicators enabled after login', addons, ui: true, only: ['unit-role-icons.lua'], setup: `
      EverUIDB = {schema = 10, profiles = {Default = {EverFrames = {
          frames = {player = {display = "native"}},
      }}}}
      __playerInitiallyNative = true
    ` },
  { name: 'Unit role icons saved options', addons, ui: true, only: ['unit-role-icons.lua'], setup: `
      EverUIDB = {schema = 13, profiles = {Default = {EverFrames = {
          party = {details = {showRoleIcon = false}}, raid = {details = {}},
      }}}}
      __savedRoleOption = true
    ` },
  { name: 'Readable unit-frame layout', addons, ui: true, only: ['unit-frame-layout.lua'] },
  { name: 'Readable standalone frames', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-frame-layout.lua'] },
  { name: 'Readable layout saved preferences', addons, ui: true, only: ['unit-frame-layout.lua'], setup: `
      EverUIDB = {schema = 13, profiles = {Default = {EverFrames = {
          party = {details = {autoStackText = false, stackText = false}},
          raid = {details = {autoStackText = false, stackText = true}},
      }}}}
      __savedTextLayout = true
    ` },
  { name: 'Unit portraits and readouts', addons, ui: true, only: ['unit-frame-portraits.lua'] },
  { name: 'Portraits standalone frames', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-frame-portraits.lua'] },
  { name: 'Portraits saved profile', addons, ui: true, only: ['unit-frame-portraits.lua'], setup: `
      EverUIDB = {schema = 13, profiles = {Default = {
          EverFrames = {frames = {player = {width = 240, details = {showPortrait = true, healthFormat = "currentPercent"}}},
              party = {details = {showPortrait = true}}, raid = {details = {showPortrait = false}}},
      }}}
      __savedPortraits = true
    ` },
  { name: 'Portrait API unavailable', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-frame-portraits.lua'], setup: `
      EverUIDB = {schema = 10, profiles = {Default = {EverFrames = {
          frames = {player = {details = {showPortrait = true}}},
      }}}}
      SetPortraitTexture, __noPortraitAPI = nil, true
    ` },
  { name: 'Icon zoom', addons, ui: true, only: ['appearance-icons.lua'] },
  { name: 'Cooldown sweep darkness', addons, ui: true, only: ['appearance-cooldowns.lua'] },
  { name: 'Number font', addons, ui: true, only: ['appearance-numbers.lua'] },
  { name: 'Color option control', addons, ui: true, only: ['color-control.lua'] },
  { name: 'Accent modes and border color', addons, ui: true, aceUI: true, only: ['appearance-colors.lua'] },
  { name: 'Unit reaction and power colors', addons, ui: true, only: ['unit-colors.lua'] },
  { name: 'Health color smoothing', addons, ui: true, only: ['health-gradient.lua'] },
  { name: 'Flat UI depth cues', addons, ui: true, only: ['flat-ui.lua'] },
  { name: 'AceConfig menu contracts', addons, ui: true, only: ['ace-config.lua'] },
  { name: 'EverUI settings navigation', addons, ui: true, aceUI: true, only: ['menu-styles.lua'] },
  { name: 'Settings journeys', addons, ui: true, aceUI: true, only: ['settings-journeys.lua'] },
  { name: 'Appearance surface integration', addons, ui: true, only: ['appearance-surfaces.lua'] },
  { name: 'Architecture repair regressions', addons, ui: true, only: ['architecture-repairs.lua'] },
  { name: 'Minimap clock and addon menu', addons, ui: true, only: ['minimap-addons.lua'] },
  { name: 'Minimap addon menu without EverPanel', addons: ['EverCore', 'EverMaps'], ui: true,
    only: ['minimap-addons.lua'] },
  { name: 'Panel addon menu without EverMaps', addons: ['EverCore', 'EverPanel'], ui: true,
    only: ['minimap-addons.lua'] },
  { name: 'Minimap clock loaded late', addons: ['EverCore', 'EverMaps', 'EverPanel'], ui: true,
    only: ['minimap-addons.lua'], setup: 'TimeManagerClockButton = nil; __lateTimeManager = true' },
  { name: 'Minimap clock saved setting migration', addons: ['EverCore', 'EverMaps'], ui: true,
    only: ['minimap-addons.lua'], setup: `
      __clockMigrated = true
      EverUIDB = {schema = 2, profiles = {Default = {EverMaps = {hideClock = true}}}}
    ` },
  { name: 'EverTips refresh regressions', addons: ['EverCore', 'EverTips'], only: ['tooltips.lua'] },
  { name: 'EverChat functionality regressions', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat.lua'] },
  { name: 'EverChat full-suite regressions', addons, ui: true, only: ['chat.lua'] },
  { name: 'EverChat GlassChat conflict', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat.lua'],
    setup: '__loadedAddons.GlassChat, __chatConflict = true, true' },
  { name: 'EverChat loaded after login', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat.lua'],
    loginBefore: 'EverChat' },
  { name: 'EverChat active voice at startup', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat-voice.lua'],
    setup: 'ChatFrameChannelButton.voiceActive = true; ChatFrameChannelButton.Icon:SetTexture("native-headset")' },
  { name: 'EverChat shortcut menu regressions', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat-menu.lua'] },
  { name: 'EverChat shortcut menu full suite', addons, ui: true, only: ['chat-menu.lua'] },
  { name: 'EverChat shortcut menu unavailable', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat-menu.lua'],
    setup: 'Menu = nil; __noChatMenuAPI = true' },
  { name: 'Audit regressions', addons, ui: true, audit: true },
  { name: 'Standalone frame layout regressions',
    addons: ['EverCore', 'EverFrames', 'EverPanel', 'EverBars', 'EverMeter', 'EverChat'],
    ui: true, audit: true },
  { name: 'Styled client UI in combat login', addons, ui: true, setup: '__inCombat = true' },
  { name: 'Styled client UI with secret meter', addons, ui: true, setup: '__meterSecret = true' },
  ...['EverBars', 'EverMeter', 'EverMaps', 'EverChat'].map(addon => ({ name: addon + ' styled standalone', addons: ['EverCore', addon], ui: true })),
  { name: 'EverBars native layout opt-out', addons: ['EverCore', 'EverBars'], ui: true, setup: `
      __barsOptOut = true
      EverUIDB = {schema = 9, profiles = {Default = {EverBars = {
          cleanLayout = false, manageProgress = false, buttonSize = 40
      }}}}
    ` },
  { name: 'EverPanel micro menu', addons: ['EverCore', 'EverPanel', 'EverBars'], ui: true,
    only: ['micro-menu.lua'], setup: `
      MicroMenu = CreateFrame("Frame", "MicroMenu", UIParent)
      MicroMenu:SetSize(240, 24)
      MicroMenu:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 20)
      for _, name in ipairs({"CharacterMicroButton", "SpellbookMicroButton"}) do
          local button = CreateFrame("Button", name, MicroMenu)
          button:SetSize(24, 24)
          button.Icon = button:CreateTexture()
          button.Icon:SetTexture("test-icon")
          button:SetNormalTexture("ornate")
          button.Click = function(self) self.activated = true end
      end
      BagsBar = CreateFrame("Frame", "BagsBar", UIParent, "SecureHandlerStateTemplate")
      BagsBar:SetSize(180, 32)
      BagsBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 12, 20)
      for _, name in ipairs({"MainMenuBarBackpackButton", "CharacterBag0Slot", "KeyRingButton"}) do
          local button = CreateFrame("Button", name, BagsBar)
          button:SetNormalTexture("bag-border")
          button.icon = button:CreateTexture()
          button.icon:SetTexture("bag-icon")
          button:SetScript("OnClick", function(self) self.activated = true end)
          button:SetScript("OnReceiveDrag", function(self) self.swapped = true end)
          button:SetScript("OnEnter", function(self) self.tooltipShown = true end)
      end
    ` },
  { name: 'EverBars all native bars', addons: ['EverCore', 'EverBars'], ui: true, only: ['bars-layout.lua'], setup: `
      __barsAllNative = true
      __createEditMode(true)
      for _, name in ipairs({"MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7"}) do
          _G[name]:SetScale(0.75)
          _G[name]:Show()
          _G[name .. "Button2"]:SetScale(1.25)
      end
    ` },
  { name: 'Saved shared skin', addons, compatOnly: true, setup: `
      __expectedSkin = true
      EverUIDB = {schema = 2, profileKeys = {["Player - TestRealm"] = "Styled"}, profiles = {
          Default = {EverCore = {skin = {palette = "midnight", accent = "violet"}}},
          Styled = {EverCore = {skin = {palette = "charcoal", accent = "cyan"}}},
      }}
    ` },
  { name: 'Competing addons pause modules', addons, only: ['conflicts.lua'],
    setup: '__loadedAddons.ElvUI, __loadedAddons.Details = true, true',
    beforeLogin: `
      __notified = {paused = {}, ready = {}}
      EverCore.RegisterCallback(__notified, "EverCore_ModulePaused", function(_, name, addon) __notified.paused[name] = addon end)
      EverCore.RegisterCallback(__notified, "EverCore_ModuleReady", function(_, name) __notified.ready[name] = true end)
    ` },
  { name: 'Competing addon allowed in saved settings', addons, only: ['conflicts.lua'], setup: `
      __loadedAddons.Plater, __conflictAllowed = true, true
      EverUIDB = {schema = 2, profiles = {Default = {EverCore = {compat = {allow = {EverPlates = true}}}}}}
    ` },
  { name: 'Masque skins action buttons', addons, ui: true, only: ['interop.lua'], beforeLogin: masqueSetup },
  { name: 'EverUI Masque standalone', addons: ['EverCore', 'EverBars'], ui: true,
    only: ['interop.lua'], beforeLogin: masqueSetup },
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
    execute(L, `__tocMeta = {}\n` + Object.entries(tocMeta).map(([addon, fields]) =>
      `__tocMeta[${JSON.stringify(addon)}] = {${Object.entries(fields).map(([k, v]) =>
        `[${JSON.stringify(k)}] = ${JSON.stringify(v)}`).join(', ')}}`).join('\n'), 'toc metadata');
    if (scenario.ui) execute(L, fs.readFileSync(path.join(__dirname, 'ui-mock.lua'), 'utf8'), 'ui-mock.lua');
    if (scenario.aceUI) execute(L, fs.readFileSync(path.join(__dirname, 'ace-ui-mock.lua'), 'utf8'), 'ace-ui-mock.lua');
    if (scenario.setup) execute(L, scenario.setup, 'scenario setup');
    for (const addon of scenario.addons) {
      if (scenario.loginBefore === addon) execute(L, '__fire("PLAYER_LOGIN"); __advance()', 'early login');
      if (scenario.beforeLoad && scenario.beforeLoad[addon]) execute(L, scenario.beforeLoad[addon], 'before loading ' + addon);
      execute(L, `__namespaces[${JSON.stringify(addon)}] = {}`, 'namespace');
      for (const { file, text } of sources.get(addon)) {
        execute(L, `do local function loadAddon(...)\n${text}\nend\nloadAddon(${JSON.stringify(addon)}, __namespaces[${JSON.stringify(addon)}]) end`, addon + '\\' + file);
      }
      execute(L, `__fire("ADDON_LOADED", ${JSON.stringify(addon)})`, 'addon loaded');
    }
    if (scenario.beforeLogin) execute(L, scenario.beforeLogin, 'provider setup');
    execute(L, (scenario.loginBefore ? '' : '__fire("PLAYER_LOGIN"); ') + '__advance(); __fire("PLAYER_ENTERING_WORLD")', 'login');
    const files = scenario.only || [
      ...(scenario.compatOnly ? [] : [
        ...(scenario.detailsOnly ? [] : ['suite.lua']), 'details.lua', 'panel-layout.lua']),
      'edit-mode.lua', 'solo-visibility.lua', 'live-settings.lua', 'skin.lua', 'nameplates.lua',
      'modules.lua', 'bars-layout.lua', 'interop.lua', ...(scenario.audit ? ['audit-regressions.lua'] : []),
    ];
    for (const file of files) execute(L, fs.readFileSync(path.join(__dirname, file), 'utf8'), file);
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
