const fs = require('fs');
const path = require('path');
const parser = require('luaparse');
const { lua, lauxlib, lualib, to_luastring } = require('fengari');
const root = path.resolve(__dirname, '..', '..');
const addons = ['EverCore', 'EverFrames', 'EverClick', 'EverPlates', 'EverTips', 'EverBags', 'EverPanel', 'EverBars', 'EverMeter', 'EverMaps', 'EverChat', 'EverGuild', 'EverAlts', 'EverFishing'];
const sourceAddons = addons;
const sources = new Map();
// Every addon ships in lockstep with the suite version, which EverCore's toc sets
// (dev/tools/set-version.js changes them all).
const SUITE_VERSION = (fs.readFileSync(path.join(root, 'EverCore', 'EverCore.toc'), 'utf8')
  .match(/^## Version:\s*(\S+)/m) || [])[1];
if (!SUITE_VERSION) throw new Error('EverCore.toc must declare a Version');
const PIN_VERSION = 'for _, meta in pairs(__tocMeta) do meta.Version = "0.3.0" end';
const tocMeta = {};
let count = 0;
for (const addon of sourceAddons) {
  const tocName = addon === 'EverFishing' ? 'EverFishing_Forever.toc' : addon + '.toc';
  const toc = fs.readFileSync(path.join(root, addon, tocName), 'utf8');
  tocMeta[addon] = {};
  for (const match of toc.matchAll(/^## ([^:]+):\s*(.*?)\s*$/gm)) tocMeta[addon][match[1]] = match[2];
  const interfaces = (tocMeta[addon].Interface || '').split(',').map(s => Number(s.trim()));
  for (const version of (addon === 'EverFishing' ? [16001] : [16001, 120000, 120105])) {
    if (!interfaces.includes(version)) throw new Error(`${addon}.toc must support interface ${version}`);
  }
  if (addons.includes(addon) && tocMeta[addon].Version !== SUITE_VERSION) throw new Error(`${addon}.toc must declare Version ${SUITE_VERSION}`);
  if (!(tocMeta[addon].Notes || '').includes('EverSuit')) {
    throw new Error(`${addon}.toc must identify the addon as part of EverSuit`);
  }
  if (addon === 'EverCore' && tocMeta[addon].SavedVariables !== 'EverSuitDB, EverCoreLogDB') {
    throw new Error('EverCore.toc must declare independent settings and diagnostics saved variables');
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
const modules = sourceAddons.slice(1);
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
      ['close', 'search', 'chevron_left', 'chevron_right', 'apps', 'sort', 'sell', 'bedtime', 'swords', 'calendar_month',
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
  __masque = {buttons = {}, groups = {}}
  local masque = LibStub:NewLibrary("Masque", 1)
  function masque:Group(addon, group)
      if group == "Action Bars" then __masque.addon, __masque.group = addon, group end
      local g = {addon = addon, buttons = {}, regions = {}, types = {}, reskins = {}}
      __masque.groups[group] = g
      local list = group == "Action Bars" and __masque.buttons or g.buttons
      function g:AddButton(button, regions, kind)
          list[#list + 1] = button
          g.regions[button], g.types[button] = regions, kind
      end
      function g:RemoveButton(button)
          for i = #list, 1, -1 do if list[i] == button then table.remove(list, i) end end
          g.regions[button] = nil
      end
      function g:ReSkin(button) g.reskins[button] = (g.reskins[button] or 0) + 1 end
      return g
  end
`;
const microSetup = `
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
      -- Modern micro button: a bevel behind an icon drawn as the normal texture.
      local talent = CreateFrame("Button", "TalentMicroButton", MicroMenu)
      talent:SetSize(24, 32)
      talent.Background = talent:CreateTexture()
      talent.PushedBackground = talent:CreateTexture()
      talent:SetNormalTexture("talent-icon")
      talent:SetHighlightTexture("bevel-glow")
      BagsBar = CreateFrame("Frame", "BagsBar", UIParent, "SecureHandlerStateTemplate")
      BagsBar:SetSize(180, 32)
      BagsBar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 12, 20)
      for _, name in ipairs({"MainMenuBarBackpackButton", "CharacterBag0Slot", "KeyRingButton"}) do
          local button = CreateFrame("Button", name, BagsBar)
          button:SetNormalTexture("bag-border")
          button.icon = button:CreateTexture()
          button.icon:SetTexture("bag-icon")
          button.SlotHighlightTexture = button:CreateTexture()
          button.SlotHighlightTexture:Hide()
          button:SetScript("OnClick", function(self) self.activated = true end)
          button:SetScript("OnReceiveDrag", function(self) self.swapped = true end)
          button:SetScript("OnEnter", function(self) self.tooltipShown = true end)
      end
    `;
const altsSetup = '__everaltsSetup = true\ndo local function setup()\n' +
  fs.readFileSync(path.join(__dirname, 'everalts-eversuit.lua'), 'utf8') +
  '\nend setup() end\n__everaltsSetup = false';
const fishingSetup = '__fishingSetup = true\ndo local function setup()\n' +
    fs.readFileSync(path.join(__dirname, 'everfishing-eversuit.lua'), 'utf8') +
    '\nend setup() end\n__fishingSetup = false';
const scenarios = [
  ...[
    { name: 'EverAlts fresh startup', addons: ['EverCore', 'EverAlts'], ui: true,
      only: ['everalts-eversuit.lua'],
      setup: altsSetup },
    { name: 'EverAlts saved late load', addons: ['EverCore', 'EverAlts'], ui: true, loginBefore: 'EverAlts',
      only: ['everalts-eversuit.lua'],
      setup: '__everaltsSaved = true\n' + altsSetup },
    { name: 'EverAlts Forever names', addons: ['EverCore', 'EverAlts'], ui: true,
      only: ['everalts-eversuit.lua'], setup: '__everaltsForever = true\n' + altsSetup },
    { name: 'EverAlts invalid database', addons: ['EverCore', 'EverAlts'], ui: true,
      only: ['everalts-eversuit.lua'],
      setup: '__everaltsInvalid = true\n' + altsSetup },
    { name: 'EverAlts Midnight', addons: ['EverCore', 'EverAlts'], ui: true,
      only: ['everalts-eversuit.lua'],
      setup: fs.readFileSync(path.join(__dirname, 'midnight-setup.lua'), 'utf8') + '\n' + altsSetup },
  ],
  ...[
    { name: 'EverFishing fresh startup', addons: ['EverCore', 'EverFishing'], ui: true,
      only: ['everfishing-eversuit.lua'], setup: fishingSetup },
    { name: 'EverFishing full suite', addons, ui: true,
      only: ['everfishing-eversuit.lua'], setup: fishingSetup },
    { name: 'EverFishing combat late load', addons: ['EverCore', 'EverFishing'], ui: true,
      loginBefore: 'EverFishing', only: ['everfishing-eversuit.lua'],
      setup: '__fishingCombat = true\n' + fishingSetup },
  ],
  ...[addons, ['EverCore', 'EverFrames'], ['EverCore', 'EverClick']].map((installed, i) => ({
    name: ['Midnight full suite', 'Midnight frames standalone', 'Midnight click standalone'][i],
    addons: installed, ui: true, only: ['midnight.lua', 'suite.lua', 'details.lua', 'panel-layout.lua',
      'edit-mode.lua', 'solo-visibility.lua', 'live-settings.lua', 'skin.lua', 'nameplates.lua',
      'modules.lua', 'bars-layout.lua', 'interop.lua'],
    setup: fs.readFileSync(path.join(__dirname, 'midnight-setup.lua'), 'utf8'),
  })),
  ...[['EverCore', 'EverClick'], addons].map((installed, i) => ({
    name: i === 0 ? 'Dual-spec mapped standalone startup' : 'Dual-spec mapped suite startup',
    addons: installed, ui: true, only: ['dual-spec-startup.lua'], setup: `
      __specIndex = 1
      GetSpecialization = function() return __specIndex end
      GetSpecializationInfo = function(index) return index == 1 and 501 or 502, "Spec " .. index end
      EverSuitDB = {baseline = "EverSuit", schema = 1,
        profiles = {Default = {}, Healing = {}, Damage = {}},
        char = {["Player - TestRealm"] = {specializationProfiles = {
          enabled = true, sharedProfile = "Default", profiles = {["spec:501"] = "Healing", ["spec:502"] = "Damage"}
        }}}}
    `,
  })),
  { name: 'Dual-spec profiles', addons: ['EverCore'], ui: true, only: ['dual-spec.lua'] },
  { name: 'Profile sharing', addons: ['EverCore'], ui: true, only: ['profile-share.lua'] },
  { name: 'Dual-spec casting standalone', addons: ['EverCore', 'EverClick'], ui: true, only: ['click-dual-spec.lua'] },
  { name: 'Dual-spec casting full suite', addons, ui: true, only: ['click-dual-spec.lua'] },
  { name: 'Clean saved-data baseline', addons: ['EverCore'], only: ['database-baseline.lua'] },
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
  { name: 'EverSuit layout editor', addons, ui: true, only: ['layout-editor.lua'], setup: `
      function GameTooltip:IsClampedToScreen() return self.clamped or false end
      function GameTooltip:SetClampedToScreen(value) self.clamped = value end
      function GameTooltip_SetDefaultAnchor(tt, parent)
          tt:SetOwner(parent, "ANCHOR_NONE")
          tt:ClearAllPoints()
          tt:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 20)
      end
    ` },
  { name: 'Cleaner pending visibility', addons: ['EverCore'], only: ['cleaner-pending.lua'] },
  { name: 'Layout editor tools', addons: ['EverCore'], ui: true, only: ['layout-editor-tools.lua'] },
  { name: 'Layout editor tools full suite', addons, ui: true, only: ['layout-editor-tools.lua'] },
  { name: 'Mover lifecycle', addons, ui: true, only: ['movers.lua'] },
  { name: 'Global layout and alignment aids', addons, ui: true, only: ['global-layout.lua'] },
  { name: 'EverFrames player auras', addons, ui: true, only: ['player-auras.lua'] },
  { name: 'Player auras saved dispel colors', addons, ui: true, only: ['player-auras.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverCore = {
          unitColors = {customDispel = true, dispel = {Magic = {0.3, 0.7, 0.4}}},
      }}}}
      __customDispelStart = true
    ` },
  { name: 'Hidden auras', addons: ['EverCore', 'EverFrames'], ui: true, only: ['aura-filter.lua'] },
  { name: 'Screenshot layout defaults', addons, ui: true, only: ['default-layout.lua'], setup: 'EverSuitDB = nil' },
  { name: 'Native layout alignment', addons, ui: true, only: ['native-alignment.lua'], setup: 'EverSuitDB = nil' },
  { name: 'Pre-baseline saved settings reset', addons, ui: true, only: ['default-layout.lua'], setup: `
      EverSuitDB = {schema = 13, profileKeys = {["Player - TestRealm"] = "Development"},
          global = {old = true}, probe = {sessions = 99}, profiles = {
              Development = {EverHeals = {bindings = {left = {type = "spell", spell = "Old heal"}}},
                  EverClick = {enabled = false}, EverPanel = {position = "TOP"},
                  EverFrames = {enabled = false, legacyGroupBackup = {raid = {width = 999}}}},
              Inactive = {EverFrames = {frames = {player = {x = 999}}}},
          }}
      __preBaselineDatabase = EverSuitDB
    ` },
  { name: 'Missing player aura container API', addons: ['EverCore', 'EverFrames'], only: ['suite.lua'],
    setup: 'C_AuraContainerUtil = nil' },
  { name: 'Full suite', addons },
  { name: 'EverFrames party pets', addons: ['EverCore', 'EverFrames'], only: ['party-pets.lua'] },
  { name: 'EverFrames party pets with click', addons: ['EverCore', 'EverFrames', 'EverClick'], only: ['party-pets.lua'] },
  { name: 'EverFrames party pets full suite', addons, only: ['party-pets.lua'] },
  { name: 'EverFrames group sorting', addons: ['EverCore', 'EverFrames'], only: ['group-sorting.lua'] },
  { name: 'EverFrames group sorting full suite', addons, only: ['group-sorting.lua'] },
  { name: 'EverFrames flat class resources', addons: ['EverCore', 'EverFrames'], only: ['class-power.lua'] },
  { name: 'EverFrames flat class resources full suite', addons, only: ['class-power.lua'] },
  { name: 'Supported secondary class power colors', addons: ['EverCore', 'EverFrames'], only: ['class-power.lua'],
    setup: 'Enum.PowerType = { HolyPower = 9 }; __extraSecondaryPower = true' },
  { name: 'Debuff types standalone frames', addons: ['EverCore', 'EverFrames'], only: ['debuff-types.lua'] },
  { name: 'Debuff types full suite', addons, only: ['debuff-types.lua'] },
  { name: 'Client-drawn auras', addons: ['EverCore', 'EverFrames'], only: ['aura-containers.lua'] },
  { name: 'Client-drawn auras saved dispel colors', addons: ['EverCore', 'EverFrames'], only: ['aura-containers.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverCore = {
          unitColors = {customDispel = true, dispel = {Magic = {0.3, 0.7, 0.4}}},
      }}}}
      __customDispelStart = true
    ` },
  { name: 'Client-drawn auras full suite', addons, only: ['aura-containers.lua'] },
  // Main tank frames are on by default; these start from a profile that turned them off.
  { name: 'Main tank frames', addons: ['EverCore', 'EverFrames'], only: ['main-tank.lua'], setup: 'EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverFrames = {maintank = {enabled = false}}}}}' },
  { name: 'Main tank frames full suite', addons, only: ['main-tank.lua'], setup: 'EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverFrames = {maintank = {enabled = false}}}}}' },
  { name: 'Compact raid cells', addons: ['EverCore', 'EverFrames'], only: ['compact-raid.lua'] },
  { name: 'Compact raid cells full suite', addons, only: ['compact-raid.lua'] },
  { name: 'Frame polish', addons: ['EverCore', 'EverFrames'], only: ['frame-polish.lua'] },
  { name: 'Frame polish full suite', addons, only: ['frame-polish.lua'] },
  { name: 'Raid tools', addons: ['EverCore', 'EverFrames'], only: ['raid-tools.lua'], setup: `
      CompactRaidFrameManager = CreateFrame("Frame", "CompactRaidFrameManager", UIParent)
      CompactRaidFrameManager:RegisterEvent("UPDATE_TEST")
      __inRaid, __readyChecks, __rolePolls = false, 0, 0
      LE_PARTY_CATEGORY_INSTANCE, __members, __instanceGroup = 2, 0, false
      IsInGroup = function(category) if category == 2 then return __instanceGroup end return __group ~= "solo" end
      GetNumGroupMembers = function() return __members end
      IsInRaid = function() return __inRaid end
      PlaceRaidMarker = function() end
      DoReadyCheck = function() __readyChecks = __readyChecks + 1 end
      InitiateRolePoll = function() __rolePolls = __rolePolls + 1 end
      C_PartyInfo = C_PartyInfo or {}
      C_PartyInfo.DoCountdown = function(seconds) __countdown = seconds end
      C_PartyInfo.LeaveParty = function() __left = true end
    ` },
  { name: 'Raid tools full suite', addons, only: ['raid-tools.lua'], setup: `
      CompactRaidFrameManager = CreateFrame("Frame", "CompactRaidFrameManager", UIParent)
      CompactRaidFrameManager:RegisterEvent("UPDATE_TEST")
      __inRaid, __readyChecks, __rolePolls = false, 0, 0
      LE_PARTY_CATEGORY_INSTANCE, __members, __instanceGroup = 2, 0, false
      IsInGroup = function(category) if category == 2 then return __instanceGroup end return __group ~= "solo" end
      GetNumGroupMembers = function() return __members end
      IsInRaid = function() return __inRaid end
      PlaceRaidMarker = function() end
      DoReadyCheck = function() __readyChecks = __readyChecks + 1 end
      InitiateRolePoll = function() __rolePolls = __rolePolls + 1 end
      C_PartyInfo = C_PartyInfo or {}
      C_PartyInfo.DoCountdown = function(seconds) __countdown = seconds end
      C_PartyInfo.LeaveParty = function() __left = true end
    ` },
  { name: 'Boss alignment', addons: ['EverCore', 'EverFrames'], only: ['boss-align.lua'] },
  { name: 'Boss alignment full suite', addons, only: ['boss-align.lua'] },
  { name: 'Group fader', addons: ['EverCore', 'EverFrames'], only: ['group-fader.lua'] },
  { name: 'Group fader full suite', addons, only: ['group-fader.lua'] },
  { name: 'Probe heal prediction', addons: ['EverCore'], ui: true, only: ['probe-overtime.lua'] },
  { name: 'Probe heal prediction full suite', addons, ui: true, only: ['probe-overtime.lua'] },
  { name: 'Probe nameplate samples', addons: ['EverCore'], ui: true, only: ['probe-plates.lua'] },
  { name: 'Click-casting standalone', addons: ['EverCore', 'EverClick'], ui: true, only: ['click-casting.lua'] },
  { name: 'Click-casting full suite', addons, ui: true, only: ['click-casting.lua'] },
  { name: 'Click-casting spell picker standalone', addons: ['EverCore', 'EverClick'], ui: true, only: ['click-casting-spells.lua'] },
  { name: 'Click-casting spell picker full suite', addons, ui: true, only: ['click-casting-spells.lua'] },
  { name: 'Click-casting advanced standalone', addons: ['EverCore', 'EverClick'], ui: true,
    only: ['click-advanced.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') },
  { name: 'Click-casting advanced full suite', addons, ui: true,
    only: ['click-advanced.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') },
  { name: 'Click-casting header standalone', addons: ['EverCore', 'EverClick'], ui: true,
    only: ['click-header.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') },
  { name: 'Click-casting header full suite', addons, ui: true,
    only: ['click-header.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') },
  { name: 'Click-casting immediate registry', addons: ['EverCore', 'EverClick'], ui: true,
    only: ['click-header.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8')
      + '\nClickCastFrames = nil\n__plainRegistry = true\n' },
  { name: 'Click-casting header combat login', addons: ['EverCore', 'EverClick'], ui: true,
    only: ['click-header.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') + '\n__inCombat = true\n' },
  { name: 'Click-casting foreign header', addons: ['EverCore', 'EverClick'], ui: true,
    only: ['click-header.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8')
      + '\n__foreignHeader = CreateFrame("Frame", "ClickCastHeader", UIParent, "SecureHandlerBaseTemplate")\n' },
  { name: 'Click-casting saved specialization', addons: ['EverCore', 'EverClick'], ui: true,
    only: ['click-advanced.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') + `
      __savedSpecFixture = true
      function GetSpecialization() return 1 end
      function GetSpecializationInfo() return 101, "Saved spec" end
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverClick = {
          useSpecializationBindings = true,
          bindings = {["ctrl-left"] = {type = "spell", spell = "Saved shared heal"}},
          specializations = {["spec:101"] = {
              bindings = {["ctrl-left"] = {type = "spell", spell = "Saved specialization heal"}},
              bindingSets = {friendly = {["ctrl-left"] = {type = "spell", spell = "Saved reaction heal"}},
                  hostile = {}, combat = {}, ooc = {}},
          }},
      }}}}
    ` },
  ...['PRIEST', 'DRUID', 'PALADIN', 'SHAMAN', 'MONK', 'EVOKER'].map(className => ({
    name: `Click-casting class preset ${className}`, addons: ['EverCore', 'EverClick'], ui: true,
    only: ['click-presets.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') +
      `\n__presetClass = "${className}"\n` +
      fs.readFileSync(path.join(__dirname, 'click-presets-setup.lua'), 'utf8'),
  })),
  { name: 'Click-casting class preset full suite', addons, ui: true,
    only: ['click-presets.lua'], setup: fs.readFileSync(path.join(__dirname, 'click-secure-mock.lua'), 'utf8') + '\n' +
      fs.readFileSync(path.join(__dirname, 'click-presets-setup.lua'), 'utf8') },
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
  { name: 'Meter breakdown panel', addons: ['EverCore', 'EverMeter'], ui: true, only: ['meter-breakdown.lua'] },
  { name: 'Meter second window', addons: ['EverCore', 'EverMeter'], ui: true, only: ['meter-second.lua'] },
  { name: 'Meter death recap', addons: ['EverCore', 'EverMeter'], ui: true, only: ['meter-recap.lua'] },
  { name: 'Meter row snapshots', addons: ['EverCore', 'EverMeter'], ui: true,
    only: ['meter-snapshot.lua'] },
  { name: 'EverPanel full-suite regressions', addons, ui: true,
    only: ['interop.lua', 'panel.lua'] },
  { name: 'EverPanel disabled login', addons: ['EverCore', 'EverPanel'], ui: true, only: ['panel.lua'],
    setup: `EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverPanel = {enabled = false, gold = false}}}}
      __panelDisabledLogin = true` },
  { name: 'EverPanel loaded after login', addons: ['EverCore', 'EverPanel'], ui: true,
    only: ['interop.lua', 'panel.lua'], loginBefore: 'EverPanel' },
  { name: 'Guild bank ledger', addons: ['EverCore', 'EverGuild'], ui: true, only: ['guild-bank.lua'] },
  { name: 'Guild ledger synchronization', addons: ['EverCore', 'EverGuild'], ui: true, only: ['guild-sync.lua'],
    setup: `__commSource = ${JSON.stringify(fs.readFileSync(path.join(root, 'EverCore', 'Libs', 'LibEverComm', 'LibEverComm.lua'), 'utf8'))}` },
  { name: 'Guild bank loaded after login', addons: ['EverCore', 'EverGuild'], ui: true,
    only: ['guild-bank.lua'], loginBefore: 'EverGuild' },
  { name: 'Core only', addons: ['EverCore'] },
  { name: 'Retained diagnostics', addons: ['EverCore'], ui: true, only: ['diagnostics.lua'], setup: `
      __originalErrorHandler = function(err, context)
        __errors[#__errors + 1] = err
        __handlerContext = context
        return "forwarded"
      end
      __currentErrorHandler = __originalErrorHandler
      geterrorhandler = function() return __currentErrorHandler end
      seterrorhandler = function(fn) __currentErrorHandler = fn end
    ` },
  { name: 'Diagnostics with BugGrabber', addons: ['EverCore'], ui: true, only: ['diagnostics.lua'], setup: `
      __withBugGrabber = true
      BugGrabber = {RegisterCallback = function(owner, event, fn) __bugCallback = fn end}
    ` },
  { name: 'Diagnostics after database failure', addons: ['EverCore'], ui: true, only: ['diagnostics.lua'],
    setup: '__invalidMainDB = true; EverSuitDB = false' },
  // version.lua's peers are older, equal and newer than 0.3.0, so these pin the suite there.
  { name: 'EverSuit version check', addons: ['EverCore', 'EverGuild'], ui: true, only: ['version.lua'],
    setup: PIN_VERSION },
  { name: 'EverSuit version mismatch', addons: ['EverCore', 'EverGuild'], ui: true, only: ['version.lua'],
    setup: PIN_VERSION + '; __versionMismatch = true; __tocMeta.EverGuild.Version = "0.2.0"' },
  { name: 'AceDB database adapter', addons: ['EverCore'], only: ['ace-database.lua'] },
  { name: 'AceDB Forever character profiles', addons: ['EverCore'], only: ['ace-database.lua'], setup: `
      __regionalDatabase = true
      RegionalUniqueNamesEnabled = function() return true end
      UnitNameUnmodified = function() return "Player", "Family" end
      GetRealmName = function() return "" end
      C_GameRules = {IsGameRuleActive = function() return false end}
      Enum.GameRule = {RPRuleset = 1, PvPRuleset = 2, HardcoreRuleset = 3}
      EverSuitDB = {baseline = "EverSuit", schema = 1,
          profiles = {Default = {}, ["Player-"] = {sentinel = true}},
          profileKeys = {["Player-"] = "Default", ["Player Other"] = "Default"}}
    ` },
  { name: 'First-run saved settings', addons, ui: true, aceUI: true,
    only: ['database-first-run.lua'], setup: 'EverSuitDB = nil' },
  { name: 'First-run late layout', addons: ['EverCore', 'EverFrames'], ui: true, aceUI: true,
    only: ['database-first-run.lua'], loginBefore: 'EverFrames', setup: 'EverSuitDB = nil' },
  { name: 'First-run combat layout', addons: ['EverCore', 'EverFrames', 'EverBars', 'EverMeter', 'EverChat'],
    ui: true, aceUI: true, only: ['database-first-run.lua'],
    setup: 'EverSuitDB = nil; __inCombat = true; __firstRunCombat = true' },
  { name: 'First-run paused layout', addons: ['EverCore', 'EverBars', 'EverMeter'],
    ui: true, only: ['database-first-run.lua'],
    setup: 'EverSuitDB = nil; __loadedAddons.Details = true; __firstRunConflict = true' },
  { name: 'First-run layout failure', addons: ['EverCore'], ui: true,
    only: ['database-first-run.lua'], setup: 'EverSuitDB = nil; __firstRunFailure = true' },
  { name: 'Existing layout preserved', addons: ['EverCore', 'EverFrames', 'EverBars'],
    ui: true, only: ['database-first-run.lua'], setup: `
      __existingLayout = true
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {
          EverFrames = {frames = {player = {x = -315}}},
          EverBars = {buttonSize = 40, bottomOffset = 60, barsVersion = 4}
      }}}
    ` },
  { name: 'EverSuit core first-run', addons: ['EverCore'], ui: true, aceUI: true,
    only: ['database-first-run.lua'], setup: 'EverSuitDB = nil' },
  { name: 'Legacy data isolation', addons: ['EverCore'], ui: true, aceUI: true,
    only: ['database-first-run.lua'], setup: `
      EverUIDB = {baseline = "EverUI", global = {sentinel = 42}}
      __legacySaved = EverUIDB
      EverSuitDB = nil
    ` },
  { name: 'Future schema safe startup', addons, only: ['database-startup.lua'], setup: `
      EverSuitDB = {
          baseline = "EverSuit", schema = 99, profileKeys = {["Player-TestRealm"] = "Future"},
          profiles = {Future = {custom = {anchor = 123}}},
          global = {sentinel = 42, EverCoreMenu = {style = "blizzard", advanced = true}},
          probe = {sessions = 91},
      }
      __rejectedDatabase = EverSuitDB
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
  ...[addons, ['EverCore', 'EverFrames']].map((installed, i) => ({
    name: i === 0 ? 'Forever secret unit values' : 'Forever secret unit values standalone frames',
    addons: installed, ui: true, only: ['forever-secrets.lua'], setup: `
      -- The Forever client blocks every arithmetic and ordering operator on secret values.
      local meta = getmetatable(__secret)
      for _, key in ipairs({"__add", "__mul", "__div", "__mod", "__pow", "__unm", "__idiv"}) do
          meta[key] = function() error("restricted arithmetic") end
      end
      meta.__le = function() error("restricted comparison") end
      meta.__len = function() error("restricted length") end
      -- Client secrets keep their primitive type, so type() guards alone are not a secret check.
      local rawtype = type
      function type(value) if rawequal(value, __secret) then return "number" end return rawtype(value) end
      function issecretvalue(value) return rawtype(value) == "table" and rawget(value, "secret") == true end
      function canaccesstable(value) return rawtype(value) == "table" and not issecretvalue(value) end
      __units.player.health, __units.player.power, __absorb = __secret, __secret, __secret
      UnitGetIncomingHeals = function() return __secret end
      UnitGetTotalHealAbsorbs = function() return __secret end
      -- Range is always secret on Forever.
      UnitInRange = function() return __secret, __secret end
      -- The client evaluates color curves against restricted health and returns secret colors.
      C_CurveUtil.CreateColorCurve = function()
          return {points = {}, AddPoint = function(self, x, color) self.points[#self.points + 1] = {x, color} end}
      end
      local scaledHealth = UnitHealthPercent
      UnitHealthPercent = function(unit, predicted, curve)
          if rawtype(curve) == "table" and curve.points then
              __curveQueries = (__curveQueries or 0) + 1
              return CreateColor(__secret, __secret, __secret)
          end
          return scaledHealth(unit, predicted, curve)
      end
    ` })),
  { name: 'Forever secret nameplate values', addons: ['EverCore', 'EverPlates'], ui: true,
    only: ['nameplate-secrets.lua'], setup: `
      -- As in the Forever secret unit values scenario: no arithmetic or ordering on secrets.
      local meta = getmetatable(__secret)
      for _, key in ipairs({"__add", "__mul", "__div", "__mod", "__pow", "__unm", "__idiv"}) do
          meta[key] = function() error("restricted arithmetic") end
      end
      meta.__le = function() error("restricted comparison") end
      meta.__lt = function() error("restricted comparison") end
      meta.__len = function() error("restricted length") end
      local rawtype = type
      function type(value) if rawequal(value, __secret) then return "number" end return rawtype(value) end
      function issecretvalue(value) return rawtype(value) == "table" and rawget(value, "secret") == true end
      function canaccesstable(value) return rawtype(value) == "table" and not issecretvalue(value) end
      C_CurveUtil.CreateColorCurve = function()
          return {points = {}, AddPoint = function(self, x, color) self.points[#self.points + 1] = {x, color} end}
      end
      local scaledHealth = UnitHealthPercent
      UnitHealthPercent = function(unit, predicted, curve)
          if rawtype(curve) == "table" and curve.points then
              __curveQueries = (__curveQueries or 0) + 1
              return CreateColor(__secret, __secret, __secret, __secret)
          end
          return scaledHealth(unit, predicted, curve)
      end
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
      EverSuitDB.profiles.Default.EverFrames.frames.target.display = "ever"
      __mixedTarget = true
    ` },
  { name: 'Optional solo healing frame', addons, setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverFrames = {party = {showSolo = true}}}}}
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
  { name: 'EverBags bank window', addons: ['EverCore', 'EverBags'], ui: true, only: ['bank-window.lua'], setup: `
    BANK_CONTAINER = -1
    BankFrame = CreateFrame("Frame", "BankFrame", UIParent)
  ` },
  { name: 'EverBags search keywords and tabs', addons: ['EverCore', 'EverBags'], ui: true, only: ['bags-filters.lua'],
    setup: 'GetDetailedItemLevelInfo = function(link) return __itemLevels and __itemLevels[link] end' },
  { name: 'EverBags bank transfers', addons: ['EverCore', 'EverBags'], ui: true, only: ['bags-transfer.lua'], setup: `
    BANK_CONTAINER = -1
    BankFrame = CreateFrame("Frame", "BankFrame", UIParent)
  ` },
  { name: 'EverBags restock panel', addons: ['EverCore', 'EverBags'], ui: true, only: ['bags-restock.lua'], setup: `
    BANK_CONTAINER = -1
    BankFrame = CreateFrame("Frame", "BankFrame", UIParent)
  ` },
  { name: 'Scale standalone plates', addons: ['EverCore', 'EverPlates'], ui: true, only: ['scale-controls.lua'] },
  { name: 'Density presets and clearance', addons, ui: true, only: ['density.lua'] },
  { name: 'Density standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['density.lua'] },
  { name: 'Layout presets', addons, ui: true, only: ['layout-presets.lua'] },
  { name: 'Preset refresh with unanchored native frames', addons, ui: true, only: ['preset-refresh.lua'] },
  { name: 'Layout preset footprints', addons, ui: true, only: ['layout-footprint.lua'],
    suiteScale: true, setup: `__footprintReport = ${process.env.FOOTPRINT_REPORT ? 'true' : 'false'}; __footprintStrict = ${process.env.FOOTPRINT_REPORT ? 'false' : 'true'}` },
  { name: 'EverSuit scale', addons, ui: true, only: ['suite-scale.lua'], suiteScale: true },
  { name: 'Unit-frame text contrast', addons, ui: true, only: ['text-contrast.lua'] },
  { name: 'Unit-frame Blizzard parity', addons, ui: true, only: ['unit-frame-parity.lua'] },
  { name: 'HoT prediction', addons: ['EverCore', 'EverFrames'], ui: true, only: ['hot-prediction.lua'] },
  { name: 'DoT prediction', addons: ['EverCore', 'EverFrames', 'EverPlates'], ui: true, only: ['dot-prediction.lua'] },
  { name: 'DoT standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['dot-prediction.lua'] },
  { name: 'DoT standalone plates', addons: ['EverCore', 'EverPlates'], ui: true, only: ['dot-prediction.lua'] },
  { name: 'Native encounter aura and cast parity', addons, ui: true, only: ['native-parity.lua'] },
  { name: 'Native encounter parity standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['native-parity.lua'] },
  { name: 'Unit-frame parity standalone frames', addons: ['EverCore', 'EverFrames'], ui: true, only: ['unit-frame-parity.lua'] },
  { name: 'Nameplate Blizzard parity', addons, ui: true, only: ['nameplates.lua', 'nameplate-parity.lua'] },
  { name: 'Nameplate parity standalone', addons: ['EverCore', 'EverPlates'], ui: true,
    only: ['nameplates.lua', 'nameplate-parity.lua'] },
  { name: 'Nameplate saved aura preference', addons: ['EverCore', 'EverPlates'], ui: true,
    only: ['nameplates.lua', 'nameplate-parity.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverPlates = {nativeAuras = false}}}}
      __savedPlateAuras = true
    ` },
  { name: 'Unit role and state icons', addons, ui: true, only: ['unit-role-icons.lua'] },
  { name: 'Unit role icons standalone frames', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-role-icons.lua'] },
  { name: 'Player indicators enabled after login', addons, ui: true, only: ['unit-role-icons.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverFrames = {
          frames = {player = {display = "native"}},
      }}}}
      __playerInitiallyNative = true
    ` },
  { name: 'Unit role icons saved options', addons, ui: true, only: ['unit-role-icons.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverFrames = {
          party = {details = {showRoleIcon = false}}, raid = {details = {}},
      }}}}
      __savedRoleOption = true
    ` },
  { name: 'Readable unit-frame layout', addons, ui: true, only: ['unit-frame-layout.lua'] },
  { name: 'Mirror timers', addons, ui: true, only: ['mirror-timers.lua'] },
  { name: 'Readable standalone frames', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-frame-layout.lua'] },
  { name: 'Readable layout saved preferences', addons, ui: true, only: ['unit-frame-layout.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverFrames = {
          party = {details = {autoStackText = false, stackText = false}},
          raid = {details = {autoStackText = false, stackText = true}},
      }}}}
      __savedTextLayout = true
    ` },
  { name: 'Unit portraits and readouts', addons, ui: true, only: ['unit-frame-portraits.lua'] },
  { name: 'Unit status event routing', addons, ui: true, only: ['status-routing.lua'] },
  { name: 'Portraits standalone frames', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-frame-portraits.lua'] },
  { name: 'Portraits saved profile', addons, ui: true, only: ['unit-frame-portraits.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {
          EverFrames = {frames = {player = {width = 240, details = {showPortrait = true, healthFormat = "currentPercent"}}},
              party = {details = {showPortrait = true}}, raid = {details = {showPortrait = false}}},
      }}}
      __savedPortraits = true
    ` },
  { name: 'Portrait API unavailable', addons: ['EverCore', 'EverFrames'], ui: true,
    only: ['unit-frame-portraits.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverFrames = {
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
  { name: 'Saved grouped reaction colors', addons, ui: true, only: ['unit-colors.lua'], setup: `
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverCore = {
          unitColors = {customReaction = true, reaction = {
              hostile = {0.6, 0.2, 0.8}, friendly = {0.2, 0.8, 0.4},
          }},
      }}}}
      __savedLegacyColors = true
    ` },
  { name: 'Additional supported power colors', addons, ui: true, only: ['unit-colors.lua'], setup: `
      Enum.PowerType = { LunarPower = 8, HolyPower = 9 }
      PowerBarColor.LUNAR_POWER = { r = 0.3, g = 0.5, b = 0.8 }
      __extraPowerColors = true
    ` },
  { name: 'Health color smoothing', addons, ui: true, only: ['health-gradient.lua'] },
  { name: 'EverFrames native parity', addons: ['EverCore', 'EverFrames'], ui: true, only: ['native-parity.lua'] },
  { name: 'EverFrames native parity full suite', addons, ui: true, only: ['native-parity.lua'] },
  { name: 'Flat UI depth cues', addons, ui: true, only: ['flat-ui.lua'] },
  { name: 'AceConfig menu contracts', addons, ui: true, only: ['ace-config.lua'] },
  { name: 'EverSuit settings navigation', addons, ui: true, aceUI: true, only: ['menu-styles.lua'] },
  { name: 'Settings journeys', addons, ui: true, aceUI: true, only: ['settings-journeys.lua'] },
  { name: 'Pixel alignment sweep', addons, ui: true, only: ['pixel-sweep.lua'] },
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
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverMaps = {hideClock = true}}}}
    ` },
  { name: 'EverTips refresh regressions', addons: ['EverCore', 'EverTips'], only: ['tooltips.lua'] },
  { name: 'EverChat functionality regressions', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat.lua'] },
  { name: 'EverChat repeat filter', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat-filter.lua'] },
  { name: 'EverChat addon links', addons: ['EverCore', 'EverChat'], ui: true, only: ['chat-links.lua'], setup: `
      -- Blizzard's addon link type raises EventRegistry's SetItemRef on click.
      LinkUtil = {IsLinkHandlerRegistered = function(linkType) return linkType == "addon" end}
      EventRegistry = {callbacks = {}}
      function EventRegistry:RegisterCallback(event, fn, owner)
          self.callbacks[event] = self.callbacks[event] or {}
          table.insert(self.callbacks[event], {fn = fn, owner = owner})
      end
      function EventRegistry:TriggerEvent(event, ...)
          for _, cb in ipairs(self.callbacks[event] or {}) do cb.fn(cb.owner, ...) end
      end
      __nativeLinkClick = ChatFrame1:GetScript("OnHyperlinkClick")
    ` },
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
  { name: 'EverBars migrates native bar settings', addons: ['EverCore', 'EverBars'], ui: true,
    only: ['bars-layout.lua'], setup: `
      __barsMigration = true
      function GetActionBarToggles() return true, false, true, false, false, false, false end
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverBars = {
          cleanLayout = true, rows = 3, hotkeyFontSize = 12, fade = {mainBars = "mouseover", microMenu = "hidden"}
      }}}}
    ` },
  { name: 'EverPanel micro menu', addons: ['EverCore', 'EverPanel', 'EverBars'], ui: true,
    only: ['micro-menu.lua'], setup: microSetup },
  { name: 'EverBars Masque menu buttons', addons: ['EverCore', 'EverBars'], ui: true,
    only: ['masque-menu.lua'], setup: microSetup, beforeLogin: masqueSetup },
  { name: 'EverBars XP bars on EverPanel', addons: ['EverCore', 'EverBars', 'EverPanel'], ui: true, only: ['bars-panel.lua'] },
  { name: 'EverBars all bars', addons: ['EverCore', 'EverBars'], ui: true, only: ['bars-layout.lua'], setup: `
      __barsAll = true
      __createEditMode(true)
      function GetActionBarToggles() return true, true, true, true, true, true, true end
    ` },
  { name: 'Saved shared skin', addons, compatOnly: true, setup: `
      __expectedSkin = true
      EverSuitDB = {baseline = "EverSuit", schema = 1, profileKeys = {["Player - TestRealm"] = "Styled"}, profiles = {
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
      EverSuitDB = {baseline = "EverSuit", schema = 1, profiles = {Default = {EverCore = {compat = {allow = {EverPlates = true}}}}}}
    ` },
  { name: 'Masque skins action buttons', addons, ui: true, only: ['interop.lua'], beforeLogin: masqueSetup },
  { name: 'EverSuit Masque standalone', addons: ['EverCore', 'EverBars'], ui: true,
    only: ['interop.lua'], beforeLogin: masqueSetup },
];
let total = 0;
const selected = process.argv.length > 2
  ? scenarios.filter(scenario => process.argv.slice(2).includes(scenario.name))
  : scenarios;
const missing = process.argv.slice(2).filter(name => !scenarios.some(scenario => scenario.name === name));
if (missing.length) throw new Error(`Unknown or unavailable test scenarios: ${missing.join(', ')}`);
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
      // The client library needs the full action-button API; tests use a recording stand-in.
      if (addon === 'EverBars') execute(L, fs.readFileSync(path.join(__dirname, 'lab-mock.lua'), 'utf8'), 'lab-mock.lua');
      execute(L, `__namespaces[${JSON.stringify(addon)}] = {}`, 'namespace');
      for (const { file, text } of sources.get(addon)) {
        execute(L, `do local function loadAddon(...)\n${text}\nend\nloadAddon(${JSON.stringify(addon)}, __namespaces[${JSON.stringify(addon)}]) end`, addon + '\\' + file);
      }
      // Legacy scenarios pin exact physical-pixel geometry: run them at a fixed 100% suite
      // scale (identical to the pre-suite-scale behavior). suiteScale scenarios keep automatic scaling.
      if (addon === 'EverCore' && !scenario.suiteScale) {
        execute(L, 'if EverCore and EverCore.ScaleDefaults then EverCore.ScaleDefaults.auto = false end', 'fixed suite scale');
      }
      execute(L, `__fire("ADDON_LOADED", ${JSON.stringify(addon)})`, 'addon loaded');
    }
    if (scenario.beforeLogin) execute(L, scenario.beforeLogin, 'provider setup');
    execute(L, (scenario.loginBefore ? '' : '__fire("PLAYER_LOGIN"); ') + '__advance(); __fire("PLAYER_ENTERING_WORLD")', 'login');
    const files = scenario.only || [
      ...(scenario.compatOnly ? [] : [
        ...(scenario.detailsOnly ? [] : ['suite.lua']), 'details.lua', 'panel-layout.lua']),
      'edit-mode.lua', 'solo-visibility.lua', 'live-settings.lua', 'skin.lua', 'nameplates.lua',
      'modules.lua', 'bars-layout.lua', 'bars-panel.lua', 'interop.lua', ...(scenario.audit ? ['audit-regressions.lua'] : []),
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
