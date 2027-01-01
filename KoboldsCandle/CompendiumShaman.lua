-- Studio Shaman, trait tree 1082. The 50 base spells and rank limits are from
-- kobold-db/out/rows/talent.jsonl. Tree placement, route IDs, linked spell IDs
-- and summaries follow prototype/review/shaman-talents.js. A trait with multiple
-- points may have only one spell. Old ranks past a trait's cap remain reachable
-- by their original links, never as invented ranks on the new trait.
local NS=KoboldsCandleNS
local D=NS.WikiClassData
local T={}
NS.CompendiumShaman=T

local nodes={}
-- These file IDs match the spells attached to tree 1082 in build 71542.
local function node(tree,id,x,y,name,icon,cap,spells,text)
  nodes[#nodes+1]={id=id,tree=tree,x=x,y=y,name=name,icon=icon,max_rank=cap,
    spell=spells[1],spells=spells,text=text,studio=true}
end
node(261,564,1,0,"Convection",136116,5,{16039,16109,16110,16111,16112},
  "Shocks, Lightning Bolt and Chain Lightning cost 2% less mana per point.")
node(261,563,2,0,"Concussion",136026,5,{16035,16105,16106,16107,16108},
  "Lightning Bolt, Chain Lightning and Earth Shock deal 1% more damage per point.")
node(261,1645,0,1,"Elemental Devastation",135791,3,{30160,29179,29180},
  "Critical hits with direct damage spells improve melee critical chance.")
node(261,575,1,1,"Reverberation",135850,5,{16040,16113,16114,16115,16116},
  "Reduces Shock cooldowns by 0.2 seconds per point.")
node(261,721,2,1,"Elemental Alacrity",135990,3,{16578,16579,16580},
  "Shortens Lightning Bolt and Chain Lightning casts by 0.17, 0.33 or 0.5 seconds.")
node(261,561,3,1,"Call of Flame",135817,3,{16038,16160,16161},
  "Each point adds 5% damage to fire totems, Flame Shock and Fire Nova and 3 seconds to Flame Shock.")
node(261,574,0,2,"Elemental Focus",136170,1,{16164},
  "Elemental damage spells can trigger Clearcasting.")
node(261,1640,1,2,"Elemental Warding",136094,3,{28996,28997,28998},
  "Reduces incoming Fire, Frost and Nature damage.")
node(261,567,0,3,"Trial by Fire",135824,2,{16086,16544},
  "Each point adds 10% Fire Nova damage, cuts its cooldown by 2 seconds and extends Magma Totem by 10 seconds.")
node(261,1642,1,3,"Eye of the Storm",136032,3,{29062,29064,29065},
  "Helps you keep casting Lightning Bolt and Chain Lightning when hit.")
node(261,129422,3,3,"Earthbound",136100,1,{1222988},
  "Earthbind Totem immobilizes nearby enemies when placed.")
node(261,1641,0,4,"Elemental Reach",136099,2,{28999,29000},
  "Each point adds 3 yards to Lightning Bolt, Chain Lightning and Fire Nova.")
node(261,129420,1,4,"Call of Thunder",136014,1,{16120},
  "Lightning Bolt and Chain Lightning cost 50% less mana and gain 5% critical chance.")
node(261,129419,2,4,"Lightning Overload",136050,3,{408438},
  "Each point gives Lightning Bolt and Chain Lightning a 10% chance to cast again for half damage at no cost.")
node(261,565,2,5,"Elemental Fury",135830,5,{16089},
  "Increases bonus critical damage from elemental spells and fire totems.")
node(261,573,1,6,"Lightning Mastery",136111,1,{16166},
  "For 15 seconds, Lightning Bolt casts 0.5 seconds faster and Chain Lightning has no cooldown.")
node(263,572,0,0,"Earth's Grasp",136097,2,{16043,16130},
  "Improves Stoneclaw Totem health and Earthbind Totem radius.")
node(263,613,1,0,"Thundering Strikes",132325,5,{16255,16302,16303,16304,16305},
  "Increases the critical chance of spells and attacks.")
node(263,614,2,0,"Ancestral Knowledge",136162,5,{17485,17486,17487,17488,17489},
  "Increases Intellect.")
node(263,609,0,1,"Guardian Totems",136098,2,{16258,16293},
  "Strengthens Stoneskin and Windwall Totems.")
node(263,129415,1,1,"Mental Dexterity",136055,3,{415140},
  "Adds attack power based on your Intellect.")
node(263,607,2,1,"Improved Lightning Shield",136051,3,{16261,16290,16291},
  "Increases damage from Lightning Shield orbs.")
node(263,611,0,2,"Elemental Weapons",135814,3,{16266,29079,29080},
  "Improves elemental weapon enchantments.")
node(263,129409,2,2,"Shamanistic Focus",136027,1,{1223030},
  "Shocks and Lightning Shield cost 45% less mana.")
node(263,601,3,2,"Anticipation",136056,3,{16254,16271,16272},
  "Increases your chance to dodge.")
node(263,615,0,3,"Toughness",135892,5,{16252,16306,16307,16308,16309},
  "Increases Stamina.")
node(263,602,1,3,"Flurry",132152,5,{16256,16281,16282,16283,16284},
  "Melee critical strikes speed up your next swings.")
node(263,901,2,3,"Stormstrike",132314,1,{17364},
  "Your next Lightning Bolt, Chain Lightning or Earth Shock against this target deals 20% more damage within 12 seconds.")
node(263,605,3,3,"Improved Ghost Wolf",136095,2,{16262,16287},
  "Shortens the cast time of Ghost Wolf.")
node(263,616,0,4,"Spirit Weapons",132269,1,{16268},
  "Lets you parry melee attacks and reduces threat.")
node(263,129404,1,4,"Mental Quickness",136090,2,{30812},
  "Adds 15% or 30% of your Intellect to spell damage and healing.")
node(263,129402,2,4,"Improved Stormstrike",237581,2,{1223031},
  "Stormstrike can grant mana regeneration while casting.")
node(263,129401,2,5,"Maelstrom Weapon",237584,5,{408498},
  "Up to 5 stacks. Each cuts Lightning Bolt cast time and mana by 20% and adds 3% damage per talent point.")
node(263,129400,1,6,"Rage of the Farseer",136012,1,{425336},
  "Increases attack speed by 30% for 25 seconds.")
node(262,586,1,0,"Improved Healing Wave",136052,5,{16182,16226,16227,16228,16229},
  "Shortens Healing Wave casts by 0.1 seconds per point.")
node(262,593,2,0,"Tidal Focus",135859,5,{16179,16214,16215,16216,16217},
  "Each point reduces healing mana costs by 2% and adds 1% hit chance.")
node(262,129394,0,1,"Mindfulness",136090,3,{1223033},
  "Allows some mana regeneration to continue while casting.")
node(262,1646,1,1,"Natural Grace",136041,3,{29187,29189,29191},
  "Reduces threat from your spells.")
node(262,595,2,1,"Totemic Focus",136057,5,{16173,16222,16223,16224,16225},
  "Reduces the mana cost of summoning and moving totems.")
node(262,589,3,1,"Improved Reincarnation",136080,2,{16184,16209},
  "Shortens the cooldown of Reincarnation and improves recovery.")
node(262,581,0,2,"Ancestral Healing",136109,3,{16176,16235,16240},
  "Critical heals temporarily increase the target’s armor.")
node(262,587,1,2,"Healing Focus",136043,3,{16181,16230,16232},
  "Helps you keep casting heals without delays when you take damage.")
node(262,129392,2,2,"Water Shield",132315,1,{408510},
  "Hits taken or spell criticals can consume a globe to restore 2% of your maximum mana.")
node(262,594,0,3,"Tidal Mastery",136107,5,{16194,16218,16219,16220,16221},
  "Increases the critical chance of healing spells.")
node(262,588,1,3,"Restorative Totems",136053,5,{16187,16205,16206,16207,16208},
  "Strengthens Mana Spring and Healing Stream Totems.")
node(262,590,2,3,"Mana Tide Totem",135861,1,{16190},
  "Summons a totem that restores mana to nearby party members.")
node(262,1648,1,4,"Healing Way",136044,3,{29206,29205,29202},
  "Healing Wave restores 8%, 17% or 25% more health.")
node(262,591,2,4,"Nature's Swiftness",136076,1,{16188},
  "Makes your next Nature spell with a cast time under 10 seconds instant.")
node(262,592,2,5,"Purification",135865,5,{16178,16210,16211,16212,16213},
  "Each point adds 2% healing and shortens Healing Wave and Chain Heal casts by 0.1 seconds.")
node(262,129384,1,6,"Riptide",252995,1,{408521},
  "Heals over time. Chain Heal restores 50% more when cast directly on the target.")

-- Keep the raw records independent of client visibility and the Wiki cache.
function T.talents(cid,tree,legacy)
  if legacy then return D.talents(cid,tree) end
  if tonumber(cid)~=7 then return D.currentTalents(cid,tree) end
  local trees={}
  for _,t in ipairs(D.trees(7)) do trees[t.id]=t end
  local rows={}
  for _,r in ipairs(nodes) do
    local tab=trees[r.tree]
    if tab and (tree==nil or r.tree==tonumber(tree)) and not NS.Wiki.hidden("spell",r.spell) then
      local row={}
      for k,v in pairs(r) do row[k]=v end
      row.order,row.treeName=tab.order or 0,tab.name
      rows[#rows+1]=row
    end
  end
  return rows
end

local function lookup(rows,id,spell)
  for _,t in ipairs(rows) do
    if t.id==id then
      if not spell then return t end
      for _,s in ipairs(t.spells or {}) do if s==spell then return t end end
    end
  end
end
function T.resolve(cid,id,spell)
  if spell~=nil and (not tonumber(spell) or NS.Wiki.hidden("spell",tonumber(spell))) then return end
  local t=lookup(T.talents(cid),tonumber(id),tonumber(spell))
  if t then return t end
  local old=lookup(D.talents(cid),tonumber(id),tonumber(spell))
  if old then return old,true end
end
