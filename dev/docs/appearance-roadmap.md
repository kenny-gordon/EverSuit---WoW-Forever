# Appearance roadmap

The suite settings pages are **Profiles** (who), **Layout** (where) and
**Appearance** (how). This roadmap covers the Appearance page. It sorts the proposed Appearance options by what EverSuit already has, what
fits the suite, and what does not suit WoW: Forever or EverSuit's design
(flat, secure-safe, low taint, independent modules sharing EverCore).

Status key:

- **Have**: shipped today (page and setting named).
- **Planned**: fits the suite; listed in rough priority order per group.
- **Later**: possible but large, or only useful after something else lands.
- **Not a fit**: conflicts with secure frames, taint safety, or the flat design.

All new suite options must follow the existing contract: they live on the
Appearance page, resolve per module through `EverCore:GetModuleVisual`, honour
**Custom for this module** overrides, and repaint live without changing frame
geometry in combat.

## Global theme and panels

| Idea | Status | Notes |
| --- | --- | --- |
| Skin palette | Have | Appearance > Colors and surfaces > **Skin palette** (Charcoal, Slate, Midnight). A pitch-black and a light-grey palette are cheap additions to the palette table in `Skin.lua`. |
| Surface opacity | Have | **Surface opacity** (0.35 to 1; lower values make text unreadable on the flat skin). |
| Accent mode (static, class, role) | Have | **Interface accent** offers Gold, Cyan, Teal, Violet, **Class color**, **Role color** and **Custom color**. Role color follows specialization and group-role changes and repaints live (color only, no geometry). |
| Accent color picker | Have | **Custom accent color**, using the shared `color` option type (Blizzard color picker; right-click restores the default). |
| Border style | Later | 1px solid is the design baseline. A "None" option is easy; double-line and glow need new skin primitives in `Skin.Flat`, which every module shares. |
| Border color | Have | **Border color** (`skin.borderColor`, black by default) repaints the shared border role, including buff icon borders. Debuff, dispel and item-quality borders keep their gameplay colors. Overridable per module. |
| Drop shadow / glow | Have | **Soft shadows** toggle: a three-step falloff drawn outside floating windows, menus, bags, the meter and tooltips (`Skin.Shadow`), built from solid textures so it stays pixel-snapped at every scale. Glow is left out to keep the flat style. |

## Typography

| Idea | Status | Notes |
| --- | --- | --- |
| Primary font | Have | Appearance > Fonts and bar textures > **Font**. |
| Secondary (number) font | Have | Appearance > Fonts and bar textures > **Number font** (`media.numberFont`). Cooldown, duration, stack, health, power, cast-time and meter values use it through `EC.Media:SetNumberFont`. Defaults to **Same as font** so the existing look is unchanged; Barlow Condensed is a good condensed choice. Overridable per module. |
| Font outline mode | Have | Appearance > Fonts and bar textures > **Text outline** (Module default, None, Thin, Thick, Monochrome). Overridable per module. EverTips' own **Outline** still applies when the suite is on Module default. |
| Font shadow | Have | **Text shadow** (Only without an outline, Always, Never). Overridable per module. |
| Restyle Blizzard fonts | Have | Appearance > Fonts and bar textures > **Restyle Blizzard shared fonts**. It stays suite-wide only, because the shared font objects affect every addon. |

## Textures and media

| Idea | Status | Notes |
| --- | --- | --- |
| Primary status bar texture | Have | Appearance > Fonts and bar textures > **Bar texture**, through LibSharedMedia. Bundled: Solid, Ever Smooth, Ever Gloss, Ever Silk, Ever Bevel, Ever Brushed, Fine Dots, Fine Stripes and Blizzard's bars. |
| Secondary bar texture | Planned | Same split as the number font: a `utilityTexture` key for experience, reputation and meter bars. |
| Backdrop texture | Later | Surfaces are flat color by design; a texture option would need tiling and opacity rules for every panel. |
| Bar fill direction | Later | Per-frame, not suite-wide. Unit frames and nameplates would each need their own option and reversed text anchors. |
| Glow / highlight style | Later | Proc glows on action buttons are Blizzard's (or Masque's). A LibCustomGlow-style option fits EverBars once it is embedded and licensed. |

## Color overrides

| Idea | Status | Notes |
| --- | --- | --- |
| Unit reaction colors | Done | Appearance > Unit colors: Hostile, Unfriendly, Neutral and Friendly pickers in `EverCore/Colors.lua`, shared by unit frames, nameplates and tooltips. Players keep class colors; PvP flagging has no separate color. |
| Power type colors | Done | Mana, rage, energy, focus and runic power pickers in `EverCore/Colors.lua`. Fury does not exist on Forever and is left out. |
| Health color smoothing | Done | Unit frames and EverHeals offer a per-frame *Health gradient* health color; EverPlates adds a **Health gradient** toggle for NPC plates. One shared `UF.HealthGradient`/`UF.HealthPercent` pair reads health through `EC.SafeNumber`, so restricted health falls back to class or reaction colors. |
| Low health alert | Later | Flashing borders need a threshold per frame and must not run on secret values; most useful on the player frame only. |
| Item quality borders | Have | EverBags **Quality borders** and EverTips **Item quality border**. |

## Icon tuning

| Idea | Status | Notes |
| --- | --- | --- |
| Icon zoom | Have | Appearance > Icons > **Icon zoom** (0–20%, default 8%) for action, aura and bag icons through `EC.Media:CropIcon`. Overridable per module; Masque-skinned buttons keep Masque's crop. |
| Cooldown spiral opacity | Have | Appearance > Icons > **Cooldown sweep darkness** (0–100%, default 80%) through `EC.Media:StyleCooldown`; Blizzard's later swipe colors (loss of control) keep their hue. Not applied to Masque-skinned buttons. |
| Desaturate inactive slots | Have (partly) | EverBars **Desaturate long cooldowns**. Empty or unusable slots are a natural extension. |
| Gloss overlay | Not a fit | Gloss conflicts with the flat style. Users who want gloss get it through Masque skins (below). |

## Blizzard UI skinning

| Idea | Status | Notes |
| --- | --- | --- |
| Global reskin toggle | Not a fit (for now) | Reskinning every Blizzard panel is an ElvUI-sized project and the largest taint risk in the suite. Each panel changes between client patches. |
| Per-panel toggles (character, spellbook, map, bags, professions, group finder) | Later | If done, it should be a separate optional module (for example *EverSkins*) so the other modules stay small, with one panel at a time and a taint audit for each. EverBags already replaces the bags. |

## Masque integration

Masque is an optional dependency. EverSuit keeps its flat skin when Masque is
missing and hands button art to Masque when it is installed.

| Button set | Status | Notes |
| --- | --- | --- |
| Action bars | Have | EverBars registers the **EverSuit > Action Bars** group (`EB:GetMasqueGroup`). |
| Player buffs and debuffs | Planned | `AuraContainer` buttons are pooled and secure. Register each button in `initializeFrame` with its icon, count, duration and border regions; verify that Masque never calls protected methods on them. |
| Unit frame and nameplate auras | Planned | Shared `EverCore/Auras.lua` buttons; one group per module (**EverSuit > Unit Frame Auras**, **Nameplate Auras**). |
| Bag item buttons | Planned | EverBags item buttons are insecure and safe to register. |
| Masque status on the Appearance page | Planned | Show which groups Masque controls, so users know why EverSuit's border options have no effect there. |

## Media

EverCore bundles these and registers them through LibSharedMedia, so every
module (and other addons) can choose them:

- **Fonts** (SIL Open Font License, unmodified from Google Fonts): Inter
  (default), Lato, Fira Sans, PT Sans Narrow, Barlow Condensed, Titillium Web,
  Bebas Neue (capitals only) and Silkscreen (pixel). They cover Latin scripts.
- **Bar textures** (original, generated by `dev\tools\generate-textures.js`): Ever
  Smooth, Ever Gloss, Ever Silk, Ever Bevel and Ever Brushed, alongside Solid,
  Fine Dots and Fine Stripes. The `Ever` prefix avoids clashing with
  SharedMedia's own "Smooth" and "Gloss".

Media from other addons (SharedMedia packs, ElvUI, Details and others) is not
copied, because their licences do not clearly allow redistribution. It shows up
in EverSuit's lists automatically when those addons are installed. New bundled
media is added only when its licence allows redistribution; each font keeps its
licence file beside it, and the test runner fails if a bundled file or font
licence is missing.
