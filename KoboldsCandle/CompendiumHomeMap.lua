-- Home atlas. Coordinates are label anchors from the approved world-map.js
-- painting (1002 x 668 per continent), never player or quest coordinates.
local NS=KoboldsCandleNS
local S=NS.Skin
local min,max,ceil,floor=math.min,math.max,math.ceil,math.floor
local atlas={
  {1438,440,77},{1439,465,161},{1448,483,207},{1450,537,133},{1452,590,161},
  {2482,540,226},{1440,512,284},{1447,601,266},{1442,438,319},{1443,416,381},
  {2652,436,432},{1412,469,417},{1413,530,372},{1411,588,340},{1445,556,467},
  {1444,431,480},{1441,522,496},{1451,430,577},{1449,498,550},{1446,555,575},
  {1457,400,79,"Darnassus"},{1456,465,381,"ThunderBluff"},{1454,584,299,"Orgrimmar"},
}
for _,a in ipairs(atlas) do a[2]=a[2]-310 end
local east={
  {1420,446,151},{1422,506,136},{1423,576,144},{1421,411,198},{1416,467,195},
  {1424,471,232},{1425,544,211},{1417,536,253},{1437,529,312},{1426,459,365},
  {1432,560,363},{1418,566,404},{1427,505,408},{1428,503,440},{2548,595,439},
  {1429,467,472},{1433,533,477},{1436,415,519},{1431,475,516},{1435,554,509},
  {1419,542,546},{1434,489,565},{1453,431,457,"StormWind"},{1455,487,350,"IronForge"},{1458,444,168,"UnderCity"},
}
for _,a in ipairs(east) do a[2]=a[2]+138 atlas[#atlas+1]=a end
atlas[#atlas+1]={2521,427,547}
-- GENERATED ZONES: node tools/compendium_home_shapes.cjs
local shapes={
  [1411]={x=249,y=290,w=51,h=91,u=521,v=200,
    {260,295,285,304,293,320,293,337,297,360,292,372,284,378,270,374,260,366,256,353,255,336,260,323,260,312,256,303,252,293},
  },
  [1412]={x=135,y=354,w=65,h=106,u=923,v=0,
    {144,414,141,402,144,393,138,381,139,371,144,357,163,360,173,359,180,368,186,375,185,391,188,398,197,413,197,425,186,427,184,443,176,448,178,457,164,456,147,449,144,432,144,414},
    {160,411,168,403,175,405,175,410,167,412,164,417},
  },
  [1413]={x=170,y=290,w=100,h=200,u=0,v=0,
    {180,305,185,309,196,315,207,317,216,309,224,311,229,306,236,306,246,301,252,293,256,303,260,312,260,323,255,336,256,353,260,366,259,374,265,388,254,396,250,409,265,422,267,431,239,408,228,422,225,441,223,464,233,479,240,487,230,487,217,482,209,473,200,473,191,469,185,456,178,457,176,448,184,443,186,427,197,425,197,413,188,398,185,391,186,375,180,368,173,359,184,354,181,343,174,332,178,320,180,305},
  },
  [1416]={x=560,y=163,w=96,h=61,u=286,v=392,
    {570,198,564,192,563,177,575,166,616,172,629,175,642,176,653,185,652,190,640,197,625,207,609,220,602,216,592,221,585,207,570,198},
    {574,182,588,175,599,179,593,192,581,196},
  },
  [1417]={x=629,y=218,w=90,h=63,u=104,v=392,
    {649,221,664,229,676,232,694,228,704,232,712,242,716,258,706,272,684,278,646,275,632,262,634,245},
  },
  [1418]={x=667,y=378,w=57,h=53,u=541,v=392,
    {670,397,684,381,706,388,721,391,720,404,709,418,693,425,680,428},
  },
  [1419]={x=651,y=514,w=58,h=65,u=724,v=306,
    {664,517,682,517,696,520,703,529,706,555,685,569,658,576,654,541,659,529},
  },
  [1420]={x=509,y=113,w=125,h=64,u=782,v=306,
    {512,153,533,137,553,141,564,124,590,128,609,124,631,116,627,130,631,140,631,153,619,161,616,172,575,166,555,168,535,174,521,172},
  },
  [1421]={x=532,y=163,w=55,h=70,u=578,v=306,
    {535,174,555,168,575,166,563,177,564,192,570,198,580,201,584,217,571,230,545,221,539,206},
  },
  [1422]={x=613,y=103,w=56,h=76,u=296,v=306,
    {616,172,619,161,631,153,631,140,627,130,631,116,649,106,657,120,659,135,666,148,665,165,654,168,642,176,629,175},
  },
  [1423]={x=646,y=83,w=127,h=106,u=0,v=200,
    {665,165,666,148,659,135,657,120,649,106,665,99,679,90,694,86,708,103,737,109,756,126,759,147,770,173,759,179,726,184,713,176,680,186,683,171},
  },
  [1424]={x=567,y=194,w=85,h=71,u=493,v=306,
    {571,230,584,217,580,201,570,198,585,207,592,221,602,216,609,220,625,207,640,197,644,214,649,221,634,245,632,262,615,242,583,246},
  },
  [1425]={x=637,y=183,w=92,h=62,u=194,v=392,
    {640,197,652,190,664,186,680,186,691,198,720,203,726,223,712,242,704,232,694,228,676,232,664,229,649,221,644,214,640,197},
  },
  [1426]={x=532,y=326,w=141,h=75,u=352,v=306,
    {535,344,543,337,564,342,587,329,600,341,622,335,636,330,647,332,659,340,663,349,670,370,667,382,652,391,637,393,627,398,616,394,605,397,586,381,559,391,549,375},
  },
  [1427]={x=600,y=388,w=83,h=43,u=822,v=392,
    {605,397,616,394,627,398,637,393,652,391,670,397,680,428,666,422,649,425,628,420,608,425,603,420},
  },
  [1428]={x=594,y=417,w=94,h=46,u=663,v=392,
    {608,425,628,420,649,425,666,422,680,428,685,440,684,457,673,460,660,456,643,459,626,458,612,453,608,445,597,439,603,420},
  },
  [1429]={x=556,y=436,w=91,h=67,u=633,v=306,
    {559,455,576,443,597,439,608,445,612,453,626,458,643,459,642,478,644,494,626,496,613,493,598,494,586,499,571,500,566,485},
  },
  [1431]={x=568,y=490,w=99,h=54,u=442,v=392,
    {571,500,586,499,598,494,613,493,626,496,644,494,659,501,664,517,659,529,654,541,649,536,635,533,618,535,598,540,583,534,575,522},
  },
  [1432]={x=649,y=336,w=77,h=64,u=907,v=306,
    {652,391,667,382,670,370,663,349,659,340,700,339,718,351,723,369,721,391,706,388,684,381,670,397,652,391},
    {681,344,683,371,690,377,699,366,694,350},
  },
  [1433]={x=639,y=453,w=65,h=51,u=598,v=392,
    {643,459,660,456,673,460,684,457,697,470,701,480,700,490,688,499,669,495,659,501,644,494,642,478},
  },
  [1434]={x=568,y=530,w=93,h=106,u=127,v=200,
    {598,540,618,535,635,533,649,536,654,541,658,576,629,593,603,601,587,633,574,621,571,596,585,581,595,581,606,561},
  },
  [1435]={x=656,y=487,w=65,h=45,u=757,v=392,
    {659,501,669,495,688,499,700,490,718,490,712,519,703,529,696,520,682,517,664,517},
  },
  [1436]={x=530,y=482,w=76,h=86,u=125,v=306,
    {537,494,550,486,566,485,571,500,575,522,583,534,598,540,603,553,599,565,583,555,571,556,559,540,540,536,533,524},
  },
  [1437]={x=615,y=279,w=104,h=64,u=0,v=392,
    {618,304,632,291,639,283,680,282,683,296,703,306,716,326,700,339,659,340,647,332,636,330,622,335,631,321},
  },
  [1438]={x=69,y=35,w=95,h=83,u=201,v=306,
    {72,74,86,60,95,41,109,38,126,43,138,41,152,50,161,79,154,97,133,111,100,115,87,103},
  },
  [1439]={x=114,y=116,w=98,h=153,u=100,v=0,
    {207,119,206,135,209,153,194,154,180,155,168,164,162,178,162,194,158,205,160,220,157,232,140,242,127,253,126,262,117,266,129,245,123,231,138,222,142,167,151,147,170,145,183,130},
  },
  [1440]={x=114,y=229,w=153,h=91,u=572,v=200,
    {117,266,126,262,127,253,140,242,157,232,164,240,167,242,173,250,181,257,193,254,206,254,209,261,218,266,226,263,239,265,247,262,255,251,260,245,264,257,262,267,255,276,252,293,246,301,236,306,229,306,224,311,216,309,207,317,196,315,185,309,180,305,173,301,153,302,137,294,130,276,123,269,117,266},
    {159,275,163,270,170,273,169,279,163,280},
    {178,295,185,292,192,296,188,299,178,298},
  },
  [1441]={x=168,y=453,w=125,h=86,u=0,v=306,
    {178,457,185,456,191,469,200,473,209,473,217,482,230,487,240,487,266,490,281,473,288,482,285,503,290,513,284,528,270,531,253,536,243,530,241,516,236,513,224,512,213,515,196,508,179,508,171,508,172,483,179,466,178,457},
  },
  [1442]={x=70,y=256,w=117,h=107,u=806,v=0,
    {73,282,73,268,82,262,99,259,108,264,117,266,123,269,130,276,137,294,153,302,173,301,180,305,178,320,174,332,181,343,184,354,173,359,163,360,144,357,136,348,125,340,118,338,100,344,93,339,89,313},
  },
  [1443]={x=61,y=335,w=86,h=90,u=820,v=200,
    {93,339,100,344,118,338,125,340,136,348,144,357,139,371,138,381,144,393,141,402,144,414,137,418,125,422,117,418,106,414,90,414,75,418,66,422,64,411,70,395,68,378,73,368,85,365,91,358},
  },
  [1444]={x=48,y=411,w=134,h=126,u=427,v=0,
    {66,422,75,418,90,414,106,414,117,418,125,422,123,432,129,441,144,444,147,449,164,456,178,457,179,466,172,483,171,508,151,506,129,509,120,514,104,509,90,513,95,479,90,461,71,454},
    {51,475,55,466,69,466,68,480,61,485,52,483},
    {52,497,64,494,72,500,75,528,68,534,55,531},
  },
  [1445]={x=220,y=405,w=54,h=88,u=906,v=200,
    {239,408,267,431,271,448,244,429,249,447,266,456,257,465,271,471,266,490,240,487,233,479,223,464,225,441,228,422,239,408},
  },
  [1446]={x=200,y=509,w=104,h=126,u=561,v=0,
    {213,515,224,512,236,513,241,516,243,530,253,536,270,531,284,528,289,554,301,568,280,590,274,622,258,632,250,615,224,616,203,604,205,577,218,563,224,553,224,534,216,525,213,515},
  },
  [1447]={x=249,y=207,w=122,h=100,u=304,v=200,
    {252,293,255,276,262,267,264,257,260,245,283,241,292,233,300,218,307,224,321,215,349,210,365,218,368,236,349,230,335,230,322,235,311,248,311,263,321,273,340,275,349,284,341,290,308,287,297,297,285,304,260,295},
  },
  [1448]={x=154,y=150,w=65,h=110,u=741,v=0,
    {209,153,194,154,180,155,168,164,162,178,162,194,158,205,160,220,157,232,164,240,167,242,173,250,181,257,193,254,206,254,206,238,197,234,188,226,182,208,188,196,196,192,210,186,216,177,216,169,209,153},
  },
  [1449]={x=151,y=505,w=76,h=124,u=665,v=0,
    {156,626,154,585,158,565,156,546,159,533,173,519,179,508,196,508,213,515,216,525,224,534,224,553,218,563,205,577,203,604,185,601,170,607},
  },
  [1450]={x=203,y=100,w=60,h=58,u=382,v=392,
    {209,153,206,135,207,119,229,113,242,108,260,103,251,114,244,126,246,142,238,150,229,155,209,153},
  },
  [1451]={x=68,y=503,w=114,h=141,u=313,v=0,
    {90,513,104,509,120,514,129,509,151,506,171,508,179,508,173,519,159,533,156,546,158,565,154,585,156,626,148,636,121,639,115,635,95,641,81,634,74,598,88,581,71,572,82,545},
  },
  [1452]={x=206,y=100,w=115,h=148,u=198,v=0,
    {209,153,229,155,238,150,246,142,244,126,251,114,260,103,272,103,281,112,309,120,318,132,306,162,315,187,304,201,300,218,292,233,283,241,260,245,261,234,259,219,268,212,271,206,267,194,257,186,249,181,224,182,210,186,216,177,216,169,209,153},
  },
  [1453]={x=556,y=444,w=26,h=26,u=0,v=456,
    city=true,
  },
  [1454]={x=261,y=286,w=26,h=26,u=935,v=392,
    city=true,
  },
  [1455]={x=612,y=337,w=26,h=26,u=26,v=456,
    city=true,
  },
  [1456]={x=142,y=368,w=26,h=26,u=961,v=392,
    city=true,
  },
  [1457]={x=77,y=66,w=26,h=26,u=987,v=392,
    city=true,
  },
  [1458]={x=569,y=155,w=26,h=26,u=52,v=456,
    city=true,
  },
  [2482]={x=179,y=178,w=95,h=91,u=725,v=200,
    {210,186,224,182,249,181,257,186,267,194,271,206,268,212,259,219,261,234,260,245,255,251,247,262,239,265,226,263,218,266,209,261,206,254,206,238,197,234,188,226,182,208,188,196,196,192,210,186},
  },
  [2521]={x=387,y=498,w=84,h=103,u=220,v=200,
    {390.21875,536.09375,393.3125,532.140625,394.6875,527.5,392.796875,518.90625,395.203125,512.203125,400.359375,510.828125,404.140625,508.078125,411.359375,505.15625,415.3125,506.1875,423.734375,501.546875,430.609375,503.953125,433.1875,506.875,434.90625,513.0625,439.71875,509.625,444.703125,511,448.3125,515.125,453.46875,517.015625,455.875,519.9375,463.09375,522.171875,465.328125,526.8125,465.84375,532.65625,460,538.5,461.546875,542.109375,461.03125,545.203125,465.671875,546.921875,464.8125,549.84375,461.375,551.390625,463.78125,556.03125,462.578125,558.4375,465.15625,560.5,464.8125,562.5625,467.046875,564.625,467.390625,572.1875,464.296875,576.3125,463.4375,578.890625,458.453125,581.640625,457.765625,584.5625,455.875,588.859375,450.71875,586.625,449.171875,592.296875,446.9375,594.53125,441.265625,597.28125,438.515625,595.21875,441.265625,587.828125,437.140625,586.28125,434.21875,592.125,429.75,593.671875,425.96875,593.15625,419.78125,593.671875,414.96875,590.921875,414.453125,583.53125,412.21875,579.40625,412.90625,573.90625,410.15625,569.609375,405.6875,566.34375,405,561.1875,399.328125,561.703125,396.234375,559.640625,394.859375,552.078125,392.453125,546.921875,393.140625,541.9375},
  },
  [2548]={x=677,y=388,w=95,h=95,u=426,v=200,
    {680,428,693,425,709,418,720,404,721,391,746,403,769,429,757,450,735,463,742,478,701,480,697,470,684,457,685,440},
  },
  [2652]={x=120,y=411,w=30,h=41,u=905,v=392,
    {144,414,137,418,125,422,123,432,129,441,144,444,147,449,144,432,144,414},
  },
}
-- END GENERATED ZONES

-- SVG even-odd fill gives inland lakes and islands the same treatment as
-- the original. City circles sit in front of their province.
local function contains(shape,x,y)
  if x<shape.x or y<shape.y or x>shape.x+shape.w or y>shape.y+shape.h then return false end
  if shape.city then return (x-shape.x-13)^2+(y-shape.y-13)^2<=100 end
  local inside=false
  for _,ring in ipairs(shape) do
    local ax,ay=ring[#ring-1],ring[#ring]
    for i=1,#ring,2 do
      local bx,by=ring[i],ring[i+1]
      if (ay>y)~=(by>y) and x<ax+(bx-ax)*(y-ay)/(by-ay) then inside=not inside end
      ax,ay=bx,by
    end
  end
  return inside
end

local function cursor(pool)
  local f=pool.parent
  local left,top=f:GetLeft(),f:GetTop()
  if not (left and top and GetCursorPosition) then return end
  local px,py=GetCursorPosition()
  local scale=f:GetEffectiveScale() or 1
  if not (px and py and scale>0 and pool.sx and pool.sy) then return end
  local x,y=(px/scale-left)/pool.sx,(top-py/scale)/pool.sy
  if x==pool.lastX and y==pool.lastY then return pool.lastZone end
  pool.lastX,pool.lastY,pool.lastZone=x,y,nil
  for i=#atlas,1,-1 do
    local id=atlas[i][1]
    if pool.byMap[id] and contains(shapes[id],x,y) then
      pool.lastZone=pool.byMap[id]
      return pool.lastZone
    end
  end
end

local function place(region,parent,x,y,w,h)
  region:ClearAllPoints()
  region:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
  region:SetSize(w,h)
  region:Show()
end

-- Clip each source tile against the crop before positioning it. Includes
-- the partial bottom and right tiles whose unused pixels are transparent.
local function art(id)
  if not (id and C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures) then return false end
  local ok,layers=pcall(C_Map.GetMapArtLayers,id)
  local l=ok and type(layers)=="table" and layers[1]
  if type(l)~="table" then return false end
  if not (tonumber(l.layerWidth) and tonumber(l.layerHeight)) then return false end
  -- Mirror CandleMap's default tile size on clients omitting the dimensions.
  local tw,th=tonumber(l.tileWidth),tonumber(l.tileHeight)
  l={layerWidth=tonumber(l.layerWidth),layerHeight=tonumber(l.layerHeight),
    tileWidth=tw and tw>0 and tw or 256,tileHeight=th and th>0 and th or 256}
  if l.layerWidth<=0 or l.layerHeight<=0 then return false end
  local valid,files=pcall(C_Map.GetMapArtLayerTextures,id,1)
  if not valid or type(files)~="table" then return false end
  local expected=ceil(l.layerWidth/l.tileWidth)*ceil(l.layerHeight/l.tileHeight)
  if #files<expected then return false end
  for i=1,expected do if not files[i] or files[i]==0 then return false end end
  return {layer=l,files=files}
end

local function paint(pool,parent,source,x,y,w,h,left,right,top,bottom,alpha,depth)
  if not source then return false end
  local l,files=source.layer,source.files
  local tw,th=l.tileWidth,l.tileHeight
  local cols=ceil(l.layerWidth/tw)
  left,right=(left or 0)*l.layerWidth,(right or 1)*l.layerWidth
  top,bottom=(top or 0)*l.layerHeight,(bottom or 1)*l.layerHeight
  local dx,dy=w/(right-left),h/(bottom-top)
  local start=pool.used
  for row=floor(top/th),ceil(bottom/th)-1 do
    for col=floor(left/tw),ceil(right/tw)-1 do
      local file=files[row*cols+col+1]
      if file then
        local u,v=col*tw,row*th
        local a,b=max(left,u),min(right,u+tw)
        local c,d=max(top,v),min(bottom,v+th)
        pool.used=pool.used+1
        local t=pool.tiles[pool.used] or parent:CreateTexture(nil,"BACKGROUND")
        pool.tiles[pool.used]=t
        local ok,bound=pcall(t.SetTexture,t,file)
        if not ok or bound==false then
          for i=start+1,pool.used do pool.tiles[i]:Hide() end
          pool.used=start
          return false
        end
        t:SetDrawLayer("BACKGROUND",depth or 0)
        t:SetAlpha(alpha or 1)
        t:SetTexCoord((a-u)/tw,(b-u)/tw,(c-v)/th,(d-v)/th)
        -- Tiny overlaps at the inset tile seams still need one visible pixel.
        place(t,parent,x+(a-left)*dx,y+(c-top)*dy,max(1,(b-a)*dx),max(1,(d-c)*dy))
      end
    end
  end
  return pool.used>start
end

-- Approximate the traced coast with horizontal crops. The inset represents
-- the island only and must not cover the ocean with a square of parchment.
local coast={{80,430,546},{105,363,559},{132,325,623},{162,318,685},
  {195,322,724},{250,310,729},{283,312,710},{335,326,730},{413,376,729},
  {450,415,743},{493,430,726},{527,439,692},{573,446,640},{603,590,620},{625}}
local function world(pool,parent,w,h)
  local sx,sy=w/850,h/668
  local west,eastArt=art(1414),art(1415)
  local westOK=paint(pool,parent,west,0,0,455*sx,h,310/1002,765/1002)
  local eastOK=paint(pool,parent,eastArt,455*sx,0,395*sx,h,317/1002,712/1002)
  -- Feather the vertical join over open water as in the prototype.
  for i=1,6 do
    local x=385+10*i
    paint(pool,parent,eastArt,x*sx,0,10*sx,h,(x-138)/1002,(x-128)/1002,0,1,i/7,1)
  end
  local island=art(2521)
  if island then
    local s=176/1024
    for i=1,#coast-1 do
      local y,left,right=unpack(coast[i])
      local bottom=coast[i+1][1]
      paint(pool,parent,island,(339+left*s)*sx,(489+y*s)*sy,(right-left)*s*sx,(bottom-y)*s*sy,
        left/1024,right/1024,y/683,bottom/683,.85,2)
    end
    local caption=pool.caption or S.text(parent,"line")
    pool.caption=caption
    caption:SetFont("Interface\\AddOns\\KoboldsCandle\\Fonts\\Expressway.ttf",w<550 and 10 or 14,"OUTLINE")
    caption:SetJustifyH("CENTER")
    caption:SetText("Zephras Isle")
    S.ink(caption,{1,.87,.55})
    place(caption,parent,w/2-50,610*sy-9,100,18)
  end
  return westOK and eastOK
end

local colours={red={1,.54,.45},orange={1,.73,.42},yellow={1,.89,.46},green={.69,.94,.53},grey={.87,.83,.78}}
local function label(zone,env)
  local levels=NS.WikiPlaceData.levels(zone.key)
  if not (levels and levels.lo) then return "?",colours.grey end
  local lo,hi=levels.lo,levels.hi or levels.lo
  local lv=max(lo,min(env.level or lo,hi))
  local key=NS.Rules.difficulty({level=lv},env)
  return lo==hi and tostring(lo) or lo.."–"..hi,colours[key] or colours.yellow
end

local shadow,gold,white={.12,.05,.01},{1,.91,.61},{1,1,1}
local friendly,hostile,contested={.54,.93,.38},{.99,.32,.26},{1,.86,.22}
local function outline(pool,region,shape,tint,dy,depth,alpha)
  local tex=region or pool.parent:CreateTexture(nil,"BORDER",nil,depth)
  if not region then tex:SetTexture("Interface\\AddOns\\KoboldsCandle\\Art\\Compendium\\ZoneEdges.tga") end
  tex:SetTexCoord(shape.u/1024,(shape.u+shape.w)/1024,shape.v/512,(shape.v+shape.h)/512)
  tex:SetVertexColor(tint[1],tint[2],tint[3],alpha or 1)
  place(tex,pool.parent,shape.x*pool.sx,shape.y*pool.sy+dy,shape.w*pool.sx,shape.h*pool.sy)
  return tex
end

local function raised(pool,pair,zone,tint)
  local shape=zone and shapes[zone.map]
  if shape then
    pair[1]=outline(pool,pair[1],shape,shadow,2,2,.96)
    pair[2]=outline(pool,pair[2],shape,tint,-1,3)
  else
    for _,t in ipairs(pair) do t:Hide() end
  end
end

local function preview(pool,zone,owner)
  if zone==pool.hovered then return end
  pool.hovered=zone
  raised(pool,pool.hover,zone,white)
  if pool.preview then pool.preview(zone) end
  if zone then S.tipShow(owner or pool.parent,{zone.name,zone.tip}) else S.tipHide() end
end

local function bind(pool)
  local f=pool.parent
  local function track() preview(pool,cursor(pool)) end
  local function leave()
    f:SetScript("OnUpdate",nil)
    preview(pool,nil)
  end
  f:SetScript("OnEnter",function() f:SetScript("OnUpdate",track) track() end)
  f:SetScript("OnLeave",leave)
  f:SetScript("OnHide",leave)
  f:SetScript("OnMouseUp",function(_,button)
    if button~="LeftButton" then return end
    local zone=cursor(pool)
    if zone and zone.action then zone.action() end
  end)
end

-- A little gold-roofed house drawn from tinted native regions. Only the
-- capital pins allocate these pieces, and they are reused across searches.
local function house(pin,size,show)
  if not show then
    if pin.house then pin.house:Hide() end
    return
  end
  if not pin.house then
    local f=CreateFrame("Frame",nil,pin.button)
    pin.house=f
    f:SetAllPoints(pin.button)
    local function piece(x,y,w,h,c,layer)
      place(S.rect(f,c,"ARTWORK",layer),f,x,y,w,h)
    end
    piece(2,6,12,10,shadow,0)
    piece(3,7,10,7,{.98,.87,.66},1)
    piece(3,8,3,6,{.64,.42,.2},2)
    piece(7,10,3,5,shadow,2)
    for i=0,6 do
      piece(6-i,1+i,4+2*i,2,shadow,3)
      piece(7-i,2+i,2+2*i,1,{1,.8-i*.05,.08},4)
    end
  end
  pin.house:SetScale(size/16)
  pin.house:Show()
end

local function newPin(parent,pool)
  local b=CreateFrame("Button",nil,parent)
  local pin={button=b,fs=S.text(b,"line")}
  pin.fs:SetAllPoints(b)
  pin.fs:SetJustifyH("CENTER")
  pin.fs:SetShadowColor(0,0,0,1)
  pin.fs:SetShadowOffset(1,-1)
  b:SetScript("OnEnter",function() preview(pool,pin.zone,b) end)
  b:SetScript("OnLeave",function() preview(pool,nil) end)
  b:SetScript("OnClick",function() if pin.zone.action then pin.zone.action() end end)
  return pin
end

-- The entrance count is a target, not a zone level. A small gold-edged
-- disk stays legible over parchment and needs no downloaded texture.
local cuts={0,1,2,4}
local function entranceDisk(pin,size)
  if pin.diskSize==size then return end
  pin.diskSize=size
  local pieces=pin.disk or {}
  pin.disk=pieces
  if not size then
    for _,t in ipairs(pieces) do t:Hide() end
    return
  end
  local n=0
  for inset=0,1 do
    local d=size-2*inset
    for i,cut in ipairs(cuts) do
      n=n+1
      local t=pieces[n] or S.rect(pin.button,inset==0 and {.89,.75,.47} or {.17,.106,.065},"BACKGROUND",inset)
      pieces[n]=t
      t:ClearAllPoints()
      t:SetPoint("CENTER")
      t:SetSize(d-2*cut,d-2*cuts[#cuts+1-i])
      t:Show()
    end
  end
end

-- Keep small-window hit boxes disjoint, moving the closest label first.
local function position(pins,n,x,y,w,h,width,height)
  local function free(cx,cy)
    if cx<w/2 or cy<h/2 or cx>width-w/2 or cy>height-h/2 then return false end
    for i=1,n-1 do
      local p=pins[i]
      if math.abs(cx-p.x)<(w+p.w)/2 and math.abs(cy-p.y)<(h+p.h)/2 then return false end
    end
    return true
  end
  for r=0,ceil(max(w,h)*1.5),2 do
    for dx=-r,r,2 do
      local dy=r-math.abs(dx)
      if free(x+dx,y+dy) then return x+dx,y+dy end
      if free(x+dx,y-dy) then return x+dx,y-dy end
    end
  end
  return x,y
end

local pools=setmetatable({},{__mode="k"})
local function draw(parent,w,h,m,ctx)
  local pool=pools[parent]
  if not pool then
    pool={parent=parent,tiles={},pins={},selected={},hover={},edges={}}
    pools[parent]=pool
    bind(pool)
  end
  pool.preview=m.preview
  preview(pool,nil)
  pool.byMap={}
  pool.lastX,pool.lastY,pool.lastZone=nil,nil,nil
  for _,t in ipairs(pool.tiles) do t:Hide() end
  for _,p in pairs(pool.pins) do p.button:Hide() end
  if pool.caption then pool.caption:Hide() end
  for _,edge in ipairs(pool.edges) do edge:Hide() end
  raised(pool,pool.selected,nil)
  pool.used=0
  if ctx.state.localMap then
    if m.zone and paint(pool,parent,art(m.zone.map),0,0,w,h) then
      parent:EnableMouse(false)
      parent:SetScript("OnUpdate",nil)
      return true
    end
    ctx.state.localMap=false
  end
  local painted=world(pool,parent,w,h)
  local sx,sy=w/850,h/668
  pool.sx,pool.sy=sx,sy
  local byMap=pool.byMap
  for _,zone in ipairs(m.atlasZones or m.zones) do if zone.map then byMap[zone.map]=zone end end
  -- A redraw during an active hover need not cause a fresh OnEnter.
  -- Let the existing tracker sample the refreshed geometry on the next tick.
  parent:EnableMouse(true)
  local side=m.sides and m.sides.selected
  if not ctx.state.world then raised(pool,pool.selected,m.zone,gold) end
  local size=min(14,max(10,floor(w/49)))
  local visible,edgeCount={},0
  for _,a in ipairs(atlas) do
    local z=byMap[a[1]]
    if z and (side=="H" or side=="A") then
      local tint=(z.side~="H" and z.side~="A") and contested or z.side==side and friendly or hostile
      edgeCount=edgeCount+1
      pool.edges[edgeCount]=outline(pool,pool.edges[edgeCount],shapes[z.map],tint,0,1,.8)
    end
    if z and (not m.countOnly or z.count~=nil or a[4]) then
      local pin=pool.pins[z.map] or newPin(parent,pool)
      pool.pins[z.map]=pin
      pin.zone=z
      local city=a[4]~=nil and z.count==nil
      -- Home labels can extend across a border, lake or narrow coastline.
      -- Let the painted province under the pointer own hover and selection.
      -- Preserve the house target and the other atlases' actionable counts.
      pin.button:EnableMouse(city or z.count~=nil or not m.passThroughLevels or not GetCursorPosition)
      pin.fs:SetShown(not city)
      local pw,ph=size+5,size+5
      if city then pw,ph=max(16,pw),max(16,ph) end
      house(pin,pw,city)
      if not city then
        local text,colour
        if z.count~=nil then text,colour=tostring(z.count),gold
        else text,colour=label(z,m.env or {}) end
        pin.fs:SetFont("Interface\\AddOns\\KoboldsCandle\\Fonts\\Expressway.ttf",size,"OUTLINE")
        pin.fs:SetText(text)
        S.ink(pin.fs,colour)
        pw=ceil(S.textWidth(pin.fs,"line"))+6
      end
      local disk=m.entrances and z.count and (w<520 and 16 or 20)
      entranceDisk(pin,disk)
      if disk then pw,ph=disk,disk end
      pin.w,pin.h=pw,ph
      -- Directory counts sit on the first recorded entrance in their zone.
      -- Preserve the zone anchor when the client has no compatible projection.
      local px,py=a[2],a[3]
      if disk and z.pinX and z.pinY then
        px,py=z.pinX*10.02+(z.continent==1414 and -310 or 138),z.pinY*6.68
        if px<0 or px>850 or py<0 or py>668 then px,py=a[2],a[3] end
      end
      pin.x,pin.y=position(visible,#visible+1,px*sx,py*sy,pw,ph,w,h)
      visible[#visible+1]=pin
      place(pin.button,parent,pin.x-pw/2,pin.y-ph/2,pw,ph)
    end
  end
  return painted
end
local function hover(parent,zone,owner)
  local pool=pools[parent]
  if not pool then return end
  local target=zone and pool.byMap[zone.map]
  if owner then preview(pool,target,owner)
  else
    -- Linked list rows own their tooltip.
    pool.hovered=target
    raised(pool,pool.hover,target,white)
    if pool.preview then pool.preview(target) end
  end
end
NS.CompendiumHomeMap={draw=draw,hover=hover}
