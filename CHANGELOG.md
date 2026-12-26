# Nem: UI Swap — Changelog

---

## v12.1.35 — December 26, 2026

- **Hex-Only AddOn List Icon:** Wired a new miniature hex-only AddOn List icon (`Media/addon-icon.tga`) in both Retail and WoW Forever TOCs while keeping existing logo and border assets intact.
- **Slash-Help Locale Parity & Coverage Guard:** Added 3 missing slash-help locale keys across all 11 locales (`enUS` + 10 locales) and expanded runtime `L[]` locale-key drift test coverage.
- **Patch 12.2 Edit Mode Readiness:** Added Patch 12.2 Edit Mode `BossFrameContainer` (`3.8`) generator mapping and combat-lockdown `SetLayoutData` test coverage as forward-compatibility preparation while keeping live 12.1.7 layouts intact.

## v12.1.34 — December 25, 2026

- **Addon Manager Checkbox Anchor Fix:** Fixed the `Nem: Addon Manager` (`/nemaddons`) `Load out of date AddOns` checkbox overlapping the `Not in set` filter tab when the Categories panel is open across all 11 locales by re-anchoring it cleanly onto the bottom stats row.
- **Unobstructed Live HUD Preview Stage:** Moved the `NemFramework` Live HUD Preview alert-name pill into the top header strip, keeping the 62px calibration stage unobstructed.
- **Pooled Shared Diagnostics:** Pooled `NemDiagnostics` log formatting and ring-buffer entries to eliminate diagnostic GC churn.

## v12.1.33 — December 25, 2026

- **Modularized Core, Installer & Runtime Subsystems:** Extracted `NemRuntime.lua`, `NemUIChrome.lua` (delegating directly to `NemFramework`), `EditModeStore`, `BackupStore`, `PackCatalog`, and dedicated engine, overlay, and options UI modules for cleaner separation of concerns.
- **Combat & Decode Guard Hardening:** Hardened combat-lockdown and profile-decode safety guards across installer and swap workflows, fixed the UI Setup update badge, and clarified rollback labels.
- **Shared Diagnostics v4 Rev 4 & WoW Forever Gate:** Upgraded shared `NemDiagnostics.lua` to v4 rev 4 in lockstep across the Nem suite and refreshed the WoW Forever client gate.

## v12.1.32 — December 24, 2026

- **Unloaded-Addon Backup Preservation Across Multi-Pass Restores:** Restoring a backup now keeps entries intact for out-of-date, missing, load-on-demand, and character-scoped addons that are not currently loaded, so multi-pass Restores can complete cleanly once those addons are enabled and loaded.
- **Per-Character Addon State & User-Edited Set Preservation:** Failed swaps and `/nemui undo` now preserve per-character addon enable states instead of overwriting them globally, and both Restore and Setup reinstalls now preserve user-edited `NemPvE` and `NemPvP` addon sets and existing profile keys.
- **`MiniAuras` Swap Fidelity:** Swapping `MiniAuras` profiles now preserves `DisableNumbers` and unknown user-configured keys instead of resetting them on each mode switch.
- **Swap, Edit Mode & Role Reliability Fixes:** Hardened staged swap cancellation (reverting cleanly out of combat and preserving undo in combat), updated mode tracking and incomplete-swap reporting when post-reload targets fail, fixed Edit Mode account-before-character layout ordering and active-layout remapping, guarded nil character keys with a session-only fallback, preserved healer role memory when the current role is unknown, and cleared staged swaps and active mode on Restore.
- **Performance & 11-Locale Status Updates:** Cached addon installation checks and Addon Manager status lookups, skipped no-op CVar, Edit Mode, and unchanged or hidden Masque refreshes, and updated incomplete-swap and not-loaded-restore status messages across all 11 supported WoW locales.

## v12.1.31 — December 23, 2026

- **Combat-Transition Performance & GC Reduction:** Eliminated per-combat-transition table and closure allocations on `PLAYER_REGEN_ENABLED` / `PLAYER_REGEN_DISABLED` across `NemUISwap`, `NemMasqueClassColor`, and `NemUISetupUI` by reusing scratch buffers and swap queues, unregistering the Setup combat-regen listener when idle, and skipping hidden Masque panel refreshes.
- **Shared Diagnostics Format & Secret-Value Hardening:** Upgraded shared `NemDiagnostics.lua` (rev 3) to safely coerce non-string and non-number `FormatLog` arguments in Lua 5.1 and guard `canaccessvalue` on format strings and `SafeText` output so restricted combat values cannot raise Lua errors.
- **Refreshed V4A Addon Logo & Minimap Icons:** Updated `Media/logo.tga` to the V4A recolored emblem, pointed both Retail and WoW Forever TOC `IconTexture` metadata to `Media\logo`, and updated the minimap icons (`minimap-atlas.tga`, `minimap-neutral.tga`, `minimap-pve.tga`, `minimap-pvp.tga`) to the V4A Option 2 set.
- **Standardized License & Third-Party Credits:** Moved third-party credits (`SimpleAddonManager`) out of `LICENSE` into `THIRD_PARTY_NOTICES.txt` and normalized the shared `NemFramework.lua` media fallback path.

## v12.1.30 — December 22, 2026

- **Removed `CooldownManagerProfiles` from the Pack & Shipped Addon Sets:** Dropped `CooldownManagerProfiles` from the bundled NemUI profile pack, Setup catalog, and default `NemPvE` / `NemPvP` addon sets. Blizzard's native Cooldown Manager layout import remains supported.
- **Retired Addon Backup Safeguard on Restore:** Added retired-variable tracking for `CooldownManagerProfilesDB` so players restoring a backup created on an earlier version keep their backup intact if `CooldownManagerProfiles` is disabled (with disabled-addon warnings and backup summary counts preserved) and have their restored settings queued for logout rewrite when it is loaded.

## v12.1.29 — December 20, 2026

- **Aspect-Fit UI Scaling for 16:10 & Narrow Displays:** Added automatic aspect-ratio-aware `uiScale` fitting (floored at Blizzard's native `0.65` CVar minimum) so `16:10` laptops (`1920x1200`, `2560x1600`) and `3:2` displays keep full-width `Chattynator`, centered Action Bars 1–3, `DamageMeter`, and `Focus`/`Party` frames completely clear of overlap (`0.72` in PvP on `16:10`), while leaving `16:9` (`1080p`, `1440p`, `4K`), `21:9`, and `32:9` displays unchanged (`0.80` / `0.65`). Includes an opt-out toggle in Settings, docked/undocked laptop reconciliation on login (respecting manual user scale overrides and deferring out of combat), and accurate Swaps health-dot and pre-swap delta reporting.
- **Four Pixel-Identical Cross-Aspect Anchor Rebases:** Rebased `Chattynator` to `BOTTOMLEFT`, `NemPvE` `MultiBarLeft` to `BOTTOMLEFT` (eliminating `16:10` Chat and Party collisions at native `0.65`), `MiniAuras` `AllyKickTracker` to `TOPLEFT`, and `EnhanceQoL` `TERTIARY` bar to `CENTER` — zero pixel movement on `16:9`, with safe exact-match one-time migrations for existing installs that preserve user-moved frames.
- **Narrow-Canvas `Chattynator` Safety Fallback:** Added a narrow-canvas fallback (clamping chat width and compacting tab padding/spacing so `outside_left` tabs never overhang bars) for `4:3` displays or when aspect-fit scaling is opted out, persisted cleanly for verification across monitor changes.

## v12.1.28 — December 20, 2026

### TalentLoadoutsEx Snapshot & Unified Update Notifications

- **Bundled 262-loadout TalentLoadoutsEx snapshot across all 40 Retail specs.** Added curated meta talent loadouts with explicit Setup import modes (**Additive**, **Overwrite**, and **Opt Out**) and Level-1 fresh-install safety hardening.
- **Unified optional login update toast.** Added per-addon profile content hashing (`profileVersions`) with an optional login update notification that opens `/nemsetup` pre-scoped to changed profiles in one click, never silently overwriting your setup on login.

### Cross-Resolution Edit Mode Rebasing & 12.1.7 Refresh

- **Rigid-group Edit Mode anchor rebasing and 12.1.7 layout refresh.** Refreshed bundled Retail Edit Mode layouts to the 59-system 12.1.7 cache and rebased anchors into rigid groups so Action Bars 1–3, Stance Bar, and CastBar stay flush across 16:10 laptops, 16:9, 21:9, and 32:9 monitors, with a re-centered PvE CastBar and edge-anchored side and corner frames.
- **Safe layout validation, NPE tracking, and one-time migration.** Added Edit Mode parse validation, NPE-safe event-confirmed active layout tracking, and a safe one-time out-of-combat migration (also available via `/nemui migrate-editmode`) that updates untouched legacy anchors while preserving your own edits.

### Fresh-Install Dependencies, APR, Myslot & 3-Group CVars

- **Restored `Syndicator` and transitive dependency protection.** Restored `Syndicator` alongside `Baganator` in both `NemPvE` and `NemPvP` addon sets and added transitive required and companion dependency protection across Setup and the Addon Manager.
- **`Azeroth Pilot Reloaded` (`APR`) profile import.** Added `APR` AceDB profile import to both `NemPvE` and `NemPvP` while excluding personal quest and route progress.
- **Opt-in `Myslot` class-filtered keybind & macro presets.** Bundled all 80 PII-free class-filtered `Myslot` presets as an opt-in Retail Setup import with an **Open `/myslot`** helper button.
- **Three-group Step 3 CVar presets.** Split Step 3 CVars into three independently backed-up groups: **UI & Gameplay** (including `autoLootDefault` and always-show action bars), opt-in **Hardware-Agnostic Graphics Quality Preset**, and opt-in **Sound Volume Preset**.

## v12.1.27 — December 20, 2026

### Swap Experience, Toasts & Undo

- **Machined Nem Hex mode-signature swap toast.** Replaced the swap toast with a machined Nem Hex mode-signature toast and added a **Preview Toast** button in options.
- **Pre-swap live delta tooltip and multi-swap undo.** Hovering swap controls now displays a live pre-swap delta tooltip showing what will change, and `/nemui undo` supports undoing across multiple recent swaps.
- **Live Swaps target validation and pickers.** Added live target validation dots and interactive profile pickers directly on the Swaps tab.
- **Dual-candidate Edit Mode layout parser.** Upgraded Edit Mode layout parsing with dual-candidate compatibility ready for upcoming patch transitions.

### UI Setup, Addon Manager & Masque

- **Expanded Use My Own Setup detection.** Added automatic detection for `MiniAuras`, `EnhanceQoL`, `Chattynator`, `Baganator`, `Platynator`, and existing Addon Sets during setup.
- **Addon Manager filtering and multi-set assignment.** Added a **"Not in Active Set"** filter and multi-set right-click assignment in `/nemaddons`.
- **Select Updates Only pack badge.** Added a **"Select Updates Only"** badge in Setup to quickly target changed profiles.
- **Masque color swatch, Apply Now, and full localization.** Added a live Masque border color swatch, an **"Apply Now"** action, and all 19 Masque UI translations across all 10 supported non-English languages.
- **Tactile chrome motion and header polish.** Updated shared `NemFramework` tactile chrome motion, added a built-in bounded DEFLATE profile decoder, and modernized 13 panel header sites.

### Combat Safety, Secret-Value & WoW Forever Hardening

- **Combat deferral and third-party-safe GameMenuFrame handling.** Deferred pending swaps safely out of combat (`ApplyPending`), hardened `GameMenuFrame` unwrapping for third-party compatibility, scoped specialization events to the player unit, skipped Step 1 auto-open when already configured, and hardened WoW Forever blank-realm character identity and `"nus"` diagnostic logging.

## v12.1.26 — December 19, 2026

### Shared Diagnostics Hardening

- **Secret-value and WoW Forever identity safety.** Hardened shared `NemDiagnostics.lua` character, realm, combat, group, and specialization reads against secret or inaccessible values during combat and added support for WoW Forever regional two-name characters.
- **Player-scoped specialization logging.** Scoped `PLAYER_SPECIALIZATION_CHANGED` registration to the player unit so nearby party and raid spec changes no longer clutter diagnostic logs.
- **Mixed-version upgrade guard.** Added an in-place singleton revision upgrade path so newer Nem addons cleanly upgrade over an older shared diagnostics instance loaded earlier in the session without duplicating event hooks.

## v12.1.25 — December 18, 2026

### Masque Class-Colored Borders & Retail Profile Refresh

- **Automatic class-colored Masque borders.** Added skin-agnostic class-colored Masque borders (`NemMasqueClassColor.lua`) with a **Settings → Masque Borders** card and `/nemui masque [on|off|reset|apply|status]` commands. Enabled automatically out of the box when installing NemUI's Masque profile (with full pre-install account and character backup and restore support), while keeping standalone non-installer setups opt-in.
- **Refreshed Retail UI settings snapshot (`2026-12-18`, 37 `Data/` files).** Added dual Masque `NemPvE` and `NemPvP` profiles and wired `MasqueDB` as a PvE/PvP swap target in `NemUISwap`.
- **Updated Core suggested addons catalog.** Added `Masque: Serenity` (`Masque_Serenity`), `Masque Blizzard Bars` (`MasqueBlizzBars`), and `Masque Skinner: Blizz Buffs` (`BlizzBuffsFacade`), and removed uninstalled `WeeklyKnowledge`.

## v12.1.24 — December 14, 2026

### Localization — Complete 10-Language Translation Pass

- **Complete 10-language UI translations and English string parity.** Translated the full `/nemui` options panel, Addon Manager (`/nemaddons`), UI Setup wizard (`/nemsetup`), swap target controls, Healer spec override tooltips, WowUp import/export controls, and Cooldown Manager status notices across all 10 supported non-English languages (German, Spanish EU/MX, French, Italian, Korean, Portuguese, Russian, Simplified Chinese, and Traditional Chinese).

## v12.1.23 — December 13, 2026

### UI & Visual Polish

- **Updated NemFramework V4 emblem collar and V4A addon icons.** Updated the header emblem collar (`Media/emblem-frame.tga`) to the V4 flat-top 6-bar segmented hex design and refreshed the per-addon emblem mark (`Media/emblem-mark.tga`) and unified Nem Orange V4A addon logo (`Media/logo.tga`).
- **Crisper small-icon rendering.** Enabled trilinear filtering with pixel-snap guards on emblem and logo textures, including Addon Manager and UI Setup emblem icons.
- **Preserved full V4A logo colors.** Removed vertex tinting on `Media/logo.tga` fallback slots and removed status vertex-tint overrides in swap and verify toasts so full V4A colors remain intact while border and text indicate mode.

## v12.1.22 — December 13, 2026

### Hardening & 12.2 Compatibility

- **Safer Cooldown Manager apply and restore.** `C_CooldownViewer.SetLayoutData` calls now check combat lockdown, `C_CooldownViewer.IsCooldownViewerAvailable()`, and plain-string layout data, always pass a single argument so Patch 12.2's `autoReload` stays off, surface a non-fatal notice if apply fails, and preserve your Cooldown Manager backup if restore fails. `BackupCharacter` also skips non-Rogue characters and unreadable layout strings.
- **Dynamic Edit Mode preset offset and guarded layout reads.** `NemUISwap.lua` now reads `Enum.EditModePresetLayoutsMeta.NumValues` at call time instead of caching it at file load, wraps `C_EditMode.GetLayouts()` in `pcall`, and guards `CaptureEditMode` against secret or non-numeric active layout indices.
- **Cleaned stale dropped addons from bundled Retail addon sets.** Removed `PanzaUI`, `SharedMedia_MyMedia`, `TradeSkillMaster`, `ArenaCoach`, `ClassCodex`, `ArchonTooltip`, `!ArchonLogger`, `Syndicator`, and `MiniCC` from the shipped `NemPvE`/`NemPvP` addon sets and generator exports, and fixed the `EnchancedQOL` label typo.
- **Input size limit for Addon Set imports.** `NemAddonSetCodec.Decode` now refuses strings larger than 1 MB to prevent client freezes from oversized pastes.
- **Safer EnhanceQoL GUID handling and Addon Manager category disable.** `W.eqol` now guards against missing or secret player GUIDs during write and verification, and disabling a category in `Nem: Addon Manager` now skips user-locked addons instead of removing them from the active set.

## v12.1.21 — December 11, 2026

### Custom Borders & Visual Polish

- **Original `Nem: Border` texture bundled in-addon.** `Nem: UI Swap` now ships its own chamfered obsidian border texture registered with `LibSharedMedia-3.0` as `Nem: Border` and applied across unit, boss, party/raid, resource, and damage meter frames. `PanzaUI` and `SharedMedia_MyMedia` are no longer required for custom frame borders.
- **HD frameless Nem Hex minimap button.** Replaced the ringed minimap icon with frameless multi-resolution hexagonal icons (Cyan Keystone for PvE, Ember Orange Blades for PvP, Gunmetal Chevron when neutral) using trilinear filtering and automatic resolution scaling across UI scales, plus a compact two-column minimap tooltip.
- **Refined Party Frame border sizing and clearance.** Updated bundled `NemPvE` party frames with matching border thickness, wider frame spacing, and adjusted vertical clearance above interrupt trackers.

### Setup Wizard, Addon Manager & WowUp Import

- **One-click WowUp-CF missing-addon import on Step 2.** When recommended addons are missing, Step 2 (**Profiles**) now displays a **Copy WowUp Import** button that generates a ready-to-paste WowUp-CF JSON import string so you can install all missing addons at once.
- **Direct CurseForge links and dual-field copy dialog.** Replaced all remaining CurseForge search URLs with direct project pages and upgraded the download dialog with separate copyable **Addon Name** and **Download URL** fields with `Tab` switching.
- **Load out-of-date AddOns toggle and cleaner detection.** Added a **Load out of date AddOns** checkbox directly to the `Nem: Addon Manager` filter bar, and updated Setup detection so out-of-date addons display a clear warning instead of looping reloads.
- **Dynamic Setup prompt and taller Step 3 Rogue card.** Closing Setup with `X` before completion no longer suppresses the setup prompt on `/reload`, and the Rogue Cooldown Manager card on Step 3 now matches the height of the top cards.

### Profile Recapture & Addon Catalog Cleanup

- **Updated Retail profile snapshot and trimmed addon list.** Refreshed bundled Retail profiles from live `12.1.7`, removed discontinued or non-CurseForge entries (`PanzaUI`, `TradeSkillMaster`, `ArenaCoach`, `ClassCodex`, `ArchonTooltip`, `!ArchonLogger`, `Syndicator`, and duplicate `MiniCC`), promoted `SharedMedia` to Core and `TalentLoadoutsEx` to Optional, and normalized legacy `Prototype.ttf` font paths to the bundled font.

## v12.1.20 — December 5, 2026

### Patch 12.2 PTR Compatibility

- **Updated interface support for Patch 12.2.** Added interface `120200` alongside current Retail interfaces so the addon loads cleanly on the Patch 12.2 PTR and at launch without out-of-date warnings.

## v12.1.19 — December 1, 2026

### Edit Mode — Retail 12.1.7 Layout Detection Fix

- **Custom Edit Mode layouts are detected and restored correctly on Retail 12.1.7.** Retail 12.1.7 added a Gamepad preset layout, which moved custom layouts to start at index 4. Edit Mode layout backup and restore now read Blizzard's preset layout count from `Enum.EditModePresetLayoutsMeta.NumValues` instead of assuming a fixed number, so your custom layouts are found, backed up, and restored correctly.

## v12.1.18 — November 29, 2026

### Setup, Restore & Swapping — Safer Install, Backup & Rollback

- **Edit Mode backup protection and readiness gate on restore.** Restoring your original UI now keeps your Edit Mode backup intact if Edit Mode layouts are not ready yet or if Blizzard rejects `SaveLayouts`. During install, Edit Mode layouts are written before saved variables, `SaveLayouts` is guarded, a refusal cleans up backups from that failed attempt, and install errors are caught cleanly.
- **Accurate Edit Mode slot check and layout type preservation.** The Edit Mode room check now counts Account layouts only, and backup and restore preserve each layout's `layoutType`.
- **Safer swaps with unloaded addon handling and rollback.** Unloaded AceDB, MiniAuras, and multi-part global targets now soft-skip instead of breaking a swap. If a swap fails mid-run, immediate writes are rolled back and any changes that could not be undone are reported.
- **Reliable resume, reinstall, and post-reload verification.** Resuming an interrupted install keeps pending install state until installation succeeds, re-installing merges pack targets into your `NemUI` profile instead of overwriting your customizations, and post-reload verify state now clears inside `ns.Verify` only when verification runs or errors.

### WoW Forever & Character Keys — Alt Verification & Regional Names

- **Fixed "This character only" verification on WoW Forever.** Alt verification for `characterOnly` profiles on WoW Forever now ignores the shared profile instead of reporting false matches.
- **Regional character names and consistent profile keys.** Added regional `{{CHAR_DASH}}` placeholder resolution (`First-Surname`) on WoW Forever realms and aligned `CharKey` to delegate through `DashKey` so character keys never emit a blank or secret realm.

### UI & Stability — Non-Latin Font Fallback & Engine Headroom

- **Consistent non-Latin glyph fallback across windows.** Cards, rows, `/nemsetup`, and `/nemaddons` now route font styling through `UI.ApplyFont` (`FontFamily`) for clean non-Latin glyph fallback, alongside a `NemFramework` fix that detaches stale `FontString` instances from their `FontFamily` before re-attaching.
- **Improved Lua 5.1 stability headroom.** Reduced main-chunk local and `BuildOptionsPanel` upvalue counts in `NemUISwap.lua` to keep comfortable headroom under Lua 5.1 limits.

### Retail & WoW Forever — Refreshed UI Snapshots

- **Updated Retail and WoW Forever UI packs.** Refreshed bundled Retail and WoW Forever addon profiles, macros, and settings snapshots for new installs through `/nemsetup`.

## v12.1.17 — November 28, 2026

### Options Panel — Language Dropdown Font Fix

- **Readable non-Latin language names.** Russian, Korean, Simplified Chinese, and Traditional Chinese now show their real names instead of blank boxes in the Language dropdown menu and on the closed dropdown button, while keeping the Latin UI font unchanged for all other labels.

### WoW Forever — Updated BetterBlizzFrames & Addon Snapshot

Refreshed the WoW Forever UI setup snapshot for new installs through `/nemsetup`.

- **Player unit frame class color.** BetterBlizzFrames now colors your player health bar by class instead of keeping it green.
- **Updated Forever addon profiles.** Captured current WoW Forever settings across bundled addons, including Nem: DPS Alerts.

## v12.1.16 — November 28, 2026

### Options, Setup & Addon Manager — NemFramework v3.7 Visual Polish

All three windows (`/nemui`, `/nemsetup`, and `/nemaddons`) have been updated to NemFramework v3.7 with clearer contrast, pure class-colored ambient lighting, and cleaner window handling.

- **Clearer slate depth & faceted artwork.** Lifted the dark-slate surface contrast so cards, borders, and recessed input fields stay crisp without crushing to black, added pure class-colored bay lighting with subtle window watermarks, and refreshed the header emblems and status indicators with sharper faceted artwork.
- **Cleaner modal transitions.** Opening `/nemsetup` or `/nemaddons` from `/nemui` now dims the background cleanly behind a solid modal window, hides `/nemui` while the child window is open, and restores it smoothly when you close or exit.
- **`/nemaddons` clarity & counter fix.** Fixed the footer's `Locked` counter so it always matches the exact number of rows shown on the `Locked` tab (including built-in protected addons), sharpened unchecked checkbox borders, and kept cards solid above the background canvas.
- **`/nemui` & `/nemsetup` polish.** Kept the active-mode button muted when hovering away so the opposite mode remains the clear primary action, clarified the Import/Export prompt in `/nemui`, removed redundant header text on the `/nemsetup` welcome screen, and tightened spacing on the welcome card and warning banner.

### WoW Forever — Setup Lockout & Two-Name Character Profiles Fixed

Fixed setup and per-character profile handling on WoW Forever 1.60.1 so characters on blank-realm servers with regional two-part names install and save cleanly.

- **Welcome screen no longer locks out.** `/nemsetup` no longer refuses to start with "Character name is not readable yet" on WoW Forever realms that report an empty realm name.
- **Reliable two-name character profiles.** Characters with first-and-last names now save and match their own swap and addon profiles by full name instead of colliding under a blank realm suffix.
- **Automatic profile carry-over.** Existing WoW Forever character profiles from earlier releases migrate automatically on login so your saved swap setup stays intact.

## v12.1.15 — November 27, 2026

### Options, Setup & Addon Manager — NemFramework v3.5 Machined Lit Slate

- **Machined Lit Slate visual system across `/nemui`, `/nemsetup`, and `/nemaddons`.** Upgraded the bundled `NemFramework` to v3.5 with 4-tier cool-slate elevation, a 9-slice outer drop shadow, custom flat glyph kit, recessed hex emblem seat with full-width milled header seam, anodized brushed chrome grain, top-lit chamfered plates, and shadowed input wells.
- **Additive class light pipes & sparse-tab finish.** Replaced khaki/moss tinted fills with crisp additive class-color light pipes, added a subtle 4% bottom-right hex lattice on sparse tabs, and fixed active sidebar tab visibility.
- **`/nemui` polish.** Made the header mode pill width dynamic to prevent right-border overflow, added a flat search glyph in the `Swaps` filter box, and upgraded the `Guide` tab with dynamic item spacing and top/bottom scroll fades.
- **`/nemsetup` layout & modal polish.** Switched step choices to circular radio rings, aligned Step 2 profile columns, compacted the Step 3 card, anchored the Step 4 option, and dimmed the modal scrim cleanly below the header so the title and close button stay bright alongside a persistent bottom-left `Exit` button.
- **`/nemaddons` layout & streamlined filter bar.** Added a flat recessed search box, stripped third-party color codes for clean white addon names, tightened category gap and CPU column divider spacing, highlighted the active `Categories` selection, and streamlined the filter bar to 4 tabs (`All`, `Enabled`, `Disabled`, `Locked`).

## v12.1.14 — November 26, 2026

### Options Panel — NemFramework v2 & Floating Dark-Slate UI

- **Updated shared `NemFramework` to v2.** Synced the bundled `NemFramework.lua` module to match the byte-identical v2 release across the Nem addon suite.
- **Floating resizable `/nemui` window.** Upgraded `/nemui` to an `880 x 600` (resizable `760x480`–`1280x920`) dark-slate floating window with live class colors (`C_ClassColor`) and a Blizzard Settings launcher stub.
- **Healer override icon, live search, and sidebar quick toggle.** Added a custom 128x128 HD emerald `+` Healer role icon (`Media/healer-icon.tga`) with a class-tinted expanded override sub-row, a live `Swaps` search filter with tab count badge, and a `Minimap Button` sidebar quick toggle (removing the duplicate `Confirm Reload` toggle so it lives strictly in `Settings`).
- **Active footer mode dimming and lockout.** `Apply PvE (Active)` / `Apply PvP (Active)` buttons are now disabled when clean and show a muted `Re-apply ... (Active)` state after edits while the target mode stays bright primary.
- **Rewritten 6-card `Guide` tab.** Covers `UI Setup` vs. `Capture Current UI`, PvE/PvP switching, all 5 swap types (`Addon Set`, `Edit Mode Layout`, `Addon Profile`, `MiniAuras Profile`, `CVar`), Healer overrides, Profiles/Restore Backup, and slash commands.

## v12.1.13 — November 23, 2026

### Nem UI Setup — New Four-Step Setup

`/nemsetup` is now a short guided setup: Welcome, Profiles, Game Settings, and Review & Install,
with Back and Next buttons.

- **One profile list.** The separate PvE, PvP, and Bonus tabs are gone. Every addon shows whether
  it is used in PvE, PvP, or both, and one colour code tells you its state: red is not installed,
  green will be installed, orange is installed but turned off and will be turned on, blue is
  already set up.
- **Fewer profiles ticked by default.** Profiles are now grouped. "Nem UI profiles" are ticked:
  12 for PvE and 13 for PvP, close to what other popular UI packs ship. "Optional profiles" and
  "Nemreaper's personal setup" (OPie rings, Myslot bars, Macro Toolkit macros, Talent Tree Tweaks
  picks) start unticked, so you choose them on purpose. Profiles that only repeat an addon's own
  default settings are no longer offered.
- **Select All Except Personal.** The bulk button ticks every core and optional profile and leaves
  the personal setup alone. Select None clears everything.
- **A real review step.** Before anything is written you see exactly what will change, including
  which turned-off addons will be turned on. Install & Reload installs straight away, with no
  second confirmation.
- **Unticking a profile keeps the addon.** Skipping an addon's profile no longer removes that
  addon from your PvE and PvP addon sets. It still turns on with its own settings.

### Nem UI Setup — Use Your Own PvE and PvP Setup

The Welcome step has a second path for players who already have their own UI. It skips the Nem
UI entirely and turns your own addon profiles and Edit Mode layouts into swaps. You pick one
profile for PvE and one for PvP for each addon, and nothing in your addons is changed.

### Nem UI Setup — Install and Restore Fixes

- **Installs with turned-off addons now land.** If an addon in the pack was turned off, Setup
  turns it on, reloads once, and carries on installing by itself. Before, those profiles could be
  lost on the reload and the install reported failures.
- **Restore keeps your Edit Mode layouts.** "Restore my original settings" could delete your
  account-wide Edit Mode layouts. It now puts back the layouts you had, keeps the others, and
  returns you to the layout that was active.
- **New characters.** The first time an alt logs in after you install, a card offers to apply the
  Nem UI to that character. It no longer reports account-wide settings as failed.
- **First login.** Setup opens once on a fresh account and no longer closes itself the moment it
  appears or reopens after a Restore.
- **Rogue Cooldown Manager.** The Rogue Cooldown Manager layouts are only replaced when you tick
  "Replaces this character's Cooldown Manager layouts". Your own layouts are backed up first and
  come back with Restore.
- **Accounts with no custom layouts.** Setup no longer stalls waiting for Edit Mode when an
  account has no custom layouts yet.

### Nem UI Setup — Refreshed Retail Profiles

`/nemsetup` on retail now installs the Nem UI as it stood on November 22, 2026.

### Swapping — Faster and Quieter

- **One-click reloads.** Swapping from the minimap button, a key binding, or a slash command
  reloads straight away instead of asking first. If you prefer the confirmation, turn on "Confirm
  before reloading" in Settings.
- **Key bindings.** Game Menu > Options > Keybindings > AddOns > Nem: UI Swap now has bindings to
  toggle PvE / PvP, swap to PvE, swap to PvP, open the Addon Manager, and open the options.
- **Same clicks everywhere.** Left-click swaps, right-click opens the options, and Shift-click
  opens the Addon Manager on every Nem: UI Swap button.
- **Quieter chat.** Login and swap messages are trimmed to what you need to know.
- **Capture your current UI.** You can save the UI you are using right now as your PvE or PvP
  setup, and the confirmation tells you when that will turn off addons outside the set.

### Options — Reorganised Tabs

The options panel now has Swaps, Add Swap, Profiles, Settings, and Guide tabs. Every swap sits in
the Swaps tab with a labelled column header for each section. Swap profiles are shared across the
account, so a new character starts with your swaps already in place, and you can create, copy,
export, and import them in the Profiles tab.

## v12.1.12 — November 19, 2026

### Nem UI Setup — Refreshed Retail Profiles

`/nemsetup` on retail now installs the Nem UI as it stood on November 19, 2026, four days newer
than the v12.1.10 snapshot.

- **Updated addon profiles.** 14 of the 53 addon profiles carry newer settings. The largest changes
  are in BattleGroundEnemiesFixed, BetterBlizzFrames, and Platynator, which were captured after
  their latest updates, so the settings those updates added are included.
- **PvP Edit Mode layout.** The NemPvP layout matches the current one, with one setting changed
  since the last snapshot. The NemPvE layout is unchanged.
- **Rogue Cooldown Manager layout.** Rogues get the layout as it stands on November 19.
- **PvE addon set.** The NemPvE set lists five more addons: BigWigs_TheUnbindingOfKithix, CraftSim,
  EasyExperienceBar, EnhanceQoLCooldownPulse, and EnhanceQoLItems.
- **Friendly nameplates.** Setup turns on class colors for friendly player names again, matching
  the current Nem UI.

The WoW Forever setup is unchanged in this release.

## v12.1.11 — November 18, 2026

### Compatibility — Ready for Patch 12.1.7

Nem: UI Swap is now marked compatible with WoW patch 12.1.7, so it will not show as out of date
when the patch arrives. Nothing the swap or Setup relies on is in the list of addon changes
Blizzard has published for 12.1.7. It has not been tested in game on 12.1.7 yet, because the patch
is not live. Nothing changes on 12.1.5 or on WoW Forever.

## v12.1.10 — November 15, 2026

### Nem UI Setup — Refreshed Retail Profiles

`/nemsetup` on retail now installs the Nem UI as it stood at midday on November 15, 2026. That is
a few hours newer than the v12.1.9 snapshot and includes that morning's addon updates.

- **Updated addon profiles.** 10 of the 53 addon profiles carry newer settings. The largest changes
  are in EnhanceQoL and Platynator, which were captured after their latest updates, so the
  settings those updates added are included.
- **Rogue Cooldown Manager layout.** Rogues get the layout as it was rebuilt on November 15.
- **Cooldown Manager Centered.** Four more spells and items are hidden from the tracker.
- **Friendly nameplates.** Setup no longer changes whether friendly player names use class colors.
  Your current choice stays as it is.

The WoW Forever setup is unchanged in this release.

## v12.1.9 — November 15, 2026

### Nem UI Setup — Refreshed Retail Profiles

`/nemsetup` on retail now installs the Nem UI as it stands on November 15, 2026. The previous
snapshot was taken on October 14.

- **Updated addon profiles.** 23 of the 53 addon profiles carry newer settings. The largest changes
  are in EnhanceQoL, BetterBlizzFrames, BetterBlizzPlates, Platynator, Chattynator, and
  CooldownManagerCentered.
- **PvP addon set.** The NemPvP set now also turns on EnhanceQoL Items, EnhanceQoL Cooldown Pulse,
  PVPHUB, and SilentShuffle, along with the Ace3 and CallbackHandler libraries they need.
- **Nameplates.** Nameplates are slightly smaller, the selected target's plate grows less, and
  plates that are far away or behind something stay easier to see. Friendly player names use class
  colors.
- **Rogue Cooldown Manager layout.** Rogues get the current layout.
- **Beast Mastery Hunter PvE bindings.** The Myslot export for Beast Mastery Hunter PvE is updated.
- **MiniAuras swap option.** On a new character it is listed third and is named MiniAuras.

The WoW Forever setup is unchanged in this release.

## v12.1.8 — November 12, 2026

### New: Nem UI Setup — Install the Whole UI From One Window

Type `/nemsetup` (or `/nemuiinstaller`, `/nemswap setup`, the **UI Setup** button in `/nemui`, or
the minimap menu) to open the new Nem UI Setup window. It installs the Nem PvE and PvP profiles
for the addons you choose, so a fresh account can be set up without importing each addon by hand.

- **Four tabs.** Setup, PvE Setup, PvP Setup, and Bonus Addons.
- **Status at a glance.** Each addon shows gray when it is not installed, red when it is installed
  but not set up, and green when its profile is applied.
- **Pick what you want.** Tick the profiles to install and press **Install Profiles**. Addons you
  do not have are skipped and never block the install.
- **Download links.** Addons you are missing are listed with a link you can copy.
- **Opens on its own the first time.** A new account or a new character sees the window at login.
- **Checked after the reload.** The addon confirms the settings landed and tells you if one did not.
- **Your own addons stay on.** Addons outside the Nem UI that you already use are kept enabled in
  both the PvE and PvP sets.

### New: WoW Forever Support

Nem: UI Swap now loads on WoW Forever. It carries a second, separate setup snapshot taken from a
Forever character, so `/nemsetup` on Forever installs the Forever PvE and PvP UI and not the retail
one. The retail setup is unchanged.

If a Forever client cannot read one of the Edit Mode layouts, that layout is skipped with a chat
message and everything else still installs.

### Setup and Swap — Fixes

- **All standard swap options from the start.** New characters begin with the eight standard
  PvE/PvP swap options already listed: addon set, Chattynator, EnhanceQoL, MiniAuras, Edit Mode
  layout, UI scale, friendly nameplates, and damage meter.
- **Simpler `/nemui` footer.** It now has four buttons: Apply PvE, Apply PvP, UI Setup, and Addon
  Manager.
- **UI Setup button opens on the first click.** It used to need two.
- **No false install warning.** An addon that updates its own settings right after install, such
  as Platynator, is no longer reported as a failed install.
- **All five action bars are enabled** by the install.
- **MinimapButtonButton, VendorFilter, and WorldQuestTracker** profiles now stick after install.

## v12.1.7 — October 13, 2026

### Patch 12.1.5 Compatibility

Updated for World of Warcraft 12.1.5. The addon is no longer flagged as out-of-date and is enabled by default again after the patch — no feature changes in this release.

## v12.1.6 — September 12, 2026

### Options Panel — Display Refresh

Option checkboxes now refresh correctly when saved settings change. The addon
icon has also been updated.

### Find Addon Discovers More Profile Addons

The **Find addon** picker on the Swap Option tab no longer requires an AceDB-shaped saved
variable. It now lists AceDB addons (including ones that have not written a profile yet),
MiniAuras as its own swap type, other profile formats under *Other profile addons* with a
best-guess path and a note to test the swap, and installed addons that are not currently
loaded instead of omitting them. Each entry shows `Title (SavedVariableGlobal)` rather than
a bare global name.

### AceDB Profiles Switch Through the Addon's Own Profile System

Most profile addons use AceDB-3.0. Nem: UI Swap now finds those databases from the library
itself, lists the addon's real profile names, and asks the library to switch. A profile name
the addon does not already have is refused instead of silently creating a blank profile.

Saved targets that already point at a `profileKeys` path are left as they are. At swap time,
AceDB-owned databases go through the library; others still use the path write that already
worked. EnhanceQoL uses the same key name without the library, so the check is made when you
swap rather than by looking at the path.

### Split Profile Pointers Are Filled In

Baganator, Chattynator, and Platynator keep the profile list in one saved variable and the
active name in another. The picker now fills that path in instead of reporting that no
active-profile key was found.

### MiniCC Is Now MiniAuras

MiniCC was rebranded to MiniAuras, and the old addon is only a settings bridge, so a MiniCC
swap wrote a database nothing reads any more.

- Saved MiniCC targets migrate to MiniAuras on load, keeping their PvE/PvP values, healer
  override, enabled state, and custom label. A label still set to "MiniCC" is renamed.
- A hand-typed `MiniAurasDB.ActiveProfile` path migrates the same way, and writing that path
  directly is refused. MiniAuras keeps live settings at the top of its database and only
  copies them into a named profile on switch, so moving the pointer alone overwrites the
  destination profile on the next save.
- Zoom, countdown colour-by-time, and countdown colours now swap; the retired native-order
  flag no longer does.

MiniAuras has its own per-spec AutoSwitch. A rule there can override a UI Swap on login or
spec change.

### Safer Saved-Variable Paths

A path that starts with, ends with, or contains a doubled dot is refused instead of writing
a junk field into another addon's saved variables. If the picker cannot find the
active-profile key, it leaves the box empty and says so.

## v12.1.5 — August 21, 2026

### New: Built-In Addon Manager

Nem: UI Swap no longer requires SimpleAddonManager or an external manager to swap your addons. It now includes a full standalone addon manager. **Press Escape and click AddOns** to open it in place of Blizzard's list, type `/nemaddons` (or `/nemset`), or click the Addon Manager button in the options panel.

Blizzard's default addon list remains intact; untick **Escape menu AddOns button** in settings if you prefer Blizzard's original menu binding.

Addon sets are account-wide and pair directly with your PvE and PvP configurations:

- **Build and manage sets.** Tick addons to include them in the active set and enable them immediately. Use **Load Set** to match an existing set exactly, or **Snapshot** to capture your currently running addons.
- **Lock addons.** Locked addons remain enabled across every set and mode.
- **Search and details.** Search by addon name, title, or author. Each row displays the addon icon, title, load-on-demand badge, and dependency status, with full details and author info in tooltips. Missing dependencies are flagged clearly by name.
- **Pending changes and safety.** A live count tracks pending toggle changes. **Save & Reload** commits your changes, while **Cancel** discards uncommitted toggles made during the session.
- **Full localization.** Every string, tooltip, and dialog in the Addon Manager is fully translated across all 11 supported languages.

### Categories

A sidebar organizes your addon list using custom categories alongside six automatic groups: **Enabled**, **Disabled**, **Active**, **Uncategorized**, **Locked**, and **Changing this session**.

- Select multiple categories to stack filters, or combine them with search to narrow long lists quickly.
- Right-click categories to rename, delete, or toggle all member addons on or off.
- Right-click any addon row to assign categories or toggle locks.
- Optional views in the header allow toggling Blizzard internal modules and addon-declared category groupings.

### SimpleAddonManager Import and Text Sharing

- **Automatic import.** On first login, existing SimpleAddonManager sets, categories, and locks import automatically without modifying SimpleAddonManager's saved variables. Existing swap targets pointing to SimpleAddonManager convert to native Addon Sets automatically.
- **Text import and export.** Export any set to a shareable string via the set menu, or import strings directly. The string format is fully compatible with SimpleAddonManager in both directions.

### Addon CPU Profiling

Monitor addon performance directly within the manager:

- **Per-addon CPU.** The right-hand column displays each active addon's share of CPU time, tinted to make expensive addons obvious at a glance.
- **Performance strip.** A summary bar across the top shows current, average, and peak addon CPU usage.
- Turn both on under the gear menu (WoW begins measuring following a reload).

### New: `/nemswap restore`

If a swap leaves your addons in an unintended configuration, type `/nemswap restore` to restore the pre-swap addon state and reload immediately.

---

## v12.1.4 — August 17, 2026

### New: Nem: UI Swap Now Speaks Your Language

The addon ships in eleven languages: English, German, Spanish (Spain and Latin America), French,
Italian, Korean, Portuguese (Brazil), Russian, and Chinese (Simplified and Traditional). This brings
it in line with Nem: Healer Alerts and Nem: Pet Alerts, which were already translated.

Everything is covered — the options panel, the chat messages a swap prints, the popups, the minimap
tooltip, the Common CVar presets and their descriptions, and the whole Guide tab. That is 158 strings
per language.

By default the addon follows your game client. To override it, open **General → Localization** and
pick a language from the dropdown; the UI reloads into it.

Your saved swap options are never touched by any of this. The three built-in ones (Edit Mode Layout,
UI Scale, Friendly Nameplates) are now shown in your language, but only on screen — a swap option you
named yourself keeps exactly the name you gave it, whatever language you switch to.

### Russian and Korean Ship Their Own Font

The addon's own font covers Latin letters only, so Russian and Korean previously rendered as rows of
empty boxes. Both now ship a font that covers their alphabet — DejaVu Sans for Russian, Nanum Gothic
for Korean. Chinese uses the game's own font, which already covers it; bundling a Chinese font would
have added many megabytes for a single language.

### One Less Tab

The options panel is down from six tabs to five. The old **General** tab held nothing but the language
dropdown, so **Settings** has been renamed **General**, moved to the front, and now carries
Localization at the bottom. The order is General, Addons, Swap Option, Profiles, Guide.

### Fixed

- A panel in a language that needs the game's own font stored the wrong value where the font belonged.
  This threw an error on Chinese and left the options panel half-built.
- Buttons now grow to fit their label instead of sitting at a fixed width, so longer translations no
  longer run past the button art.
- The bottom button row reached the version number in the corner in languages with longer labels. It
  is now centred on the space beside that label rather than on the panel, so every language keeps its
  full wording.
- Long labels on the Swap Option tab ran into the text boxes beside them.
- A swap value longer than its text box was shown scrolled to the end, hiding the start of the value.
- The Profiles tab description ran off the edge of the panel instead of wrapping.
- The Profiles tab's status line did not use the panel font, so it could show as boxes.

---

## v12.1.3 — August 16, 2026

### New: Diagnostics Log — See Exactly What a Swap Did

Nem: UI Swap now shares the diagnostics window the other Nem addons use. It records what a PvE/PvP
swap actually changed — every setting it touched, whether each one applied, and anything it had to
skip — and shows it in a window you can select and copy out of. A swap that "didn't work right"
becomes something you can report with the details attached instead of describing from memory.

A swap finishes with a reload, so the window keeps the previous session as well. The swap you just
ran is still there to read once the UI comes back.

- **`/nems`** — start recording.
- **`/neme`** — stop recording.
- **`/nemo`** — open the window.
- **`/nemm <note>`** — drop a labelled marker, so you can find a moment in the log.
- **`/nemc`** — clear the log.
- **`/nemdiag`** — the full command, with filtering and paging options.

`/nemswap diag` is the shortcut worth knowing. It writes your whole setup into the log — every
target, whether it is on, and its PvE, PvP, and Healer values — then opens the window ready to copy.
You do not have to run a swap first to have something worth sending.

Recording also starts on its own when you enter combat. If you would rather it only ever record when
you ask, `/nemdiag auto` turns that off.

If you run more than one Nem addon, they all write to this same window, so one copy-paste covers
everything that was happening at the time.

---

## v12.1.2 — August 9, 2026

### Minimap Button — Sits Correctly at Any Minimap Size

The minimap button now rides the outside of the minimap's rim, overlapping it just slightly, instead
of sitting at a fixed distance from the center. If your minimap is a different size than the default
— because of another addon, a different UI scale, or a square minimap — the button follows the edge
around instead of drifting inside the map or floating out in empty space.

---

## v12.1.1 — August 8, 2026

### Profiles — Reliable Import and Export

Profile import and export now work in a standalone install because the serializer libraries ship
with the addon. Versioned and legacy imports are validated, malformed, foreign, or oversized data
is rejected before it can replace settings, and corrupt saved targets are repaired safely.

### Swaps — Reliable Completion and Retry

PvE/PvP mode is recorded only after immediate and deferred targets finish successfully. Failed
swaps remain available for retry, while stale staged swaps are cancelled when settings or role
changes would mix transaction phases. Combat-delayed swaps now return to explicit reload
confirmation instead of looping or claiming success.

### Integrations and Options

MiniCC outgoing edits and live profile tables survive profile switches. CVar, UI-scale, and Edit
Mode failures are reported accurately, active-mode Apply remains available after edits, and CVar
presets stay attached to the setting that selected them. Target value editors now force a repaint
after row refreshes, so imported values remain visible in their boxes.

---

## v12.1.0 — July 30, 2026

### Updated for Patch 12.1

Nem: UI Swap now reports support for WoW **12.1**, so it won't show as out of date when the patch goes live. No action is needed on your end; your saved targets carry over untouched.

---

## v12.0.2 — July 18, 2026

### New: Healer Role Overrides

Give any swap target a separate value for when you're in a Healer spec. Check **Healer override** on any Addons or Settings row to reveal Healer-PvE and Healer-PvP fields — the Healer label is tinted your class color to stand out from the row above it. Switching Healer ↔ DPS/Tank specs prompts you to reload with the matching profile, but only if you've actually set up an override — no nagging otherwise.

### New: Profiles Tab — Export & Import

A new **Profiles** tab (between Swap Option and Guide) lets you export your character's entire swap-target list to a text string and import it on another character — the fastest way to mirror your setup across healer alts without re-entering every target by hand.

---

## v12.0.1 — June 27, 2026

### New Addon — Nem: UI Swap

Nem: UI Swap is a one-command master switch that flips your entire interface between a **PvE** and a **PvP** configuration. Type `/NemPvE` or `/NemPvP` to swap directly, or `/nemui` to open the options panel.

A single swap can:

- **Switch your addon set.** Drives an addon-set manager — such as SimpleAddonManager — to load the matching addon set for the mode, without an extra reload of its own.
- **Switch addon profiles.** Flips any addon that stores its active profile in a saved variable to its matching PvE or PvP profile.
- **Apply per-mode CVars.** Sets values such as UI scale (0.65 for PvE, 0.80 for PvP), friendly nameplates, and the built-in Damage Meter (off in PvE, on in PvP) to match the mode.
- **Activate an Edit Mode layout.** Loads the named Edit Mode layout you've paired with each mode.

Each swap stages everything, then asks you to reload — one click and your whole interface flips at once. If you trigger a swap during combat, it's queued and applied automatically the moment combat ends.

### Minimap Button

A minimap button shows your current mode at a glance — a shield for PvE, crossed swords for PvP. Left-click toggles between the two modes; right-click opens the options panel.

### Options Panel

Open the options panel with `/nemui` — or find it under **Settings → AddOns → Nem: UI Swap**. It's organized into four tabs:

- **Addons** — your addon-set and addon-profile swaps (e.g. SimpleAddonManager), each with its PvE and PvP value.
- **Settings** — your in-game swaps: CVars such as UI scale and friendly nameplates, plus Edit Mode layouts.
- **Swap Option** — define a new swap. Pick a type — a **CVar**, an **addon profile** (any saved-variable path), an **Edit Mode layout**, or an **addon set** (SimpleAddonManager) — and the form adapts to your choice: the field label and in-box example follow the type, and the value field steps aside for the types that take their name in the PvE/PvP boxes. For an addon profile, a **Find addon** picker detects your installed addons and fills the path for you, automatically matching how each addon tracks your character — by name, or by character ID as addons like EnhanceQoL do — so the swap actually applies and one entry follows you across all your alts. For a CVar, a **Common CVars** picker offers twenty of the most-swapped PvE/PvP settings — grouped into Nameplates, Camera & Input, Interface, and Performance — and loads the one you choose with its name and a recommended value shown as a faint example you can adjust; the suggestion is only saved if you leave the box blank. Hovering any entry explains what the CVar does and its suggested values, and reminds you when a nameplate addon like Plater might override the setting. The **Use current** buttons grab your live setting straight into the PvE or PvP field, so you don't have to look values up by hand. Once filled, click **Add Option** and the swap files itself onto the right tab.
- **Guide** — a built-in quick-start: what the addon does, the three steps to add a swap, and what each swap type is for, so you don't have to remember how any of it works.

**Apply PvE** and **Apply PvP** sit in the button bar at the bottom of every tab, alongside a **Status** button that prints your current setup to chat and a **Minimap Button** toggle that shows or hides the minimap icon. The Apply button for your current mode dims, so the active profile is obvious at a glance. Everything is saved per character, and the panel uses the same font and class-colored accent as the rest of the Nem addons.
