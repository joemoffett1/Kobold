# Kobold's Candle: feature inventory against Questie and the game's own quest log / world map (2026-11-19)

Read-only research. Sources:
- **Questie**: the local checkout under `kobold-db/sources/Questie` is a sparse one (Database + Localization only:
  no README, no Modules, no options). The feature list below was read from the copy **installed in the game**:
  `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Questie` (Questie v12.11.0, `Questie_Forever.toc`,
  interface 16001): `README.md`, `Modules/Options/QuestieOptionsDefaults.lua`, the module tree, `QuestieSlash.lua`,
  `Tracker/TrackerUtils.lua`, `Tracker/LinePool/TrackerMenu.lua`, `QuestieCompat.lua`. Nothing copied.
- **Candle**: `CLAUDE.md`, `PLAN.md` (grep), `notes/standard-window.md`, `window.md`, `view.md`, `probes.md`,
  `client-data.md`, and the code (grep, file named per row).
- **Survey**: the owner's `WTF/Account/<account>/SavedVariables/KoboldsCandle.lua`, `collect.survey.exists` /
  `frames` (127 names). None of the "become the default" names (ToggleWorldMap, QuestMapFrame, AbandonQuest, ...)
  is in it: they were never surveyed.
- **warcraft.wiki.gg**: API pages for `C_QuestLog.AbandonQuest`, `C_QuestLog.SetAbandonQuest`,
  `C_QuestLog.AddQuestWatch`, `QuestLogPushQuest`, `C_QuestLog.IsPushableQuest`, `C_Map.SetUserWaypoint`,
  `C_SuperTrack.SetSuperTrackedQuestID`, `C_SuperTrack.SetSuperTrackedUserWaypoint`, `C_QuestLog.GetQuestsOnMap`,
  `C_QuestLog.GetMaxNumQuestsCanAccept`, `GetQuestLogSpecialItemInfo`, `C_DeathInfo.GetCorpseMapPosition`,
  `C_AreaPoiInfo.GetAreaPOIForMap`, `ToggleWorldMap`, `SetOverrideBindingClick`, "Secure Execution and Tainting",
  "Patch 1.60.1/API changes" (Forever's own diff). `API_UseQuestLogSpecialItem` is a 404 on the wiki.

Evidence key used in part 2: **(a)** recorded in Candle's PLAN.md or the survey as present on Forever (PLAN 2.3 =
read from Blizzard's UI source, branch `forever`, not run-time; "survey" = the owner's client answered `function`);
**(b)** documented on warcraft.wiki.gg (the page lists a "forever 1.60.1" game type when marked b-F; b-R = retail
only / flavour not stated); **(c)** my assumption. **Q** = Questie's Forever build calls it (it exists on the client,
or Questie guards it; supporting evidence only).

A note on the wiki's restriction labels: many modern pages carry the predicate **`AllowedWhenUntainted`**, which the
wiki links to "Secret Values / secret arguments" (Midnight-era). It is NOT the old "#protected" label; the pages say
nothing more. Forever's own API diff shows Midnight-era secret aspects arrived on Forever too (e.g. `GetFrameStrata`
can return a secret value; creature GUIDs obfuscated). What it means for addon calls on Forever is not known (probe).

---

## PART 1: what Questie gives a player (v12.11.0, Forever build)

| # | Group | Feature | Option / command |
|---|---|---|---|
| 1 | World map | Icons for quests you can take ("!"), on the game's world map | `enableMapIcons`, `enableAvailable`, `showAvailableQuests` |
| 2 | World map | Icons for turn-ins ("?") | `enableTurnins` |
| 3 | World map | Icons for objectives: each mob / object / item-drop spawn of quests in your log | `enableObjectives` |
| 4 | World map | Quests started by an item (item drop sources shown) | `enableAvailableItems` |
| 5 | World map | Spawn clustering: spawns merged within a distance | `spawnFilterDistance` (28), `objectiveFilterDistance` (2) |
| 6 | World map | Icon scale per kind (available, event, loot, monster, object, global, townsfolk) | `availableScale`, `eventScale`, `lootScale`, `monsterScale`, `objectScale`, `globalScale`, `globalTownsfolkScale` |
| 7 | World map | Icon limit per map | `enableIconLimit`, `iconLimit` (1500), `availableIconLimit` |
| 8 | World map | Icon theme | `iconTheme` |
| 9 | World map | Hide icons on continent maps | `hideIconsOnContinents` |
| 10 | World map | Hide icons in unexplored areas | `hideUnexploredMapIcons` |
| 11 | World map | Hide icons of untracked quests | `hideUntrackedQuestsMapIcons` |
| 12 | World map | Objective icon colours per quest | `questObjectiveColors` |
| 13 | World map | Glow under icons | `alwaysGlowMap` |
| 14 | World map | NPC patrol paths drawn as lines (waypoint lines), colours, width, hostile colour, hover highlight | `waypointMapEnabled`, `waypointWidth`, `waypointColor`, `waypointHostileColor`, `waypointHighlight` |
| 15 | World map | Show / hide Questie button on the world map | `mapShowHideEnabled` |
| 16 | World map | Gamepad hover over map icons | `Map/GamepadMapHover.lua` |
| 17 | World map | Moonwell and weapon-master markers (special data) | `Map/Moonwell.lua`, `Map/WeaponMasterSkills.lua` |
| 18 | Minimap | All of the above on the minimap | `enableMiniMapIcons`, `globalMiniMapScale`, `alwaysGlowMinimap`, `questMinimapObjectiveColors` |
| 19 | Minimap | Fade icons by distance and over the player | `fadeLevel`, `fadeOverPlayer`, `fadeOverPlayerLevel`, `fadeOverPlayerDistance`, `iconFadeLevel` |
| 20 | Minimap | Patrol lines on the minimap | `waypointMinimapEnabled` |
| 21 | Map tooltips | Tooltip on a map icon: quest(s), giver, objective progress; Shift = more (quest XP) | `MapIconTooltip.lua` |
| 22 | Map | Click an icon: focus / route / open quest (left), menu (right) | `QuestieMap`, tracker menu |
| 23 | Tooltips | NPC tooltip: quests this NPC starts / ends / is an objective of, with progress | `enableTooltips`, `showQuestsInNpcTooltip` |
| 24 | Tooltips | Object tooltip: same for game objects | `enableTooltips` |
| 25 | Tooltips | Item tooltip: which quest needs it, progress | `enableTooltips` |
| 26 | Tooltips | Drop rates in tooltips | `enableTooltipDroprates` |
| 27 | Tooltips | Quest level in tooltips | `enableTooltipsQuestLevel` |
| 28 | Tooltips | Next quest in the chain | `enableTooltipsNextInChain`, `...OnActiveQuests` |
| 29 | Tooltips | Breadcrumb quests | `enableTooltipsBreadcrumbQuests` |
| 30 | Tooltips | Ids: item, NPC, object, spell, quest | `enableTooltipsItemID` / `NPCID` / `ObjectID` / `SpellID` / `QuestID` |
| 31 | Tooltips | Quest XP shown at max level too | `showQuestXpAtMaxLevel` |
| 32 | Tooltips | Party members' progress in tooltips (Forever: native quest-party tooltips) | `Tooltips/Forever.lua` |
| 33 | Tracker | Own quest tracker replacing the game's (all log quests, not 5) | `trackerEnabled` |
| 34 | Tracker | Auto-track quests on accept | `autoTrackQuests` |
| 35 | Tracker | Show complete quests, quest level, collapse completed, hide completed objectives | `trackerShowCompleteQuests`, `trackerShowQuestLevel`, `collapseCompletedQuests`, `hideCompletedQuestObjectives` |
| 36 | Tracker | Quest item buttons (secure, clickable) | `TrackerItemButton.lua` (SecureActionButtonTemplate) |
| 37 | Tracker | Focus button / super-track a quest; follow super tracking | `trackerShowQuestFocusButtons`, `trackerFollowSuperTracking` |
| 38 | Tracker | Click bindings: open quest log (left), share (shift-left), untrack, set TomTom arrow (ctrl-left) | `trackerbindOpenQuestLog`, `trackerbindShareQuest`, `trackerbindUntrack`, `trackerbindSetTomTom` |
| 39 | Tracker | Right-click menu: focus, TomTom arrow, show on map, share, abandon, untrack | `TrackerMenu.lua` |
| 40 | Tracker | Sort objectives (by zone, distance ...), colour objectives | `trackerSortObjectives`, `trackerColorObjectives` |
| 41 | Tracker | Hide / minimise in combat, instances, pet battles | `hideTrackerInCombat`, `minimizeTrackerInCombat`, `minimizeTrackerInInstances`, `hideTrackerInInstances` |
| 42 | Tracker | Fonts, sizes, backdrop, border, lock, size ratios, header, position | `trackerFont*`, `trackerBackdrop*`, `trackerLocked`, `trackerHeightRatio` ... |
| 43 | Tracker | Quest timers, achievements, recipes, scenarios, challenge timer sections | `TrackerQuestTimers.lua`, `Sections/*` |
| 44 | Tracker | VoiceOver play buttons | `trackerShowPlayButtons` |
| 45 | Tracker | Hover a quest/objective: progress tooltip incl. party | `TrackerQuestTooltip.lua` |
| 46 | Quest log | Open the game's quest log to a quest (`QuestMapFrame_OpenToQuestDetails`) | `TrackerUtils:ShowQuestLog` |
| 47 | Quest log | Abandon with the game's confirm popup | `TrackerMenu.lua` |
| 48 | Quest giver | Custom icons in the quest giver / gossip frame | `enableQuestFrameIcons` |
| 49 | Chat | Quest links with level in chat (`[[12] Name]`), clickable | `QuestLinks/*` |
| 50 | My Journey | Log of your journey: accepted, completed, abandoned, levels, by date | `/questie journey`, tab MyJourney |
| 51 | Quests by Zone | All quests of a zone split into completed / available | tab QuestsByZone |
| 52 | Quests by Faction | Quests per reputation faction | tab QuestsByFaction |
| 53 | Search | Search the database: quests, NPCs, objects, items; show on map | tab Search, `/questie tomap <name>` |
| 54 | Auto | Auto accept (trivial, repeatable, PvP toggles), with modifier key to suspend | `autoAccept.enabled/trivial/repeatable/pvp`, `autoModifier` |
| 55 | Auto | Auto turn-in | `autocomplete` |
| 56 | Auto | Reject shared quests in battlegrounds; abandon breadcrumb follow-up | `rejectSharedInBattleground`, `abandonBreadcrumbFollowup` |
| 57 | Sounds | Quest complete, objective complete, objective progress sounds; channel; delay; custom | `soundOnQuestComplete`, `soundOnObjectiveComplete`, `soundOnObjectiveProgress`, `soundChannel`, `soundDelay` |
| 58 | Coordinates | Player coordinates on the world map and minimap, precision | `mapCoordinatesEnabled`, `minimapCoordinatesEnabled`, `mapCoordinatePrecision` |
| 59 | Party | Party members' objective progress (addon comms) | `showPartyQuestObjectives`, `Network/*` |
| 60 | Party | Announce to party: accepted, abandoned, objectives, completed, items, breadcrumbs | `questAnnounceChannel`, `questAnnounce*` |
| 61 | Party | "Shut up" Questie's party chatter | `questieShutUp` |
| 62 | Party | Daily quest sharing between players | `Network/DailyQuestComms` |
| 63 | Townsfolk | Map menu: innkeepers, flight masters, mailboxes, meeting stones, repair, bankers, auctioneers, spirit healers, battlemasters, weapon masters, reagent / poison vendors, barbers, trainers by class and profession | `townsfolkConfig`, `QuestieMenu/*`, `townsfolkKnownProfessions` |
| 64 | Level filter | Show low-level (grey) quests: none / all / manual offset / fixed range | `lowLevelStyle`, `manualLevelOffset`, `minLevelFilter`, `maxLevelFilter` |
| 65 | Filters | Show repeatable, event, dungeon, raid, PvP, AQ war effort quests | `showRepeatableQuests`, `showEventQuests`, `showDungeonQuests`, `showRaidQuests`, `showPvPQuests`, `showAQWarEffortQuests` |
| 66 | Filters | Hide one quest (per character) and hidden dailies | `char.hidden`, `char.hiddenDailies` |
| 67 | Availability | Respects reputation, professions, class, race, phasing, breadcrumbs | `QuestieReputation`, `QuestieProfessions`, `Phasing`, `BreadcrumbQuests` |
| 68 | Nameplates | Quest icon on enemy nameplates and target frame | `nameplateEnabled`, `nameplateTargetFrameEnabled`, offsets, scale |
| 69 | DBM | DBM HUD arrows to objectives | `dbmHUDEnable` ... |
| 70 | Arrow | TomTom arrow to an objective (needs TomTom) | tracker menu |
| 71 | Entry | Minimap button, addon compartment, LDB text | `minimap.hide`, `minimap.showInCompartment`, `ldbDisplayText` |
| 72 | Profiles | AceDB profiles (copy / reset per character) | Options, profiles tab |
| 73 | Commands | `/questie` (options), `toggle`, `minimap`, `journey`, `tracker`, `tomap`/`search`, `doable` (why can't I take it), `version`, `refresh`, `reload` | `QuestieSlash.lua` |
| 74 | Misc | Version check between players, startup warnings, status badge | `VersionCheck`, `QuestieStatus` |
| 75 | Misc | QuestieTrace integration menu | `QuestieTraceMenu.lua` |

---

## PART 2: the game's own quest log and world map on Forever

### 2a. Quest log (modern `QuestMapFrame` inside `WorldMapFrame`, PLAN 2.3 (a): "there is no classic `QuestLogFrame`")

| # | Feature | API / frame | Evidence | In survey |
|---|---|---|---|---|
| L1 | Log list with zone headers, collapse | `C_QuestLog.GetNumQuestLogEntries`, `C_QuestLog.GetInfo(i)` (isHeader, isCollapsed) | a (PLAN 2.3 + survey) | exists |
| L2 | Header right-click menu | FrameXML `QuestMapLogHeaderButton_CreateContextMenu` | b-F (1.60.1 diff, added) | not surveyed |
| L3 | Quest count "x / max" | FrameXML `QuestLogQuests_ShowQuestCount`; `C_QuestLog.GetMaxNumQuestsCanAccept` (Questie calls `C_QuestLog.GetMaxNumQuests`) | b-F; cap value not stated anywhere (c: 25 or 20, probe) | not surveyed |
| L4 | Quest level and difficulty colour on titles | `SetQuestTitleLevelAndDifficultyColor`, CVars `showQuestLevel`, `showQuestDifficultyColor`; `GetQuestDifficultyColor`, `C_PlayerInfo.GetContentDifficultyQuestForPlayer` | b-F (diff); a (survey: both colour calls exist) | colour calls exist |
| L5 | Quest description text | `GetQuestLogQuestText` (c) / tooltip of `quest:<id>` | c; `GetQuestText` exists (survey) but is the giver frame's | partly |
| L6 | Objectives with progress | `C_QuestLog.GetQuestObjectives` | a | exists |
| L7 | Rewards incl. choice | `GetNumQuestLogRewards`, `GetQuestLogRewardInfo`, `GetNumQuestLogChoices`, `GetQuestLogChoiceInfo`, `GetQuestLogRewardXP`, `GetQuestLogRewardMoney`, `C_QuestInfoSystem.GetQuestRewardSpells` | a | exist |
| L8 | Required money | `C_QuestLog.GetRequiredMoney` | a | exists |
| L9 | Tags: elite, group, dungeon, raid, PvP, daily / repeatable | `C_QuestLog.GetQuestTagInfo`, `GetSuggestedGroupSize`, `IsRepeatableQuest`, `C_QuestLog.IsEliteQuest` (Forever-new), `QuestUtil.IsQuestTagIconHidden` | a (most), b-F (`IsEliteQuest`, the util) | exist (IsEliteQuest not surveyed) |
| L10 | Timed quests | `C_QuestLog.GetQuestTimers` | b-F (added in 1.60.1) | not surveyed |
| L11 | Complete / failed / ready | `C_QuestLog.IsComplete`, `IsFailed`, `ReadyForTurnIn` | a | exist |
| L12 | Track / untrack (watch); shift-click | `C_QuestLog.AddQuestWatch(questID)`, `C_QuestLog.RemoveQuestWatch`, `C_QuestLog.GetQuestWatchType`, event `QUEST_WATCH_LIST_CHANGED` | b-F (`AddQuestWatch`: predicate AllowedWhenUntainted, no "protected" label); Q | not surveyed |
| L13 | Super-track (focus) a quest | `C_SuperTrack.SetSuperTrackedQuestID` | b-F (AllowedWhenUntainted); Q | not surveyed |
| L14 | Abandon (with confirm popup) | `C_QuestLog.SetSelectedQuest` -> `C_QuestLog.SetAbandonQuest()` -> `C_QuestLog.AbandonQuest()`; popups `ABANDON_QUEST` / `ABANDON_QUEST_WITH_ITEMS` | b-F (no restriction listed on either page); Q (Questie calls them through `StaticPopup_Show`) | not surveyed |
| L15 | Share to party | `C_QuestLog.IsPushableQuest(questID)` + `QuestLogPushQuest()` (acts on the selected quest) | b-F; no restriction on the wiki; Questie: "QuestLogPushQuest is blocked in combat" (Q, c) | not surveyed |
| L16 | Quest item use button | `GetQuestLogSpecialItemInfo(logIndex)` (link, icon, charges, showWhenComplete); using the item needs a `SecureActionButtonTemplate` with `type = "item"` (Questie does this); `UseQuestLogSpecialItem` has no wiki page; CVar `canUseQuestItemWithLeftClick` | b-F (info call); c (item use is protected: hardware event + secure button, set up out of combat) | not surveyed |
| L17 | Show on map / quest POI numbers and blobs | `C_QuestLog.GetQuestsOnMap(uiMapID)` (x, y, isQuestStart ...); client tables `QuestPOIBlob` 57 / `QuestPOIPoint` 121 rows (only a few dozen new quests have POI data) | b-F; a (client-data.md tables) | not surveyed |
| L18 | Open the log at a quest | `QuestMapFrame_OpenToQuestDetails(questID)` | c (Q uses it on Forever, only out of combat) | not surveyed |
| L19 | Objective tracker (watched quests on screen) | `ObjectiveTrackerFrame` / `QuestWatchFrame` (which one Forever has: c) | c (Q guards both) | not surveyed |
| L20 | Quest detail popup | `QuestLogPopupDetailFrame_Show` | b (appears in the 1.60.1 diff list; added/removed not shown) | not surveyed |
| L21 | Gamepad / controller mode for the log | `InputUtil.IsGamepadUIEnabled` | b-F; Q: "Opening it from addon code taints Forever's gamepad bindings, which leads to a crash" | not surveyed |
| L22 | Instant quest text | CVar `instantQuestText` | b-F | n/a |

### 2b. World map (`WorldMapFrame`, a `MapCanvasMixin` with data providers and pins, PLAN 2.3 (a))

| # | Feature | API / frame | Evidence | In survey |
|---|---|---|---|---|
| M1 | Zone / continent / world navigation; click a zone, right-click up | `C_Map.GetMapInfo`, `GetMapChildrenInfo`, `GetMapInfoAtPosition`, `GetMapHighlightInfoAtPosition`, `GetMapRectOnMap` | a | exist |
| M2 | Navigation bar / dropdowns (continent, zone, floor) | Blizzard navbar (c); multi-floor maps `C_Map.GetMapGroupID` (c) | c | not surveyed |
| M3 | Map art | `C_Map.GetMapArtLayers`, `GetMapArtLayerTextures`, `GetMapArtID` | a (U4 drew in Candle's frame) | exist |
| M4 | Fog of war / explored overlays | `C_MapExplorationInfo.GetExploredMapTextures` | a | exists |
| M5 | Player arrow | `C_Map.GetPlayerMapPosition(map, "player")`, `GetBestMapForUnit`; `GetPlayerFacing` | a (position); c (facing: probed by Candle, not yet in the saved file) | position exists; facing not recorded |
| M6 | Party / raid dots | `C_Map.GetPlayerMapPosition(map, "partyN")` (c); class colours | c | not surveyed |
| M7 | Corpse | `C_DeathInfo.GetCorpseMapPosition(uiMapID)` | b-F | not surveyed |
| M8 | Spirit healer / graveyards | `C_DeathInfo.GetGraveyardsForMap` (c); `CanPortGraveyard` (b-F, added) | b/c | not surveyed |
| M9 | Flight masters on the map (separate flight map at the master) | `C_TaxiMap.GetTaxiNodesForMap`, `GetAllTaxiNodes`, `GetTaxiMapID`, `TAXIMAP_OPENED`; CVar `showTaxiNodeLearnedIcon` | a (calls exist; `isUndiscovered` is wrong away from a master, U5); b-F (CVar) | exist |
| M10 | Points of interest (towns, dungeon entrances) | `C_AreaPoiInfo.GetAreaPOIForMap`, `GetAreaPOIInfo` (c); client `AreaPOI` 372 rows (a) | b-F | not surveyed |
| M11 | Map pings | none known on a classic-style client | c (assume none) | n/a |
| M12 | Battlefield objectives / vignettes | `C_VignetteInfo` (c), battlefield flag providers (c) | c | not surveyed |
| M13 | Zone level range | not shown by the modern map (c); data: Candle's own zone levels | c | n/a |
| M14 | Coordinates | none in the game's UI (c) | c | n/a |
| M15 | Windowed / maximised; quest log side panel toggle | `WorldMapFrame` display state (c) | c | not surveyed |
| M16 | Fade while moving | CVar `mapFade` (c) | c | not surveyed |
| M17 | Tracking / filter menu (show quest objectives, flight points ...) | Blizzard map tracking dropdown (c) | c | not surveyed |
| M18 | Quest POIs / blobs on the map | `C_QuestLog.GetQuestsOnMap`; `QuestPOIBlob` table | b-F; a (table) | not surveyed |
| M19 | User waypoint (map pin) | `C_Map.SetUserWaypoint(UiMapPoint)`, `C_Map.ClearUserWaypoint`, `UiMapPoint.CreateFromCoordinates`; FrameXML `QuestMapWaypoint_CreateContextMenu` (Forever-new) | a (survey: both exist); b-F (AllowedWhenUntainted) | exist |
| M20 | Super-tracked waypoint / on-screen navigation | `C_SuperTrack.SetSuperTrackedUserWaypoint(true)`, `SetSuperTrackedQuestID` | b-F | not surveyed |
| M21 | Data providers / pins for addons | `WorldMapFrame:GetCanvas()`, `WorldMapFrame:AddDataProvider` | a (survey) | exist |
| M22 | Zoom (mouse wheel) and pan | `MapCanvasMixin` (c) | c | n/a |
| M23 | Gamepad map scrolling | CVars `GamepadMapEdgePanDistance`, `GamepadMapScrollSpeed`... | b-F | n/a |

### 2c. Becoming the thing that opens

| Item | What | Evidence | Survey |
|---|---|---|---|
| `ToggleWorldMap()` | Lua function in `Blizzard_WorldMap.lua`; turns the map on/off. Called by the `TOGGLEWORLDMAP` binding and the micro button. Can be post-hooked with `hooksecurefunc("ToggleWorldMap", fn)` | b (flavour not stated; restriction not stated); c (binding name, micro button) | not surveyed |
| `ToggleQuestLog()` | Opens the world map with the quest panel (modern client) | b (linked from ToggleWorldMap page); c | not surveyed |
| `WorldMapFrame` | The frame; `:HookScript("OnShow", ...)` then `:Hide()` / `HideUIPanel(WorldMapFrame)` is the "hide Blizzard's" route | a (exists) / c (route) | exists |
| `QuestMapFrame`, `QuestMapFrame_OpenToQuestDetails` | The log inside the map | a (PLAN 2.3) / c | not surveyed |
| `QuestLogFrame` | Does not exist on Forever | a (PLAN 2.3) | not surveyed |
| Binding names `TOGGLEWORLDMAP`, `TOGGLEQUESTLOG` | `GetBindingKey("TOGGLEWORLDMAP")` gives the keys (M, L) | c | not surveyed |
| `SetOverrideBindingClick(owner, isPriority, key, buttonName)` / `SetOverrideBinding` | Redirect M / L to a button of ours. "This function is restricted", `#nocombat`: "This cannot be called while in combat" | b | not surveyed |
| Micro menu button | `QuestLogMicroButton` / world map micro button: `HookScript("OnClick", ...)` only (c) | c | not surveyed |
| `UIPanelWindows` / `ShowUIPanel` / `HideUIPanel` | Panel layout manager; registering our frame there writes a field on a Blizzard table (against Candle's rule 3.8); Questie avoids `HideUIPanel` "protected function taints in combat" | c, Q | not surveyed |
| `UISpecialFrames` | Escape closes our frame (Candle already inserts its window here) | c (assumed by Candle, window.md 4.9) | n/a |
| `InCombatLockdown()` | Must be checked before any binding change or secure frame setup | b ("AddOns should check InCombatLockdown() before creating secure frames") | not surveyed |
| Protected frames in combat | The game controls show/hide/size/position of protected frames in combat | b | n/a |
| `hooksecurefunc` | Post-hook, runs after the original, does not taint it | b | `hooksecurefunc` used by Candle's Pins.lua |
| Gamepad taint | Opening the quest log from addon code in controller mode crashes Forever (Questie's comment) | Q / c | n/a |

Per action:

| Action | Call | Restriction | Evidence | Needs Candle's rule changed |
|---|---|---|---|---|
| Abandon | `C_QuestLog.SetSelectedQuest(id)`, `C_QuestLog.SetAbandonQuest()`, `C_QuestLog.AbandonQuest()` (or Blizzard's `ABANDON_QUEST` popup) | none listed on the wiki; not shown as protected; in practice called from a click | b-F; Q | yes |
| Track | `C_QuestLog.AddQuestWatch(id)` / `RemoveQuestWatch(id)` | `AllowedWhenUntainted` (secret-arguments predicate); no protected label | b-F; Q | yes |
| Super-track | `C_SuperTrack.SetSuperTrackedQuestID(id)` | `AllowedWhenUntainted` | b-F; Q | yes (and "no arrow" if it drives an on-screen arrow) |
| Share | `C_QuestLog.SetSelectedQuest(id)` + `QuestLogPushQuest()`; check `C_QuestLog.IsPushableQuest` | wiki: none; Questie: blocked in combat | b-F (both); Q | yes |
| Use quest item | `GetQuestLogSpecialItemInfo(logIndex)` to read; a `SecureActionButtonTemplate` button with `type1 = "item"` to use | protected: hardware event + secure button, attributes set out of combat only | b-F (read); c (use) ; Q | arguably (it is the player's click; not in the rule's list: owner to decide) |
| Set waypoint | `C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))`, `C_Map.ClearUserWaypoint()`, optional `C_SuperTrack.SetSuperTrackedUserWaypoint(true)` | `AllowedWhenUntainted`; not protected | a (exists); b-F | no for the pin (Candle already uses it as a fallback); yes if super-tracked (on-screen arrow) |
| Open the map / log | `ToggleWorldMap()`, `ToggleQuestLog()`, `QuestMapFrame_OpenToQuestDetails(id)` | Questie refuses in combat (`InCombatLockdown`) and in gamepad mode | b/c; Q | no (not a quest action) |
| Override M / L | `SetOverrideBindingClick` | restricted, no combat | b | no (but rule 3.8's spirit: hooks only) |

---

## PART 3: where Candle stands

Legend: **Has** / **Part** / **No**. "Rule" = would need the hard rule ("never accepts, completes, abandons,
tracks or shares a quest, and draws no arrow") changed. File = where it is done (grep).

### 3a. Against Questie

| # (P1) | Feature | Candle | What / file |
|---|---|---|---|
| 1 | Available icons on the game's world map | No | Candle draws markers on its OWN map (Window.lua via `View.markers`); on the game's map only pins by request (Pins.lua) |
| 1' | Available icons on its own map | Has | `View.markers` (View.lua), drawn in Window.lua: one marker per giver, mark + colour + count, merge |
| 2 | Turn-in icons | Part | own map only ("?" for ready, three dots for in progress), Window.lua / Skin.lua |
| 3 | Objective spawns on a map | Part | logic only: `Where.targets` (Where.lua), `Pins.add{spots}` (Pins.lua); the box's "Pin on map" pins start / end only (Window.lua 1308); objective pin button removed 2026-11-18 (standard-window.md 2) |
| 4 | Item-started quests | Part | "Starts at" lists items (Box.lua `whereBlocks` kinds npc/object/item); no map icon for drops |
| 5 | Clustering | Part | `View.markers` single-link merge (View.lua); objectives not drawn |
| 6-8 | Icon scale / limit / theme | Part | `/candle marks art|glyph` (Skin.lua/Window.lua); `/candle pins art candle|plain` (Pins.lua); no scale or limit |
| 9 | Hide on continents | No | own map shows nothing on continents beyond navigation |
| 10 | Hide in unexplored areas | No | Candle's map is fog-free on purpose (CandleMap.lua reveal) |
| 11 | Hide untracked | No | no tracking (Rule) |
| 12-13 | Colours / glow | Part | colours by difficulty / repeatable / locked (View.lua, Skin.lua); no glow |
| 14 | NPC patrol lines | No | |
| 15 | Show/hide on world map | Part | `/candle pins world on|off` (Pins.lua) |
| 16 | Gamepad hover | No | |
| 17 | Moonwells / weapon masters | No | |
| 18-20 | Minimap icons, fade, lines | No | only the minimap button (Window.lua) |
| 21 | Map icon tooltip | Has (own map) | marker hover: givers + up to 12 quests (Window.lua); CandleMap.lua hover line |
| 22 | Click an icon | Has (own map) | click filters the list / opens a single quest (Window.lua) |
| 23-25 | NPC / object / item tooltips | No | no `TooltipDataProcessor` / GameTooltip hook in the code |
| 26 | Drop rates | Part | in the box's "Where to find" with "~" (Box.lua 451-460, `Where.lua` chance) ; not in tooltips |
| 27 | Quest level | Part | row line and row tooltip (View.lua `line`, Window.lua); not in game tooltips |
| 28 | Next in chain | Has (box) | "Quest chain" and "Opens" (Box.lua `chainBlocks`, `Chains.after`) |
| 29 | Breadcrumbs | Has (box) | "Keep in mind" notes, `NOTE_KINDS` (Box.lua 273, 435) |
| 30 | Ids in tooltips | No | `/candle quest <id>` accepts ids (Chat.lua) |
| 31 | XP at max level | Part | "XP by your level" brackets (Box.lua 439, Xp.lua) |
| 32 | Party progress in tooltips | No | |
| 33-45 | Quest tracker (all) | No | Rule (tracking); item buttons not in the rule list |
| 46 | Open the game's log at a quest | No | |
| 47 | Abandon | No | Rule |
| 48 | Quest giver frame icons | No | Collect.lua reads `QUEST_DETAIL` / gossip for data, draws nothing |
| 49 | Chat quest links | No | `/candle copy` copies a chain as text (Chat.lua) |
| 50 | My Journey | No | Collect.lua records turn-ins, offers, givers (data for the import), no journey view |
| 51 | Quests by zone | Has | the window's list: sections In your log / elsewhere / You can take / Not yet / Done or not for you (View.rows, Window.lua); zone picker; `/candle zone` (Chat.lua); done / total counts (Counts.lua) |
| 52 | Quests by faction | No | reputation rewards shown in the box only |
| 53 | Search | Part | window search box: quests and givers, zone then "Elsewhere" (Window.lua, `Model.findQuests`); `/candle find` quests / people / items in chat (Chat.lua); `/candle look find`. No NPC/object/item results in the window; no "show on map" for an NPC |
| 54-56 | Auto accept / turn-in / reject | No | Rule (and Candle's whole principle: "it shows; it never plays") |
| 57 | Sounds | No | |
| 58 | Coordinates | No | window.md 10: not added |
| 59-62 | Party progress, announce, shut up, daily comms | No | no addon comms in the code |
| 63 | Townsfolk / trainers / vendors / flight masters on map | No | flight points are recorded (Collect.lua, Game.lua `chars[key].taxi`), never drawn |
| 64 | Level filter | Part | grey from the game's trivial range (Rules.lua via `GetTrivialRange`); "Show done and not for you" chip (Window.lua); "soon" distance not settable since 2026-11-18 |
| 65 | Kind filters | Part | kinds shown as symbols (View.kinds: raid, dungeon, elite/group, PvP, class, profession); no on/off filters |
| 66 | Hide a quest | Part | ignore marks still read (Game.lua `setMark`), cannot be set in game since 2026-11-18 |
| 67 | Availability rules | Has | Rules.lua (prereqs, exclusive, breadcrumbs, reputation, skill, class, race, spells; locked vs lost) |
| 68 | Nameplate icons | No | |
| 69-70 | DBM HUD / TomTom arrow | No | Rule ("draws no arrow") |
| 71 | Minimap button / compartment / binding | Has | Window.lua (minimap button, `KoboldsCandle_OnCompartmentClick`), Bindings.xml `KOBOLDSCANDLE_TOGGLE` |
| 72 | Profiles | No | settings account-wide; pins and goals per character (Pins.lua, Goals.lua) |
| 73 | Slash commands | Has (own set) | Core.lua / Chat.lua / Window.lua / Pins.lua / Collect.lua / Survey.lua / Mine.lua: `/candle`, `look`, `icons`, `marks`, `minimap`, `pins`, `quest`, `zone`, `count`, `chain`, `find`, `copy`, `goal`, `goals`, `collect`, `survey`, `mine`, `reset`, `help` |
| 74-75 | Version check / Trace | No | |

### 3b. Against the game's quest log

| # (P2) | Feature | Candle | What / file |
|---|---|---|---|
| L1 | Log list with zone headers | Part | "In your log" / "In your log, elsewhere" sections of the zone list (View.rows; log read by Game.lua `GetNumQuestLogEntries` / `GetInfo`); one zone at a time; "elsewhere" folds (Window.lua); no full log with per-zone collapse |
| L2 | Header menu | No | |
| L3 | x / max count | No | the list's count is "N for you now · M in the zone" (Window.lua) |
| L4 | Level and difficulty colour | Has | `Rules.colour`, `QuestDifficultyColors` when present (Skin.lua `Skin.colour`); level on row line two |
| L5 | Quest description text | Part | the box shows the objective sentence (`q.text`, Box.lua 327); the longer description is not shown |
| L6 | Objectives with progress | Has | `View.objectives` + `env.objectives` (`C_QuestLog.GetQuestObjectives`) + bag counts (Game.lua, Window.lua; window.md 7-8) |
| L7 | Rewards with choice | Has (display) | Box.lua 352-384: choose one / you will receive / XP / money / reputation, item buttons; choosing happens only at the giver |
| L8 | Required money | No | |
| L9 | Tags | Has | View.kinds / Labels.lua (raid, dungeon, elite, group, PvP, class, profession, daily/weekly flags, repeatable = blue) |
| L10 | Timers | No | |
| L11 | Complete / failed / ready | Has | Rules.state (ready / active), marks; failed: Game.lua reads `IsFailed` (PLAN 3.3) |
| L12 | Track / untrack | No | Rule |
| L13 | Super-track | No | Rule |
| L14 | Abandon | No | Rule |
| L15 | Share | No | Rule |
| L16 | Quest item button | No | not in the rule's list, but "plays for the player": owner to decide |
| L17 | Show on map | Part | the open quest's start / end flames on Candle's map (Window.lua 1012-1029, `Box.spots`); pins on the game's map by request (Pins.lua) |
| L18 | Open the log at a quest | No | |
| L19 | Objective tracker | No | Rule (watch) |
| L20 | Quest detail popup | Part | the quest box on parchment (Window.lua, Box.lua), for any quest, in the log or not |
| L21 | Gamepad | No | |
| L22 | Instant text | n/a | |

### 3c. Against the game's world map

| # (P2) | Feature | Candle | What / file |
|---|---|---|---|
| M1 | Zone / continent navigation | Has | CandleMap.lua: click a child zone, right click / Up = parent; Window.lua breadcrumb (continent > zone > levels) and a zone picker |
| M2 | Dropdowns / floors | Part | zone picker list (Window.lua); no floor dropdown |
| M3 | Map art | Has | CandleMap.lua (`GetMapArtLayerTextures`) |
| M4 | Fog / explored | Has (different on purpose) | fog-free: shipped reveal table + recorded + `GetExploredMapTextures` (CandleMap.lua 270-470); no "unexplored" look |
| M5 | Player arrow | Has (2026-11-19, NOT seen in game) | Window.lua `Win.playerOn`, `GetPlayerFacing`, Skin.lua `Skin.player` |
| M6 | Party / raid dots | No | |
| M7 | Corpse | No | |
| M8 | Spirit healer | No | |
| M9 | Flight masters | No (recorded only) | Collect.lua / Game.lua save known nodes; not drawn |
| M10 | POIs / dungeon entrances | Part | a dungeon's entrance shown on an instance's empty map (CandleMap.lua 418-421, 1104); hub names from data (DB.lua live hub names); no AreaPOI icons |
| M11 | Pings | No | |
| M12 | Battlefield objectives | No | |
| M13 | Zone level range | Has | breadcrumb "levels a to b" (Window.lua) |
| M14 | Coordinates | No | |
| M15 | Windowed / maximised | Part | own window, resizable 940x560 up, movable, saved (Window.lua `candleWin`); no fullscreen |
| M16 | Fade while moving | No | |
| M17 | Tracking / filter menu | Part | one chip "Show done and not for you" (Window.lua) |
| M18 | Quest POIs / blobs | No | |
| M19 | User waypoint / pins | Has (different) | Pins.lua: up to 100 flame pins (start, end, objective, source) on Candle's map and on the game's map canvas (frames of ours on `WorldMapFrame:GetCanvas()`, re-placed by hooks); fallback `C_Map.SetUserWaypoint`. On-canvas pins NOT seen in game (U9 open for pins) |
| M20 | Super-track / navigation | No | Rule ("draws no arrow") |
| M21 | Pins via data provider | Part | Pins.lua uses plain frames, not `AddDataProvider` (deliberate) |
| M22 | Zoom / pan | No | no zoom in CandleMap.lua |
| M23 | Gamepad | No | |

### 3d. Becoming the default

| Item | Candle | File |
|---|---|---|
| Opens instead of the game's map / log on M, L, micro button | No | nothing hooks `ToggleWorldMap`, `ToggleQuestLog`, `WorldMapFrame:OnShow`, the micro buttons; no `SetOverrideBinding*`; no `InCombatLockdown` anywhere in the code |
| Own key binding | Has | Bindings.xml `KOBOLDSCANDLE_TOGGLE` -> `KoboldsCandle_Toggle` (Window.lua) |
| Escape closes | Has (assumed) | `UISpecialFrames` (Window.lua, Chat.lua) |
| Hooks on the game's world map | Has (pins only) | Pins.lua: `hooksecurefunc` / `HookScript` to re-place pins |

### 3e. What Candle does that neither Questie nor the game does

| Feature | File |
|---|---|
| Why a quest is locked, in words ("After: X", "Needs level 22", "Not with: X", "Turn in first: X", reputation / skill / spell needs), and locked (can still be met) told apart from lost (gone for good) | Rules.lua, View.lua `why`, Box.lua state line |
| Requirements checklist Met / Not met / Not judged, "Keep in mind" (breadcrumb, exclusive, until done, disabled by) | Box.lua 415-438 |
| "Before this" (the whole prerequisite path with each step's state, loop cut detection) and "Opens" | Box.lua 391-413, Chains.lua |
| Whole quest chain with each step's mark, folded around the open quest | Box.lua `chainBlocks`, Chains.lua |
| XP by your level, using Forever's measured falloff (100% to +5, 80, 60, then 50%) | Xp.lua, Box.lua 439 |
| Same-named quests always tagged apart | Model.lua `taggedName` / `distinct` |
| Every quest of a zone for this character in one list including "Not yet" with the level or quest that unlocks it | View.lua `rows` |
| Fog-free map from the client's own tables | CandleMap.lua |
| Done / total per zone, continent, overall (collection log) | Counts.lua, `/candle count` |
| Goals (pinned quests with their next step), chain copy as text | Goals.lua, Chat.lua `goal`, `goals`, `copy` |
| Level-up line: "Level 27: 5 more quests open to you" | Alerts.lua |
| Objective counts including items already in the bags for a quest not yet taken | View.lua `objectives`, Game.lua `itemCount` |
| The game's own readings collected and fed back into the shared data (offers, turn-ins, givers, explored pieces, flight points, zone moves) | Collect.lua |
| Mining sweep: asks the client for every quest id (rewards, XP, objectives) | Mine.lua, MineIds.lua |
| Client API survey and probes by id | Survey.lua |
| Forever-specific data (Questie DB + Wowhead Forever + game readings, `~` for unconfirmed) | DB.lua over KoboldDB |
| Saved characters' envs (another character's done list) | Game.lua `NS.env(charKey)` (no UI since 2026-11-18) |

### 3f. Features that need the hard rule changed

Track / untrack (Questie tracker, L12, L19), super-track / focus (L13, M20), abandon (P1 #47, L14), share (P1 #38-39,
L15), auto accept / turn-in (P1 #54-56), any arrow (TomTom, DBM HUD, super-tracked navigation, P1 #69-70, M20).
Owner's call, not covered by the rule's words: the quest item button (L16) and a super-tracked user waypoint.
"Become the default" itself needs no rule about quests changed, but touches PLAN 3.8 ("hooksecurefunc / HookScript
only", "never write a field onto a Blizzard table"): `UIPanelWindows` registration, replacing `ToggleWorldMap`, or
hiding `WorldMapFrame` from our code are each outside or at the edge of it.

---

## Ten facts to probe at run time before building on them

1. Whether hiding `WorldMapFrame` from a `HookScript("OnShow")` / `hooksecurefunc("ToggleWorldMap")` (and showing ours) works in and out of combat on Forever without "action blocked" or taint of the map / quest log (and in gamepad mode, where Questie says addon-opened logs crash Forever).
2. Whether `ToggleWorldMap`, `ToggleQuestLog`, `QuestMapFrame`, `QuestMapFrame_OpenToQuestDetails` exist as globals on Forever (never surveyed; PLAN 2.3 names only `QuestMapFrame` from Blizzard's source).
3. `GetBindingKey("TOGGLEWORLDMAP")` / `("TOGGLEQUESTLOG")` answer with the owner's keys, and `SetOverrideBindingClick` to a button of ours takes M and L out of combat (and what happens when combat starts while it is set).
4. Which micro buttons exist (`QuestLogMicroButton`, a world map micro button, EllesmereUI's replacements on the owner's install) and whether a `HookScript("OnClick")` on them sees every opening.
5. Whether Forever's `AllowedWhenUntainted` predicate (on `C_QuestLog.AddQuestWatch`, `C_SuperTrack.*`, `C_Map.SetUserWaypoint`, `C_QuestLog.GetQuestsOnMap`, `C_DeathInfo.GetCorpseMapPosition`) blocks or degrades calls from addon code (secret values), and whether `QuestLogPushQuest` / `C_QuestLog.AbandonQuest` work from an addon click.
6. U9 for pins: frames of ours on `WorldMapFrame:GetCanvas()` place right and cause no taint (the owner saw the map work with Candle loaded, but no pin was placed).
7. The quest cap: `C_QuestLog.GetMaxNumQuestsCanAccept()` / `C_QuestLog.GetMaxNumQuests()` value on Forever.
8. `C_QuestLog.GetQuestsOnMap` and the `QuestPOIBlob` data: which quests get the game's own POIs on Forever (57 blob rows suggest a few dozen new quests only).
9. Party and death positions: `C_Map.GetPlayerMapPosition(map, "party1")` returns positions in the open world on Forever; `C_DeathInfo.GetCorpseMapPosition` / `GetGraveyardsForMap` exist; `C_AreaPoiInfo.GetAreaPOIForMap` returns the towns / entrances.
10. `GetPlayerFacing()` returns a value (Candle's arrow, 2026-11-19, not yet seen) and `GetQuestLogSpecialItemInfo(logIndex)` returns quest items so a secure item button can be built out of combat.
