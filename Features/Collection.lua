-- 1.3.0: recipe collection. Which recipes of a profession are still missing, how far the collection is, filters by
-- source (trainer, vendor, reputation, quest, drop) and a tour through the missing recipes of the current zone.
-- The wishlist is part of it: wished recipes come first and keep their star.
local _,CP=...
local L=CP.L

local KINDS={{key="all",label="Alle"},{key="trainer",label="Lehrer"},{key="vendor",label="Händler"},{key="rep",label="Ruf"},{key="quest",label="Quest"},{key="drop",label="Drop"},{key="wish",label="Wunsch"}}
CP.CollectionKinds=KINDS

-- Source kinds of one recipe (a recipe can have several).
function CP:RecipeSourceKinds(recipe)
  local kinds={}
  for _,s in ipairs(recipe and recipe.get or {}) do
    if s.kind=="vendor" and (s.rep or s.favor or s.favorStanding) then kinds.rep=true
    elseif s.kind=="vendor" then kinds.vendor=true
    elseif s.kind=="trainer" or s.kind=="quest" or s.kind=="drop" then kinds[s.kind]=true end
  end
  if recipe and recipe.rep then kinds.rep=true end
  return kinds
end

-- Collection state of a profession: learned and missing rows (wished first, then by skill). Recipes
-- without a confirmed way into the game yet are listed apart and do not count towards the total.
function CP:RecipeCollection(key)
  local catalog=self:RecipeVendorCatalog(key)
  local native=(self.db.recipes[key] or {})
  local owned=self:OwnsProfession(key)
  local learned,missing,pending={},{},{}
  local function add(id,recipe)
    local live=native[id]
    local known=live and live.learned
    if not live then
      for _,source in ipairs(recipe.get or {}) do
        if source.kind=="start" then known=owned;break end
      end
    end
    local rows=known and learned or (recipe.unavailable and pending) or missing
    rows[#rows+1]={id=id,recipe=recipe,kinds=self:RecipeSourceKinds(recipe),
      learn=recipe.learn or 0,wished=not known and self:IsWished(key,id) or false}
  end
  for id,recipe in pairs(catalog and catalog.recipes or {}) do
    if type(recipe)=="table" then add(id,recipe) end
  end
  for id,recipe in pairs(native) do
    if type(id)=="number" and type(recipe)=="table" and not (catalog and catalog.recipes[id]) then add(id,recipe) end
  end
  local function order(a,b)
    if a.wished~=b.wished then return a.wished end
    if a.learn~=b.learn then return a.learn<b.learn end
    return a.id<b.id
  end
  table.sort(missing,order);table.sort(learned,order);table.sort(pending,order)
  return {total=#learned+#missing,learned=#learned,known=learned,missing=missing,pending=pending}
end

-- Where a missing recipe is, if known: vendor or boss location (RecipeGoTo).
local function zoneOf(self,key,row)
  local go=self.RecipeGoTo and self:RecipeGoTo(key,row.id)
  return go and go.location and go.location.zone,go
end

local function playerMap()
  return C_Map and type(C_Map.GetBestMapForUnit)=="function" and C_Map.GetBestMapForUnit("player")
end

-- Map points per recipe for the recipe page. "Only this zone" needs them for every recipe of the
-- profession, so they are kept until the player changes map or profession, at most a minute.
local pointCache={}
function CP:CachedRecipeMapPoints(key,id)
  local map=playerMap() or 0
  local now=GetTime and GetTime() or 0
  if pointCache.key~=key or pointCache.map~=map or now-(pointCache.time or 0)>60 or now<(pointCache.time or 0) then
    pointCache={key=key,map=map,time=now,rows={}}
  end
  local points=pointCache.rows[id]
  if not points then
    points=self:RecipeMapPoints(key,id)
    pointCache.rows[id]=points
  end
  return points
end

function CP:CurrentZoneName()
  if type(GetRealZoneText)=="function" then local z=GetRealZoneText();if type(z)=="string" and z~="" then return z end end
  if type(GetZoneText)=="function" then local z=GetZoneText();if type(z)=="string" and z~="" then return z end end
  return nil
end

-- Missing recipes in the current zone, as tour stops (one stop per place).
function CP:CollectionZoneStops(key)
  local zone=self:CurrentZoneName()
  if not zone then return {},nil end
  local map=playerMap()
  local stops,byPlace={},{}
  for _,row in ipairs(self:RecipeCollection(key).missing) do
    local z,go=zoneOf(self,key,row)
    if go and (z==zone or go.location.map==map) then
      local place=go.label..":"..go.location.map..":"..go.location.x..":"..go.location.y
      local stop=byPlace[place]
      if not stop then
        stop={kind=go.kind,name=go.label,location=go.location,recipes={},seen={},cost=0}
        byPlace[place]=stop;stops[#stops+1]=stop
      end
      stop.recipes[#stop.recipes+1]={id=row.id,name=self:RecipeName(key,row.id,row.recipe.name),at=row.learn}
    end
  end
  return stops,zone
end

function CP:StartCollectionTour(key)
  local stops,zone=self:CollectionZoneStops(key)
  if #stops==0 then self:Say(L("In diesem Gebiet fehlt dir kein Rezept mit bekanntem Ort."));return false end
  self.tour={key=key,stops=stops,index=1,collection=true}
  if self.GoTourStop then self:GoTourStop() end
  self:Say(string.format(L("Sammeltour %s: %d Halte · Wegpunkt zum ersten gesetzt."),zone,#stops))
  return true
end

function CP:CollectionView(key)
  self.collectionViews=self.collectionViews or {}
  self.collectionViews[key]=self.collectionViews[key] or {query="",knownPage=1,missingPage=1,pendingPage=1}
  return self.collectionViews[key]
end

local PAGE_SIZE=24
local EXPAND="|TInterface\\Buttons\\UI-PlusButton-Up:12:12:0:0|t "
local COLLAPSE="|TInterface\\Buttons\\UI-MinusButton-Up:12:12:0:0|t "

function CP:CollectionCards(key)
  local c=self:RecipeCollection(key)
  if c.total==0 then return {{title=L("Keine Rezepte für diesen Beruf hinterlegt"),color="blue"}} end
  local view=self:CollectionView(key)
  local filter=self.db.ui.collectFilter or "all"
  local zone=view.onlyZone and self:CurrentZoneName()
  local map=view.onlyZone and playerMap()
  local query=view.query:lower():match("^%s*(.-)%s*$")
  local cards={}
  local function append(rows,label,pageKey,expanded,action)
    local matched={}
    for _,row in ipairs(rows) do
      local name=self:RecipeName(key,row.id,row.recipe.name)
      if (filter=="all" or row.kinds[filter] or (filter=="wish" and row.wished)) and (query=="" or name:lower():find(query,1,true)
        or tostring(row.id)==query or tostring(row.recipe.item)==query) then
        local points
        if view.onlyZone then
          points=self:CachedRecipeMapPoints(key,row.id)
          for _,p in ipairs(points) do
            if p.map==map or p.location.zone==zone then matched[#matched+1]={row=row,name=name,points=points};break end
          end
        else
          matched[#matched+1]={row=row,name=name}
        end
      end
    end
    local pages=math.max(1,math.ceil(#matched/PAGE_SIZE))
    local page=math.min(view[pageKey],pages)
    view[pageKey]=page
    local title=label.." ("..#matched..(#matched~=#rows and "/"..#rows or "")..")"
    if action then title=(expanded and COLLAPSE or EXPAND)..title end
    local paging={}
    local function step(delta)
      return function() view[pageKey]=page+delta;CP:Render() end
    end
    if expanded then
      if page<pages then paging[#paging+1]={label=L("Weiter").." >",action=step(1)} end
      if page>1 then paging[#paging+1]={label="< "..L("Zurück"),action=step(-1)} end
      if pages>1 then title=title.."  ·  "..page.."/"..pages end
    end
    cards[#cards+1]={sectionHeader=true,title=title,action=action,buttons=paging}
    if not expanded then return end
    for i=(page-1)*PAGE_SIZE+1,math.min(page*PAGE_SIZE,#matched) do
      local entry=matched[i]
      local row,id=entry.row,entry.row.id
      local points=entry.points or self:CachedRecipeMapPoints(key,id)
      local aim=#points>0 and function() CP:ShowMap(entry.name,points) end or nil
      local buttons={}
      if aim then buttons[#buttons+1]={label=L("Karte"),action=aim} end
      local toggle
      if pageKey=="missingPage" then
        toggle=function() CP:ToggleWish(key,id);CP:Render() end
        buttons[#buttons+1]={label=row.wished and L("Von der Wunschliste") or L("Auf die Wunschliste"),action=toggle}
      end
      local source=self:RecipeSourceText(key,id)
      if source==L("Quelle unbekannt") then
        if points[1] then source=points[1].title
        elseif row.recipe.unavailable then source=L("Bezugsquelle noch offen") end
      end
      local place=not row.recipe.unavailable and self:StationText(id)
      if place then
        source=source.."\n"..place
        if self:StationHasMap(id) then table.insert(buttons,math.min(2,#buttons+1),{label=L("Herstellungsort"),action=function() CP:ShowStationMap(id) end}) end
      end
      cards[#cards+1]={title=(row.wished and self.WISH_MARK or "")..entry.name,detail=source,
        footer=row.learn>0 and (L("ab Skill ")..row.learn) or "",buttons=buttons,
        color=row.wished and "gold" or (pageKey=="knownPage" and "green" or "blue"),
        icon=self:RecipeIcon(key,id),tooltipItem=row.recipe.item or row.recipe.makes,tooltipSpell=id,
        recipeKey=key,recipeID=id,showMarket=false,action=aim,rightAction=toggle}
    end
    if #matched==0 then cards[#cards+1]={title=L("Keine passenden Rezepte"),color="blue"} end
    if #paging>0 then cards[#cards+1]={sectionHeader=true,title=page.."/"..pages,buttons=paging} end
  end
  append(c.known,L("Gelernt"),"knownPage",view.knownOpen,function()
    view.knownOpen=not view.knownOpen;CP:Render()
  end)
  append(c.missing,L("Fehlend"),"missingPage",true)
  if #c.pending>0 then
    append(c.pending,L("Noch nicht verfügbar"),"pendingPage",view.pendingOpen,function()
      view.pendingOpen=not view.pendingOpen;CP:Render()
    end)
  end
  return cards
end
