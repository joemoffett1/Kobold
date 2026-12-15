-- tests/lua/people_host.lua: a stand-in for the window's layer host (NS.Window.mapLayer / NS.Window.layerDirty, the
-- contract of wave B in _agents/b/RULES.md, made by builder MAPWIN in Window.lua). It does not exist in this tree, so
-- People.lua's tests and pictures put this one in its place. Not a test itself (no _mock / _test in the name).
--
--   local H = dofile(<tests/lua>/people_host.lua)
--   H.install(NS)            NS.Window.mapLayer / layerDirty of ours, then NS.People.register()
--   H.layers[key]            the spec each layer gave; H.dirty[key] = how many times layerDirty was asked
--   H.ctx(NS [, over])       the contract's ctx for the map the window shows (over: fields to replace)
--   H.placeAll(NS [, over])  each layer's build (once) and place, on holders that cover the window's marks canvas
--   H.holder(key)            the holder made for a layer

local H = { layers = {}, order = {}, dirty = {}, holders = {} }

-- H.live = true: layerDirty places that layer at once on its holder with ONE kept ctx (H.liveCtx), as the real host
-- would on the next frame; without it layerDirty only counts (the default).
function H.install(NS)
  H.layers, H.order, H.dirty, H.holders, H.live, H.liveCtx = {}, {}, {}, {}, false, nil
  local W = NS.Window
  W.mapLayer = function(spec)
    assert(type(spec) == "table" and type(spec.key) == "string", "mapLayer wants { key, ... }")
    if not H.layers[spec.key] then H.order[#H.order + 1] = spec.key end
    H.layers[spec.key] = spec
    return true
  end
  W.layerDirty = function(key)
    H.dirty[key] = (H.dirty[key] or 0) + 1
    if H.live and H.layers[key] and H.holders[key] then
      H.liveCtx = H.liveCtx or H.ctx(NS)
      H.layers[key].place(H.holders[key], H.liveCtx)
    end
  end
  return NS.People.register()
end

function H.ctx(NS, over)
  local w = NS.Window.built()
  local map = w and w.map
  local mapID, zoneKey = nil, nil
  if map then
    local ok, a, b = pcall(map.Current, map)
    if ok then mapID, zoneKey = a, b end
  end
  local cw, ch = 0, 0
  if map then
    local ok, a, b = pcall(map.canvasBox, map)
    if ok and type(a) == "number" and type(b) == "number" then cw, ch = a, b end
  end
  if cw <= 0 or ch <= 0 then cw, ch = 700, 467 end
  local ctx = { mapID = mapID, zoneKey = zoneKey, w = cw, h = ch, zoom = 1, shown = true }
  ctx.toPixel = function(x, y)
    if type(x) ~= "number" or type(y) ~= "number" or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x * ctx.w, y * ctx.h
  end
  for k, v in pairs(over or {}) do ctx[k] = v end
  return ctx
end

function H.holder(key) return H.holders[key] end

function H.placeAll(NS, over)
  local w = NS.Window.built()
  local parent = w and w.marks or UIParent
  local ctx = H.ctx(NS, over)
  for _, key in ipairs(H.order) do
    local spec = H.layers[key]
    local holder = H.holders[key]
    if not holder then
      holder = CreateFrame("Frame", nil, parent)
      holder:SetAllPoints(parent)
      local okL, lv = pcall(parent.GetFrameLevel, parent)
      if okL and type(lv) == "number" then holder:SetFrameLevel(lv + (spec.level or 0)) end
      H.holders[key] = holder
      if spec.build then spec.build(holder) end
    end
    holder:Show()
    spec.place(holder, ctx)
  end
  return ctx
end

return H
