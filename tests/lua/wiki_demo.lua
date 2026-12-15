-- The Compendium's demo page kind "demo" (ticket M1-035), for the tests and the picture scenes ONLY: never in the
-- addon. A full made-up page model shaped like the HTML prototype's creature page (docs/work/kobolds-compendium/
-- prototype/tools/shots/creatures_1.png): title and kind tag, sub line, lead, fact lines with an empty value, a linked
-- fact, sections (a list, a text, an empty one), the info box with a picture slot and grouped rows (one linked, two
-- empty), the footnote. Nothing here is read from the data or seen in game.
-- The review of M1-035 added pages for the model's later parts, each shaped like a prototype shot:
--   id 2  an item (items_1.png): the title in its quality's colour with the item's icon, a fact with an icon and a
--         link that carries a variant
--   id 3  a class (classes_1.png): tabs in the header with counts, the class icon, a spell list with icons
--   id 4  a faction (rep_1.png): tabs in the body, quest links with a variant, an item list with icons and qualities
--   id 5  a boss (dungeons_2.png): a floor picker above the map block (the choice kept by Wiki.pick), a portrait
--   local demo = dofile(<tests/lua>/wiki_demo.lua)
--   demo.register(NS)        registers "demo" (id 1: the creature; id 2: a short page) in section "creatures"
--   demo.DROPS               the made-up drop rows
local demo = {}

demo.DROPS = {
  { "Runecloth", 35, "F", "common", 400, 1 }, { "Alterac Swiss", 5.1, "F", "uncommon", 200, 1 },
  { "Major Healing Potion", 2.9, "F", "rare", 1000, 1 }, { "Major Mana Potion", 1.4, "F", "rare", 1500, 1 },
  { "Star Ruby", 0.1, "F", "very rare", 5000, 2 }, { "Morning Glory Dew", 2.2, "~", "rare", 200, 1 },
  { "Formula: Enchant Weapon - Crusader", 0.75, "~", "very rare", 7500, 2 }, { "Scroll of Spirit IV", 0.48, "~", "very rare", 100, 1 },
  { "Scroll of Protection IV", 0.44, "~", "very rare", 100, 1 }, { "Scroll of Stamina IV", 0.34, "~", "very rare", 112, 1 },
  { "Scroll of Intellect IV", 0.3, "~", "very rare", 112, 1 }, { "Scroll of Agility IV", 0.16, "~", "very rare", 125, 1 },
  { "Scroll of Strength IV", 0.14, "~", "very rare", 125, 1 }, { "Thorium Lockbox", 0.12, "~", "very rare", 375, 2 },
  { "Traveler's Backpack", 0.06, "~", "very rare", 8750, 2 },
}

local function rows(n)
  local out = {}
  for i = 1, n do
    local d = demo.DROPS[i] or { "Made-up drop " .. i, 0.05 / (i - 14), "~", "very rare", i * 13, 1 }
    out[i] = { id = 9000 + i, name = d[1], chance = d[2], src = d[3], rarity = d[4], price = d[5], q = d[6] }
  end
  return out
end

demo.SPELLS = { { "Conjure Water", "Arcane", "4 to 50", 6 }, { "Frostbolt", "Frost", "4 to 56", 10 },
  { "Comprehend Scroll", "Physical", "6", 1 }, { "Conjure Food", "Arcane", "6 to 52", 6 }, { "Fire Blast", "Fire", "6 to 54", 7 },
  { "Fireball", "Fire", "6 to 60", 10 }, { "Arcane Missiles", "Arcane", "8 to 56", 7 }, { "Polymorph", "Arcane", "8 to 60", 4 } }

function demo.class(K)
  local spells = {}
  for i, s in ipairs(demo.SPELLS) do
    -- odd rows a spell id (the client's texture; none in the stand-ins: a blank square), even rows a file path
    spells[i] = { id = 100 + i, name = s[1], school = s[2], levels = s[3], ranks = s[4],
      icon = (i % 2 == 0) and "Interface\\Icons\\Spell_Frost_FrostBolt02" or { spell = 100 + i } }
  end
  local list = { title = "Spells its trainers teach", kind = "list", limit = 15, rows = spells,
    columns = { { key = "name", title = "Spell", kind = "link", min = 160, flex = 1, withIcon = true },
      { key = "school", title = "School", width = 80 }, { key = "levels", title = "Levels", width = 70, align = "RIGHT" },
      { key = "ranks", title = "Ranks", kind = "number", width = 50 } },
    link = function(r) return { kind = "demoSpell", id = r.id, variant = "rank1" } end }
  return { title = "Mage", tag = "Class", icon = { key = "class:8" },
    sub = "Resource mana \194\183 40 spells in 164 lessons \194\183 49 talents in 3 trees", tabsAt = "head",
    tabs = {
      { key = "overview", label = "Overview", sections = function() return {
        { title = "About", kind = "text", text = "The Mage is one of the 9 classes in the database. A made-up line for the demo." },
        list } end },
      { key = "spells", label = "Spells", count = 40, sections = { list } },
      { key = "talents", label = "Talents", count = 49, sections = { { title = "Talents", kind = "empty" } } },
      { key = "trainers", label = "Trainers", count = 19 },
    },
    infobox = { groups = { { title = "The class", rows = { { "Resource", "Mana" }, { "Armour taught", nil } } },
      { title = "Learning", rows = { { "Spells", 40 }, { "Talents", 49 },
        { label = "Trainers", value = "19", link = { kind = "demo", id = 1 }, icon = { key = "class:8" } } } } } },
  }
end

function demo.faction(K)
  local quests, items = {}, {}
  local QN = { "The Argent Emissary", "A Righteous Cause", "The Cult of the Damned", "Remnants of War", "Bandarion Keep",
    "In Search of Thaelrid", "Twilight Falls", "Sceptre of Light" }
  for i, n in ipairs(QN) do quests[i] = { id = 500 + i, name = n, level = 10 + i * 3, rep = 150 } end
  local IN = { { "Argent Defender", 3 }, { "Argent Avenger", 3 }, { "Seal of the Dawn", 4 }, { "Rune of the Dawn", 4 },
    { "Argent Dawn Commission", 2 }, { "Light Leather", 1 }, { "Linen Scraps", 0 } }
  for i, x in ipairs(IN) do items[i] = { id = 9100 + i, name = x[1], quality = x[2] } end
  return { title = "Argent Dawn", tag = "Faction", icon = "Interface\\Icons\\INV_Misc_Token_ArgentDawn",
    sub = "Horde and Alliance",
    lead = "An organization focused on protecting Azeroth from the Scourge (a made-up line).",
    tabs = {
      { key = "quests", label = "Quests", count = 115, sections = { { kind = "list", limit = 15, rows = quests,
        columns = { { key = "name", title = "Quest", kind = "link", min = 200, flex = 1 },
          { key = "level", title = "Level", kind = "number", width = 50 }, { key = "rep", title = "Reputation", kind = "number", width = 80 } },
        link = function(r) return { kind = "demo", id = 1, variant = "horde" } end } } },
      { key = "items", label = "Items", count = 23, sections = { { kind = "list", limit = 15, rows = items,
        columns = { { key = "name", title = "Item", kind = "link", min = 200, flex = 1,
          withIcon = function(r) return { item = r.id } end, quality = true } },
        link = function(r) return { kind = "demo", id = 2 } end } } },
      { key = "vendors", label = "Vendors", count = 3, sections = { { title = "Vendors", kind = "empty" } } },
    },
    infobox = { groups = { { rows = { { "Side", "Horde and Alliance" }, { "Starts at", "Neutral (200)" },
      { "Reputation a kill", nil }, { "Faction id", 529 } } } } },
  }
end

demo.FLOORS = { "1", "2", "3", "4" }
function demo.boss(K, ctx)
  local floor = (ctx and ctx.picks and ctx.picks.floor) or "1"
  local abil = {}
  for i, a in ipairs({ { "Curse of the Darkmaster", "Physical", "2 s" }, { "Shadow Portal", "Physical", "1 s" },
    { "Shadow Shield", "Shadow", "instant" } }) do
    abil[i] = { id = 300 + i, name = a[1], school = a[2], cast = a[3], icon = { spell = 300 + i } }
  end
  return { title = "Darkmaster Gandling", tag = "Boss", sub = "Scholomance \194\183 boss 14 of 14 \194\183 level 61",
    lead = "Darkmaster Gandling is boss 14 of 14 in Scholomance, a dungeon in Western Plaguelands.",
    sections = {
      { kind = "map", map = { zone = "Scholomance", floor = floor, x = 61.2, y = 44.8 }, height = 200,
        picker = { name = "floor", label = "Floor", options = demo.FLOORS } },
      { title = "Abilities", kind = "list", limit = 15, rows = abil,
        columns = { { key = "name", title = "Ability", min = 160, flex = 1, withIcon = true },
          { key = "school", title = "School", width = 80 }, { key = "cast", title = "Cast", width = 60, align = "RIGHT" } } },
    },
    infobox = { portrait = "Interface\\Icons\\INV_Misc_Head_Undead_01",
      groups = { { title = "Boss", rows = { { label = "Dungeon", value = "Scholomance", link = { kind = "demo", id = 1, variant = "heroic" } },
        { "Order", "14 of 14" }, { "Level", "61" }, { "Place", "floor " .. floor } } },
        { title = "Fight", rows = { { "Health", "89,919" }, { "Damage", nil } } } } },
  }
end

function demo.model(id, NS, ctx)
  local K = NS.Skin
  if id == 2 then
    return { title = "Alterac Swiss", tag = "Item", sub = "Trade good \194\183 cheese", quality = 2, icon = { item = 9002 },
      lead = "Alterac Swiss is a cheese sold by innkeepers and dropped by many humanoids.",
      facts = { { { "Sells for", "2s" }, { "Stack", "20" } },
        { { label = "Dropped by", value = "Scarlet Spellbinder", link = { kind = "demo", id = 1, variant = "elite" },
            icon = "Interface\\Icons\\INV_Misc_Head_Human_01" } },
        { { label = "Made into", value = "Cheese Platter", link = { kind = "demo", id = 2, quality = 3 }, icon = { item = 9003 } } } } }
  end
  if id == 3 then return demo.class(K) end
  if id == 4 then return demo.faction(K) end
  if id == 5 then return demo.boss(K, ctx) end
  return {
    title = "Scarlet Spellbinder", tag = "Monster", sub = "Level 57 to 58 \194\183 Western Plaguelands",
    lead = "Scarlet Spellbinder is a level 57 to 58 creature found in Western Plaguelands.",
    facts = {
      { { "Health, mana, melee and XP", nil } },
      { { "Armour", "~ 1,742" }, { "Resistances", "~ none" }, { "Respawn", "~ 315 s" } },
      { { label = "Zone", value = "Western Plaguelands", link = { kind = "place", id = 1422 } } },
    },
    sections = {
      { title = "Abilities", kind = "empty", what = "abilities" },
      { title = "Drops", kind = "list", limit = 15, rows = rows(108),
        columns = {
          { key = "name", title = "Item", kind = "link", min = 200, flex = 1,
            withIcon = function(r) return { item = r.id } end, quality = function(r) return r.q end },
          { key = "chance", title = "Chance", kind = "number", width = 64,
            format = function(v) return (v >= 1 and (string.format("%.1f", v):gsub("%.0$", "")) or string.format("%.2g", v)) .. "%" end },
          { key = "src", title = "", kind = "source", width = 16, sortable = false,
            marks = { F = "a WoW Forever source without a count", ["~"] = "the original game's number" } },
          { key = "rarity", title = "", min = 80, flex = 0.3, drop = 1 },
          { key = "price", title = "Sells for", kind = "money", width = 80 },
        },
        expandText = function(t) return "show all " .. t .. " drops" end,
        link = function(r) return { kind = "demo", id = 2 } end },
      { title = "Notes", kind = "text", text = "Stands in pairs near the Scarlet camps; a made-up line for the demo." },
    },
    infobox = {
      picture = { zone = "Western Plaguelands", x = 55.4, y = 34.3 },
      groups = {
        { title = "Reaction", rows = { { "Horde", "not friendly" }, { "Alliance", "not friendly" } } },
        { title = "About", rows = { { "Level", "57 to 58" }, { "Rank", "normal" }, { "Seen in Forever", nil } } },
        { title = "Where", rows = { { label = "Zone", value = "Western Plaguelands", link = { kind = "place", id = 1422 } },
          { "Near", "" }, { "Coordinates", "55.4, 34.3" } } },
        { title = "Does", rows = { { "Quests", "none" }, { "Sells", "nothing" }, { "Drops", "108 items" } } },
      },
    },
    notes = { "~ armour, resistances and respawn time as the original game had them, not yet seen in WoW Forever.",
      "F a WoW Forever number with no count." },
  }
end

function demo.register(NS)
  return NS.Wiki.register("demo", {
    section = "creatures",
    title = function(id)
      return ({ [2] = "Alterac Swiss", [3] = "Mage", [4] = "Argent Dawn", [5] = "Darkmaster Gandling" })[id] or "Scarlet Spellbinder"
    end,
    crumbs = function(id)
      if id == 2 then return {} end
      if id == 5 then return { { "Scholomance", "demo", 1, "heroic" } } end      -- a crumb that carries a variant
      return { { "Monsters" } }
    end,
    build = function(id, variant, ctx) return demo.model(id, NS, ctx) end,
    -- lines under "NPCs and monsters" in the tree: kinds no ticket has built, so each opens the placeholder page
    children = { { title = "Everything", kind = "demoAll" }, { title = "Monsters", kind = "demoMonsters" },
      { title = "Rares and bosses", kind = "demoRares" } },
  })
end

return demo
