-- 1.4.0: what the map window shows. Trainers (with rank books and quests of the secondary professions), recipe
-- vendors of a profession, tour stops and the missing recipes of the collection. Every point carries the
-- destination CP:SetWaypoint takes, so a click on the map sets the waypoint.
local _,CP=...
local L=CP.L

local function side()
  local f=type(UnitFactionGroup)=="function" and UnitFactionGroup("player")
  return f=="Horde" and "H" or "A"
end
local function factionFits(value)
  if not value or value=="B" or value=="AH" then return true end
  local mine=side()
  return value==mine or (mine=="A" and value=="Alliance") or (mine=="H" and value=="Horde")
end
local function profName(self,key) return (self.Data.professions[key] or {}).name or key end
local function point(location,kind,title,sub,label)
  if type(location)~="table" or type(location.map)~="number" or location.map<=0
    or type(location.x)~="number" or type(location.y)~="number"
    or location.x<=0 or location.x>1 or location.y<=0 or location.y>1 then return nil end
  return {map=location.map,x=location.x,y=location.y,kind=kind,title=title or location.name,sub=sub,label=label,location=location}
end
local function list(names,limit)
  local shown={}
  for i=1,math.min(#names,limit) do shown[i]=names[i] end
  return table.concat(shown,", ")..(#names>limit and string.format(L(" (+%d)"),#names-limit) or "")
end

-- Trainers of the profession for your faction; for the next rank the book vendors, quest givers and world
-- trainers that teach it.
function CP:TrainerMapPoints(key)
  local out={}
  local entries=self:TrainerChoices(key)
  for _,entry in ipairs(entries) do
    local npc=entry.npc
    local kind=npc.how=="book" and "book" or npc.how=="quest" and "quest" or "trainer"
    local how=npc.how=="book" and string.format(L("Buch „%s“ kaufen und lesen"),self:ItemName(npc.book))
      or npc.how=="quest" and string.format(L("Quest „%s“ abschließen"),self:RankQuestName(npc)) or nil
    local sub=(how and (how.." · ") or "")..(entry.canTeach and string.format(L("bis %d"),npc.cap) or string.format(L("nur bis %d"),npc.cap))
    local p=point(npc,kind,npc.name,sub)
    if p then out[#out+1]=p end
  end
  return out
end

-- Vendors that sell recipes of the profession you do not know yet, one point per vendor with its recipes.
function CP:VendorMapPoints(key)
  local out,byVendor={},{}
  for _,entry in ipairs(self.VendorRecipeBrowseOptions and self:VendorRecipeBrowseOptions(key,"","skill") or {}) do
    if not entry.learned then
      for _,v in ipairs(entry.vendors or {}) do
        if v.location and factionFits(v.faction) then
          local id=v.id or v.name
          local slot=byVendor[id]
          if not slot then
            slot={vendor=v,recipes={}}
            byVendor[id]=slot;out[#out+1]=slot
          end
          slot.recipes[#slot.recipes+1]=entry.name..(entry.requiredSkill and (" ("..entry.requiredSkill..")") or "")
        end
      end
    end
  end
  local points={}
  for _,slot in ipairs(out) do
    local p=point(slot.vendor.location,"vendor",slot.vendor.name,string.format(L("%d Rezepte: %s"),#slot.recipes,list(slot.recipes,4)))
    if p then points[#points+1]=p end
  end
  return points
end

-- With the next rank due (or asked for) the map opens where it is taught, not in your zone: the book vendors of the
-- secondary professions are far away from the city trainers.
function CP:ShowTrainerMap(key,nextRank)
  local points,byPlace={},{}
  local _,rank,recommended=self:TrainerChoices(key)
  local record=self.db.professions[key] or {}
  local skill=record.skill or 0
  local due=rank and (nextRank or skill>=rank.min and skill>=(record.cap or 0)-10)
  local focus
  for _,p in ipairs(self:TrainerMapPoints(key)) do
    points[#points+1]=p
    byPlace[p.map..":"..tostring(p.title)]=p
    if due and p.location==recommended then focus=p;p.label=p.title end
  end
  for _,p in ipairs(self:VendorMapPoints(key)) do
    -- a book vendor often sells recipes too: one pin for both
    local same=byPlace[p.map..":"..tostring(p.title)]
    if same then same.sub=same.sub.."\n"..p.sub else points[#points+1]=p end
  end
  return self:ShowMap(string.format(L("Lehrer & Händler · %s"),profName(self,key)),points,focus)
end

-- Tour stops (learning tour, collection tour) numbered in order.
function CP:StopMapPoints(stops)
  local points={}
  for i,stop in ipairs(stops or {}) do
    local names={}
    for _,r in ipairs(stop.recipes or {}) do names[#names+1]=r.name end
    local kind=stop.kind=="trainer" and "trainer" or stop.kind=="drop" and "drop" or stop.kind=="quest" and "quest" or "vendor"
    local location=stop.location
    if stop.kind=="trainer" and not location then location=select(3,self:TrainerChoices(self.db.view)) end
    local p=point(location,kind,stop.name,list(names,5),tostring(i))
    if p then points[#points+1]=p end
  end
  return points
end
function CP:ShowLearnTourMap(key)
  return self:ShowMap(string.format(L("Lerntour · %s"),profName(self,key)),self:StopMapPoints(self:LearnTourStops(key)))
end

-- Collection: every missing recipe with a known place, one point per place.
function CP:CollectionMapPoints(key)
  local stops,byPlace={},{}
  for _,row in ipairs(self:RecipeCollection(key).missing) do
    local go=self.RecipeGoTo and self:RecipeGoTo(key,row.id)
    if go and go.location and go.location.map then
      local place=(go.label or "")..":"..go.location.map..":"..go.location.x..":"..go.location.y
      local stop=byPlace[place]
      if not stop then
        stop={kind=go.kind,name=go.label,location=go.location,recipes={}}
        byPlace[place]=stop;stops[#stops+1]=stop
      end
      stop.recipes[#stop.recipes+1]={name=self:RecipeName(key,row.id,row.recipe.name)}
    end
  end
  local points=self:StopMapPoints(stops)
  for _,p in ipairs(points) do p.label=nil end
  return points
end
function CP:ShowCollectionMap(key)
  return self:ShowMap(string.format(L("Fehlende Rezepte · %s"),profName(self,key)),self:CollectionMapPoints(key))
end

-- 1.4.3: one recipe, every vendor that sells it (merchant recipe cards).
function CP:ShowRecipeVendorMap(key,entry)
  local points={}
  for _,v in ipairs(entry and entry.vendors or {}) do
    local note=self:VendorOfferPrice(v)
    if v.restricted then note=note.." · "..L("nicht für dich (Fraktion, Stufe oder Ruf)") end
    local p=point(v.location,"vendor",v.name,note)
    if p then points[#points+1]=p end
  end
  return self:ShowMap(string.format(L("%s · Händler"),entry and entry.name or profName(self,key)),points)
end

function CP:ShowRecipeLearnMap(key,id,target)
  target=target or self:LearnTarget(key,id)
  local p=target and point(target.location,target.kind,target.name,self:LearnLocationText(target))
  if not p then return false end
  return self:ShowMap(self:RecipeName(key,id),{p})
end

local function safe(fn,...)
  if type(fn)~="function" then return nil end
  local ok,a,b=pcall(fn,...)
  if ok then return a,b end
end
local function mapInfo(map)
  return map and C_Map and safe(C_Map.GetMapInfo,map)
end
local function mapName(map,fallback)
  local info=mapInfo(map)
  return info and info.name or fallback or (L("Karte ")..map)
end

-- Use journal-linked portal locations. The shared Blackrock Spire portal is also bundled
-- for clients without the journal API and for QuestieDB records without a dungeon map.
local entranceIndex,entranceScanTime={},nil
local function journalEntrance(map)
  local getEntrances=C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap
  if not (C_Map and type(C_Map.GetMapChildrenInfo)=="function" and type(getEntrances)=="function") then return nil end
  local journal=safe(EJ_GetInstanceForMap,map)
  if not journal or journal==0 then return nil end
  local now=GetTime and GetTime() or 0
  if not entranceIndex[journal] and (not entranceScanTime or now-entranceScanTime>=30) then
    entranceScanTime=now
    local zoneType=Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    for _,continent in ipairs({1414,1415}) do
      for _,zone in ipairs(safe(C_Map.GetMapChildrenInfo,continent,zoneType,true) or {}) do
        for _,entry in ipairs(safe(getEntrances,zone.mapID) or {}) do
          local position=entry.position
          local x,y
          if position then
            x,y=safe(position.GetXY,position)
            if not x then x,y=position.x,position.y end
          end
          if entry.journalInstanceID and type(x)=="number" and type(y)=="number" and x>0 and x<=1 and y>0 and y<=1 then
            entranceIndex[entry.journalInstanceID]=entranceIndex[entry.journalInstanceID]
              or {map=zone.mapID,x=x,y=y,name=entry.name,zone=zone.name}
          end
        end
      end
    end
  end
  return entranceIndex[journal]
end

-- Outside the dungeon use its portal. An interior location without a portal is usable
-- only while the player is already on that map.
local function dropPoint(spawn,name,zone,entrance)
  local info=spawn and mapInfo(spawn.map)
  local dungeonType=Enum and Enum.UIMapType and Enum.UIMapType.Dungeon or 4
  local journal=spawn and safe(EJ_GetInstanceForMap,spawn.map)
  local dungeon=entrance or (info and info.mapType==dungeonType) or (journal and journal>0)
  if dungeon then
    local portal=(entrance and not entrance.approach and entrance) or (spawn and journalEntrance(spawn.map)) or entrance
    if portal then
      local portalName=(portal.name or name).." · "..(portal.approach and L("Instanzzugang") or L("Instanzeingang"))
      return point({map=portal.map,x=portal.x,y=portal.y,name=portalName,zone=mapName(portal.map,portal.zone),indoor=true,approach=portal.approach},
        "drop",portalName,name..(zone and (" · "..zone) or ""))
    end
    if spawn.map~=(C_Map and safe(C_Map.GetBestMapForUnit,"player")) then return nil end
  end
  if not spawn then return nil end
  return point({map=spawn.map,x=spawn.x,y=spawn.y,name=name,zone=mapName(spawn.map,zone)},
    "drop",name,mapName(spawn.map,zone))
end

-- The way into the dungeon an NPC stands in.
function CP:DungeonMapPoints(npc,name)
  local spawns=self:QuestieNpcPoints(npc)
  local map=not spawns[1] and self:QuestieNpcMap(npc)
  local p=dropPoint(spawns[1] or (map and {map=map}),name,self:QuestieNpcZone(npc),self:QuestieNpcEntrance(npc))
  return p and {p} or {}
end
function CP:ShowPlace(heading,location,kind,sub)
  local p=point(location,kind,location and location.name,sub)
  return self:ShowMap(heading,p and {p} or {})
end

function CP:RecipeSourceMapPoints(key,id)
  local catalog=self:RecipeVendorCatalog(key)
  local recipe=catalog and catalog.recipes[id]
  local points,seen={},{}
  if not recipe then return points end
  local function add(p)
    if not p then return end
    local position=p.kind..":"..p.map..":"..p.x..":"..p.y
    local previous=seen[position]
    if previous then
      if p.sub and previous.sub and not previous.sub:find(p.sub,1,true) then previous.sub=previous.sub.."\n"..p.sub end
    else
      seen[position]=p;points[#points+1]=p
    end
  end
  for _,drop in ipairs(self:RecipeDrops(recipe)) do
    if drop.entrance then
      add(dropPoint(nil,drop.name,drop.zone,drop.entrance))
    else
      local spawns=self:QuestieNpcPoints(drop.id)
      local current=C_Map and safe(C_Map.GetBestMapForUnit,"player")
      local selected=drop.location or spawns[1]
      for _,spawn in ipairs(spawns) do if spawn.map==current then selected=spawn;break end end
      local map=not selected and self:QuestieNpcMap(drop.id)
      add(dropPoint(selected or (map and {map=map}),drop.name,drop.zone,self:QuestieNpcEntrance(drop.id)))
    end
  end
  for _,object in ipairs(self:QuestieItemObjects(recipe.item)) do
    local spawns,name=self:QuestieObjectPoints(object)
    if spawns[1] then add(dropPoint(spawns[1],name or L("Beutekiste"))) end
  end
  for _,source in ipairs(recipe.get or {}) do
    local npc=source.kind=="quest" and source.npc and (catalog.npcs or {})[source.npc]
    if npc and npc.map and npc.x and npc.y then
      local location={name=npc.name,zone=npc.zone,map=npc.map,x=npc.x/100,y=npc.y/100}
      add(point(location,"quest",npc.name,source.questName))
    end
  end
  return points
end

function CP:RecipeMapPoints(key,id)
  local points={}
  for _,vendor in ipairs(self:RecipeVendors(key,id,true)) do
    if factionFits(vendor.faction) then
      local note=self:VendorOfferPrice(vendor)
      if vendor.restricted then note=note.." · "..L("nicht für dich (Fraktion, Stufe oder Ruf)") end
      local p=point(vendor.location,"vendor",vendor.name,note)
      if p then points[#points+1]=p end
    end
  end
  for _,p in ipairs(self:RecipeSourceMapPoints(key,id)) do points[#points+1]=p end
  local teacher=self:RecipeTeachers(key,id,300)[1]
  if teacher then
    local p=point(teacher.location,"trainer",teacher.name,teacher.approximate and L("Möglicher Lehrer") or nil)
    if p then points[#points+1]=p end
  end
  return points
end
