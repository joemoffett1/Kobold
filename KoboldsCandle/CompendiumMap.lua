-- Keep map navigation in the live Hub. Its visit owns camera, selection, log and shelf filters.
local NS = KoboldsCandleNS
local Map = {}
NS.CompendiumMap = Map

function Map.enabled()
  return NS.Redesign and NS.Redesign.enabled() and NS.Hub.on() and NS.Hub.liveMap()
end

-- A log heading may be free text from the client. Only a known key is a link.
function Map.zoneLink(key)
  if not (key and Map.enabled()) then return end
  local P=NS.WikiPlaceData
  if P and not P.hidden(key) and P.zone(key) then return {kind="place",id=P.idOf(key)} end
end

local function location(row)
  local key=(row.at and row.at.zone) or NS.Window.state.zone
  local zone=Map.zoneLink(key)
  local P=NS.WikiPlaceData
  if not (zone and type(row.where)=="string" and row.where~="") then return end
  local name=row.where:gsub("^near ","")
  local map=P.zone(key).map
  if not map then return end
  if P.town(map,name) or P.subArea(key,name) then
    zone.variant=name
    return zone
  end
  -- A hub lacking a place name is labelled after the busiest local giver.
  -- Resolve only on demand and never guess between same-name contacts.
  if name~=row.where then
    local match
    for _,hub in ipairs(NS.Model.hubs(key,NS.env().side)) do
      if hub.name==row.where and not hub.named then
        for _,giver in ipairs(hub.givers) do
          if giver.name==name then
            if match then return end
            local kind=giver.kind=="npc" and "person" or "object"
            if NS.Wiki.hidden(kind=="person" and "creature" or "object",giver.id) then return end
            match={kind=kind,id=giver.id,name=name}
          end
        end
      end
    end
    return match
  end
end

-- Resolve only on a shelf click. Painting and scrolling do not need to fetch
-- the starter records for every available quest.
function Map.shelfLink(row, key)
  if not Map.enabled() or row.kind ~= "quest" then return end
  if key == "where" then return location(row)
  elseif key == "rep" then
    local changes = row.rep and row.rep.changes
    if not (changes and changes[1]) then return end
    -- Same leading faction as HubCardsData.repText, including losses only.
    local lead = changes[1].amount > 0 and changes[1] or changes[#changes]
    if NS.CompendiumReputation.allowed(lead.faction) and not NS.Wiki.hidden("faction", lead.faction) then
      return {kind="faction", id=lead.faction}
    end
  elseif key == "from" and row.from then
    local env = NS.env()
    local quest = NS.DB.quest(row.id, env.side)
    if not quest then return end
    local match
    for _, giver in ipairs(NS.WikiQuest.people(quest.starts, env)) do
      if giver.name == row.from then
        if match then return end -- ambiguous names keep the quest action
        if giver.kind == "npc" and giver.link then
          match = {kind="person", id=giver.id, variant=NS.Window.state.zone}
        elseif giver.kind == "object" and not NS.Wiki.hidden("object", giver.id) then
          match = {kind="object", id=giver.id}
        else
          match = giver.link
        end
      end
    end
    return match
  end
end

function Map.open(zone, quest)
  if not Map.enabled() then return false end
  if type(zone) == "number" then zone = "m" .. zone end
  if zone ~= nil and (type(zone) ~= "string" or not NS.DB.zone(zone, NS.env().side)) then return false end
  if quest ~= nil then
    if type(quest) ~= "number" or quest <= 0 or quest % 1 ~= 0 then return false end
    -- The live log may contain a quest newer than the packaged catalog.
    local env = NS.env()
    if not (env.log and env.log[quest]) and
       (NS.Wiki.hidden("quest", quest, env) or not NS.DB.quest(quest, env.side)) then return false end
  end
  if not NS.Hub.go("hub", zone) then return false end
  local state = NS.Window.state
  -- An explicit Quest map request should expose the log, even if the last
  -- visit left a creature beside this same map. Normal Back bypasses this
  -- entry point and continues to restore the previous selection and filters.
  if NS.Hub.selected() then NS.Hub.select(nil) end
  if NS.Hub.tab() ~= "boss" then NS.Hub.setTab("take") end
  if quest then
    -- Some objectives lack positions. Show the quest without making up a pin or moving the camera.
    state:openQuest(quest)
    return state.sel == quest and state.open == true
  end
  if state.open then state:back() end
  return true
end

-- The side page can carry a local marker set. Copy the pick so the
-- shelf's cached creature never acquires a quest-log Back action.
function Map.beside(id, name)
  if not id or not Map.enabled() or NS.Wiki.hidden("creature", id) then return false end
  local st = NS.Window.state
  local localRow = NS.HubShelfData.creatureAt(id, st.zone)
  local pick = {kind="creature", id=id, name=name, link={kind="creature", id=id}}
  for k,v in pairs(localRow or {}) do pick[k]=v end
  pick.fromQuestLog = true
  if st.open then st:back() end
  NS.Hub.select(pick)
  return true
end

-- Back inside the map is the panel's own "Your quests" first, then normal Hub history.
function Map.back(move)
  local st = NS.Window and NS.Window.state
  if not (st and Map.enabled()) then return false end
  if st.open then
    if move then st:back() end
    return true
  end
  local pick = NS.Hub.selected()
  if not (pick and pick.fromQuestLog) then return false end
  if move then NS.Hub.select(nil) end
  return true
end

-- BEGIN GENERATED MAILBOXES
-- QuestieDB Forever 05524aea41ad5189ea65738efa94297ecd2dbf87 (GPLv3), see NOTICE.md.
-- Adapted 2026-12-21 with tools/compendium_mailboxes.py. Partial coverage, local percentages.
NS.CompendiumMailboxes = {
  [1411] = { { x = 51.9, y = 42.15 } },
  [1412] = { { x = 33.83, y = 21.9 }, { x = 46.25, y = 63.5 } },
  [1413] = { { x = 45.08, y = 58.67 }, { x = 62.16, y = 39.19 }, { x = 52.03, y = 30.43 } },
  [1416] = { { x = 12.79, y = 52.68 }, { x = 15.42, y = 63.14 }, { x = 20.73, y = 64.53 }, { x = 20.81, y = 65.89 }, { x = 19.14, y = 73.77 }, { x = 17.87, y = 71.4 }, { x = 18.48, y = 61.73 }, { x = 15.03, y = 69.48 }, { x = 13.05, y = 63.92 }, { x = 14.28, y = 66.83 }, { x = 12.63, y = 67.96 }, { x = 18.86, y = 66.29 }, { x = 18.03, y = 64.75 } },
  [1417] = { { x = 73.86, y = 33.11 } },
  [1418] = { { x = 3.83, y = 47.3 } },
  [1419] = { { x = 64.06, y = 19.22 } },
  [1420] = { { x = 61.5, y = 53.08 } },
  [1421] = { { x = 43.41, y = 41.52 } },
  [1423] = { { x = 71.18, y = 48.91 } },
  [1424] = { { x = 50.35, y = 58.66 }, { x = 62.37, y = 19.8 } },
  [1425] = { { x = 78.84, y = 80.5 }, { x = 14.04, y = 45.7 } },
  [1426] = { { x = 47.02, y = 52.58 } },
  [1429] = { { x = 42.92, y = 65.52 } },
  [1431] = { { x = 73.73, y = 46.1 } },
  [1432] = { { x = 34.82, y = 47.73 } },
  [1433] = { { x = 21.32, y = 46.51 } },
  [1434] = { { x = 27.28, y = 77.48 }, { x = 26.7, y = 76.42 }, { x = 32.52, y = 28.65 } },
  [1435] = { { x = 45.44, y = 55.14 } },
  [1436] = { { x = 53.1, y = 53.34 } },
  [1437] = { { x = 10.86, y = 59.72 } },
  [1438] = { { x = 56.12, y = 58.43 } },
  [1439] = { { x = 37.32, y = 43.73 } },
  [1440] = { { x = 73.63, y = 60.89 }, { x = 36.33, y = 50.22 } },
  [1441] = { { x = 45.85, y = 51.06 } },
  [1442] = { { x = 36.02, y = 7.21 }, { x = 48.01, y = 61.14 } },
  [1443] = { { x = 24.79, y = 68.76 }, { x = 65.43, y = 6.8 } },
  [1444] = { { x = 74.88, y = 44 }, { x = 31.26, y = 43.8 } },
  [1445] = { { x = 65.96, y = 45.29 } },
  [1446] = { { x = 52.33, y = 27.81 } },
  [1451] = { { x = 51.75, y = 37.97 } },
  [1452] = { { x = 61.28, y = 38.62 } },
  [1453] = { { x = 61.75, y = 75.92 }, { x = 36.85, y = 68.98 }, { x = 50.62, y = 89.57 }, { x = 74.55, y = 55.54 }, { x = 66.74, y = 65.17 }, { x = 61.43, y = 43.58 }, { x = 67.48, y = 49.95 }, { x = 60.81, y = 50.6 }, { x = 54.59, y = 63.05 }, { x = 57.32, y = 71.89 }, { x = 51, y = 70.6 }, { x = 37.85, y = 34.58 }, { x = 45.66, y = 54.2 }, { x = 40.89, y = 62.14 }, { x = 49.75, y = 86.95 }, { x = 54.69, y = 57.43 }, { x = 72.35, y = 69.13 }, { x = 64.57, y = 37.21 }, { x = 75.74, y = 64.39 }, { x = 72.68, y = 48.61 }, { x = 62.38, y = 74.68 }, { x = 61.69, y = 70.61 }, { x = 30.19, y = 25.69 }, { x = 30.24, y = 49.33 } },
  [1454] = { { x = 50.81, y = 70.39 }, { x = 62.14, y = 40.45 }, { x = 49.53, y = 71.37 }, { x = 51.69, y = 46.82 }, { x = 45.43, y = 54 }, { x = 60.65, y = 55.46 }, { x = 51.63, y = 59.08 }, { x = 48.25, y = 37.7 }, { x = 81.36, y = 21.25 }, { x = 38.17, y = 74.88 }, { x = 53.44, y = 65.78 } },
  [1455] = { { x = 72.08, y = 49.11 }, { x = 32.94, y = 64.89 }, { x = 21.15, y = 52.81 }, { x = 70.9, y = 72.11 } },
  [1456] = { { x = 45.23, y = 59.4 } },
  [1457] = { { x = 58.92, y = 55.71 }, { x = 41.63, y = 41.85 } },
  [1458] = { { x = 67.89, y = 38.45 }, { x = 66.4, y = 50.04 }, { x = 69.91, y = 36.64 }, { x = 62.07, y = 36.69 }, { x = 61.98, y = 51.36 }, { x = 69.88, y = 51.42 }, { x = 71.58, y = 61.46 } },
  [2521] = { { x = 58.22, y = 76.45 }, { x = 62.25, y = 73.74 }, { x = 43.36, y = 44.19 } },
}
-- END GENERATED MAILBOXES

return Map
