-- Rank descriptions are unmodified client effects, never a second simulation.
-- Use only known template fields. Never evaluate export expressions as Lua.
local NS=KoboldsCandleNS
local D={}
NS.CompendiumDescription=D
local abs,round=math.abs,function(n) return math.floor(n+.5) end

-- Descriptive alternatives for expressions requiring character state or
-- non-exported spell-specific variables. Based on spell_text.description.
local descriptions={
  [8737]="Allows the wearer to equip mail armor.",
  [556]="Returns you to your home location. Speak to an innkeeper to change it.",
  [8024]="Imbues your weapon with fire. Slower weapons deal more Fire damage per hit.",
  [8227]="Summons a totem that enchants nearby allies' main-hand weapons with Fire damage based on weapon speed.",
  [8512]="Summons a totem that gives nearby allies' main-hand hits a chance to grant an extra attack with bonus attack power.",
  [16166]="For 15 seconds, Lightning Bolt casts 0.5 seconds faster and Chain Lightning has no cooldown.",
  [1454]="Converts health into mana. Spirit increases the amount converted.",
  [18708]="Your next Imp, Voidwalker, Succubus, Incubus or Felhunter summon casts 5.5 seconds faster and costs 50% less mana.",
  -- The three Oath effects have zero base points. The calculator displays
  -- their level-scaled caps together instead of expanding zeroes as heals.
  [1328548]="Protect one ally for 1 hour. Your Holy Light, Flash of Light and Holy Shock heal that ally for more based on your level.",
  [703]="Attack from stealth behind the target to cause bleeding and gain a combo point. Attack power increases bleed damage.",
  [1943]="A finishing move that causes bleeding. Combo points extend its duration and attack power increases damage.",
  [2098]="Finishing strike that deals more damage with each combo point and scales with attack power.",
  [5171]="Finishing move that increases melee attack speed. Additional combo points extend its duration.",
  [8647]="Finishing move that reduces armor. More combo points remove more armor.",
  [9492]="A finishing move that causes bleeding. Damage increases with combo points and attack power.",
  [1328618]="Finishing bite that converts combo points and extra energy into damage.",
  [1238122]="In Bear or Dire Bear Form, charge an enemy to immobilize and interrupt for 4 sec. In Cat Form, leap behind them.",
  [1322605]="Converts 55% of base mana into 40 Energy in Cat Form. Shapeshifting cost reductions apply.",
  [1325756]="Marks the target and stores a share of your attack damage based on combo points.",
  [5308]="Attempts to finish off an enemy at 20% health or less. Extra rage increases damage.",
  [1277325]="Sacrifices health over time to gain mana. Spirit increases the mana gained.",
  [6143]="Absorbs Frost damage. Frost Warding can also negate Frost spells.",
  [13031]="Absorbs damage, increases Frost damage and prevents casting time lost from taking damage while the shield lasts.",
  [1240826]="Heals when the target takes damage or receives non-periodic healing, then jumps to a nearby party or raid member.",
  [20154]="Grants additional Holy damage on melee attacks. Only one seal can be active at a time.",
  [20915]="Gives melee attacks a chance to deal additional Holy damage based on weapon damage.",
  [402927]="After killing a non-trivial enemy, strike the target and restore a portion of your maximum health.",
  [6572]="Counterattacks for damage based on attack power and generates high threat.",
  [1241582]="Strikes with both weapons for weapon damage plus additional damage.",
  -- The client references missing spell 19718. Riposte's own disarm aura lasts 6 s.
  [14251]="After a parry, strike for 150% weapon damage and disarm the target for 6 sec.",
  [1293525]="Commands a hawk to dive at a target for Physical damage based on ranged attack power. Shares a cooldown with Arcane Shot.",
  [453]="Reduces the range at which a Humanoid target will attack you. Subject to a target level limit.",
  [1680]="Strikes nearby enemies for weapon damage with both melee weapons.",
  [1725]="Distracts nearby enemies and reduces their Stealth detection without breaking Stealth.",
  [5246]="Makes the target cower and other nearby enemies flee.",
  [5484]="Makes nearby enemies flee in terror. Damage may break the effect.",
  [6343]="Damages nearby enemies and increases the time between their attacks.",
  [6770]="Incapacitates a Humanoid out of combat without breaking Stealth. Damage breaks the effect.",
  [8122]="Causes nearby enemies to flee in fear. Damage may break the effect.",
  [13813]="A trap that explodes when triggered, dealing immediate and periodic Fire damage nearby. Only one Fire trap can be active.",
  [12323]="Dazes enemies within 10 yards, reducing movement speed by 50% for 6 sec.",
  [1329555]="Your next 4 melee attacks generate 5 additional Rage each. Lasts 8 sec.",
  [21551]="Strikes for weapon damage plus a bonus and reduces healing received by the target."
}

local function value(r,k,index)
  if not r then return end
  if k=="d" then
    local d=r.duration_ms
    if d and d>0 then
      if d%3600000==0 then return d/3600000 .." hr" end
      if d%60000==0 then return d/60000 .." min" end
      return d/1000 .." sec"
    end
    return
  end
  if k=="n" then return r.proc_charges end
  if k=="u" then return r.max_stacks end
  if k=="r" then return r.range_max end
  for _,e in ipairs(r.effects or {}) do
    if e.index==(tonumber(index) or 1)-1 then
      if k=="a" then return e.radius or e.radius_2 end
      if k=="t" then return e.period_ms and e.period_ms/1000 end
      if k=="x" then return e.chain_targets end
      if k=="q" then return e.misc_value end
      if k=="e" then return e.amplitude end
      local base=e.base_points
      if not base then return end
      if k=="o" then
        if e.period_ms and e.period_ms>0 and r.duration_ms and r.duration_ms>0 then
          return abs(base)*math.floor(r.duration_ms/e.period_ms)
        end
        return
      end
      local spread=round(abs(base*(e.variance or 0))*.5)
      if k=="m" then return abs(base)-spread end
      if k=="M" then return abs(base)+spread end
      if k=="s" then
        if spread==0 then return abs(base) end
        return (abs(base)-spread).."–"..(abs(base)+spread)
      end
    end
  end
end

function D.text(raw,inputs,result)
  if not raw then return end
  local base=raw.base_id or raw.id
  if descriptions[base] then return descriptions[base] end
  local text=raw.description
  if not text or text=="" then return end
  text=text:gsub("%$%?[%$%w]+%[[^%]]*%]%[([^%]]*)%]","%1")
    :gsub("%$g[hH]is:her;","their"):gsub("%$ghimself:herself;","themselves")
    :gsub("%$ghe:she;","they"):gsub("%$%{(%$[dm]%d*)%}","%1")
    :gsub("%$%{(%$[mMs]%d)%$?%*%$<[%a]+>%}","%1")
  if raw.duration_ms and raw.duration_ms>0 then
    text=text:gsub("%$%{%$d%-1%}",tostring(raw.duration_ms/1000-1))
      :gsub("%$%{(%$%d+m1)%*%$d%*%$<frostdamage>%}",function(token)
        return "${"..token.."*"..raw.duration_ms/1000 .."}"
      end)
  end
  local function expand(ref,key,index)
    local r=raw
    if ref~="" then r=NS.CompendiumSpellData.get(tonumber(ref)) end
    return value(r,key,index)
  end
  local last
  text=text:gsub("%$/10;(%d*)([so])(%d)",function(ref,key,index)
    local v=expand(ref,key,index)
    if type(v)=="number" then return v/10 end
  end)
  text=text:gsub("%$(%d*)(%a)(%d*)",function(ref,key,index)
    if key=="l" or key=="L" then return last==1 and "$one:" or "$many:" end
    local v=expand(ref,key,index)
    if v~=nil then last=v return tostring(v) end
  end)
  text=text:gsub("%$one:([^:;]+):[^;]+;","%1"):gsub("%$many:[^:;]+:([^;]+);","%1")
    :gsub("%$%{(%d+)%*(%d+)%}",function(a,b) return tonumber(a)*tonumber(b) end)
    :gsub("%$%{(%d+)/10%}",function(a) return tonumber(a)/10 end)
    :gsub("%s+"," "):match("^%s*(.-)%s*$")
  if text~="" and not text:find("[$|{}]") then return text end
end
