-- Where a recipe has to be made: anvil, forge or moonwell out in the world, or a camp station (tanning rack, loom,
-- master forge) that has to be set up first. Data: Data/Catalog/Places.lua.
local _,CP=...
local L=CP.L

local ANVIL,FORGE,FIRE,MOONWELL=1,3,4,883
local NAMES={[ANVIL]="Amboss",[FORGE]="Schmiede",[FIRE]="Kochstelle",[MOONWELL]="Mondbrunnen",[543]="Schwarze Schmiede",
  [623]="Schwarzer Amboss",[663]="Alchimielabor",[1362]="Eishauchschmiede",[2230]="Webstuhl des Kreuzzüglers",
  [2231]="Gerbrahmen des Kreuzzüglers",[2232]="Strahlende Schmiede",[2248]="Gärbehälter",[2249]="Gerbrahmen",
  [2250]="Spinnrad",[2257]="Eisenofen",[2259]="Geschmolzene Gießerei",[2261]="Meisterschmiede",[2264]="Nähmaschine",
  [2265]="Webstuhl",[2266]="Arkane Schmiede",[2267]="Werkbank des Anarchisten"}
local CAPITALS={Horde={1454,1456,1458},Alliance={1453,1455,1457}}

local function safe(fn,...)
  if type(fn)~="function" then return nil end
  local ok,a=pcall(fn,...)
  if ok then return a end
end
local function side() return safe(UnitFactionGroup,"player")=="Horde" and "Horde" or "Alliance" end
local function here() return C_Map and safe(C_Map.GetBestMapForUnit,"player") end

-- The camp item's recipe, from the camp data: { prof, maker, name }.
local campItems
local function campItem(item)
  if not campItems then
    campItems={}
    local function add(o) if o.item and o.maker then campItems[o.item]=o end;for _,u in ipairs(o.upgrades or {}) do add(u) end end
    for _,list in ipairs({CP.CAMP and CP.CAMP.features or {},CP.CAMP and CP.CAMP.others or {}}) do for _,o in ipairs(list) do add(o) end end
  end
  return campItems[item]
end

function CP:RecipeStation(id)
  local data=self.PLACES
  local kind=data and data.recipes[id]
  if not kind then return nil end
  local info=data.kinds[kind] or {}
  -- An anvil stands in every town; only without one in the world the camp item is the way.
  local camp=not (data.spots[kind]) and info.camp and campItem(info.camp) or nil
  return {kind=kind,name=NAMES[kind] and L(NAMES[kind]) or info.name,near=info.near,info=info,camp=camp,spots=data.spots[kind]}
end

-- Can the character use such a place without a dungeon or a blueprint? Second value: how a camp station is at hand.
function CP:StationReady(station)
  if not station or station.spots or station.kind==FIRE then return true end
  local camp=station.camp
  if not camp then return false end
  if (self:ItemAvailability(camp.item) or 0)>0 then return true,"item" end
  local native=(self.db.recipes[camp.prof] or {})[camp.maker]
  if native and native.learned and not native.disabled then return true,"make" end
  return false
end
function CP:StationMissing(id)
  return not self:StationReady(self:RecipeStation(id))
end

-- The place to go to: your own zone first, then a capital on your continent, then any capital, then the zone with most.
function CP:NearestStation(station)
  if not station or not station.spots then return nil end
  local mine=side()
  local letter=mine=="Horde" and "H" or "A"
  local function first(map)
    for _,spot in ipairs(station.spots[map] or {}) do if not spot[3] or spot[3]==letter then return map,spot end end
  end
  local map=here()
  local found,spot=first(map)
  if found then return found,spot end
  local continent=self:MapContinent(map)
  local fallback,fallbackSpot
  for _,city in ipairs(CAPITALS[mine]) do
    found,spot=first(city)
    if found then
      if self:MapContinent(city)==continent then return found,spot end
      if not fallback then fallback,fallbackSpot=found,spot end
    end
  end
  if fallback then return fallback,fallbackSpot end
  local most=0
  local maps={}
  for id in pairs(station.spots) do maps[#maps+1]=id end
  table.sort(maps)
  for _,id in ipairs(maps) do
    found,spot=first(id)
    if found and #station.spots[id]>most then most=#station.spots[id];fallback,fallbackSpot=found,spot end
  end
  return fallback,fallbackSpot
end

local function mapName(map)
  local info=C_Map and safe(C_Map.GetMapInfo,map)
  return type(info)=="table" and info.name or (L("Karte ")..map)
end

local function dungeonName(info)
  local name=C_Map and info.area and safe(C_Map.GetAreaInfo,info.area)
  return type(name)=="string" and name~="" and name or info.zone
end

-- One line: what the recipe needs, whether you have it and where it is. nil for recipes made anywhere.
function CP:StationText(id)
  local station=self:RecipeStation(id)
  if not station then return nil end
  local text=L("Herstellungsort: ")..station.name
  if station.kind==FIRE then return text.." · "..L("ein eigenes Lagerfeuer reicht") end
  if station.spots then
    local map,spot=self:NearestStation(station)
    return map and string.format("%s · %s %.1f / %.1f",text,mapName(map),spot[1],spot[2]) or text
  end
  if station.near then return text.." · "..dungeonName(station.info) end
  local camp=station.camp
  if not camp then return text.." · "..L("Standort noch nicht bekannt") end
  local ready,how=self:StationReady(station)
  if ready then
    return text.." · "..(how=="item" and L("liegt bereit, neben einem Lagerfeuer aufstellen") or L("selbst herstellen, dann neben einem Lagerfeuer aufstellen"))
  end
  local catalog=self:RecipeVendorCatalog(camp.prof)
  local recipe=catalog and catalog.recipes[camp.maker]
  text=text.." ("..L("fehlt dir")..") · "..string.format(L("Lagerstation, aufstellen ab %s %d"),(self.Data.professions[camp.prof] or {}).name or camp.prof,recipe and recipe.learn or 1)
  if station.info.boss then text=text.." · "..string.format(L("Bauplan: %s"),station.info.boss.." ("..dungeonName(station.info)..")") end
  local price=self:PriceDetails(camp.item)
  if price and price.auction then text=text.." · "..string.format(L("im AH ca. %s"),self:FormatCostMoney(price.auction)) end
  return text
end

function CP:StationMapPoints(id)
  local station=self:RecipeStation(id)
  local points={}
  if not station then return points end
  if station.spots then
    local letter=side()=="Horde" and "H" or "A"
    local nearest,best=self:NearestStation(station)
    local focus
    for map,spots in pairs(station.spots) do
      for _,spot in ipairs(spots) do
        if not spot[3] or spot[3]==letter then
          local location={name=station.name,zone=mapName(map),map=map,x=spot[1]/100,y=spot[2]/100}
          local p={map=map,x=location.x,y=location.y,kind="station",title=station.name,sub=location.zone,location=location}
          points[#points+1]=p
          if map==nearest and spot==best then focus=p end
        end
      end
    end
    return points,focus
  end
  if station.near then points=self:DungeonMapPoints(station.near,station.name)
  elseif station.camp then points=self:CachedRecipeMapPoints(station.camp.prof,station.camp.maker) end
  local info=station.info
  if #points==0 and info.map then
    local location={name=dungeonName(info),zone=mapName(info.map),map=info.map,x=info.x/100,y=info.y/100,indoor=true}
    points={{map=info.map,x=location.x,y=location.y,kind="drop",title=location.name,sub=info.boss,location=location}}
  end
  return points
end
function CP:StationHasMap(id)
  local station=self:RecipeStation(id)
  if not station or station.kind==FIRE then return false end
  if station.spots then return true end
  if station.camp and self:StationReady(station) then return false end
  return #self:StationMapPoints(id)>0
end
function CP:ShowStationMap(id)
  local station=self:RecipeStation(id)
  if not station then return false end
  local points,focus=self:StationMapPoints(id)
  return self:ShowMap(station.camp and string.format(L("Bauplan: %s"),station.name) or station.name,points,focus)
end
