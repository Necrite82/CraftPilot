-- Skilling without spending gold on materials: a switch at the top of the skill pages. The auction house is left
-- out; what you do not have is farmed, and the best zone for it is named. Thread, salt and the like still come from
-- the vendor, recipes from the trainer. Which creatures give a material is in ThirdParty/Farming, where they stand
-- comes from the QuestieDB addon.
local _,CP=...
local L=CP.L
-- Nobody of yours can skin or mine it: still possible, but another material is better.
local NO_GATHERER=3

function CP:BuyingOff() return self.db~=nil and self.db.ui.noBuy==true end
function CP:SetBuying(on)
  local off=not on
  if self:BuyingOff()==off then return false end
  self.db.ui.noBuy=off or nil
  self:SkillPolicyChanged()
  local key=self.db.view
  local plan=self.db.plans[key]
  if type(plan)=="table" and plan.autoMode and plan.autoRoute then self:RequestRouteBuild(key,function() CP:FollowPlansSoon() end) end
  self:Render()
  return true
end

-- "skin", "drop", "fish", "disenchant", "mining", "herbalism", or nil when it cannot be farmed.
function CP:FarmKind(item)
  local gather=self.GatheringItems and self.GatheringItems[item]
  if gather then return gather end
  local entry=self.FarmingItems and self.FarmingItems[item]
  return entry and entry[1] or nil
end
local PROFESSION={skin="skinning",fish="fishing",disenchant="enchanting",mining="mining",herbalism="herbalism"}

-- The price planning works with. Without purchases what can be farmed keeps its market price as a measure of the
-- effort, thread and the like cost what the vendor asks, and everything else has none, so only your own stock counts.
function CP:PlanPrice(item)
  local d=self:PriceDetails(item)
  if not self:BuyingOff() then return d end
  local cache=self.planPrices
  if not cache then cache=setmetatable({},{__mode="k"});self.planPrices=cache end
  if cache[d] then return cache[d] end
  local out
  -- Leather and herbs are sold by vendors as well, but that would be the gold you wanted to keep.
  local kind=self:FarmKind(item)
  if kind then
    local effort=d.auction or d.vendor or math.max(100,(self:ItemVendorValue(item) or 0)*4)
    if PROFESSION[kind] and #self:Gatherers(PROFESSION[kind],1)==0 then effort=effort*NO_GATHERER end
    out={price=effort,freshness="farm",source=L("Farmen")}
  elseif d.vendor then out={price=d.vendor,vendor=d.vendor,freshness="vendor",source=L("Haendler")}
  else out={freshness="missing",source=L("unbekannt")} end
  cache[d]=out
  return out
end

-- Where a missing item comes from in this mode: "vendor", "farm", "make" (with the recipe), or "none".
function CP:SupplyKind(item,key,seen)
  local price=self:PlanPrice(item)
  if not self:BuyingOff() then return price.freshness=="vendor" and "vendor" or "ah" end
  if price.freshness=="vendor" then return "vendor" end
  if price.freshness=="farm" then return "farm" end
  seen=seen or {}
  if seen[item] then return "none" end
  seen[item]=true
  local function possible(mats)
    if not next(mats or {}) then return false end
    for mat in pairs(mats) do
      if (self:ItemAvailability(mat) or 0)<=0 and self:SupplyKind(mat,key,seen)=="none" then return false end
    end
    return true
  end
  local found
  for _,m in ipairs(self:ItemMakers(item)) do
    if (not m.alt or m.altSure) and possible(m.recipe.mats) then found=m;break end
  end
  -- not learned yet, but a trainer or vendor has it
  local cap=(self.db.professions[key] or {}).cap or 0
  for _,entry in ipairs(not found and self:BuildOutputIndex()[item] or {}) do
    if entry.key==key and not self:LongCooldown(entry.recipe) and self:CatalogSource(key,entry.id,cap) and possible(entry.recipe.mats) then found=entry;break end
  end
  seen[item]=nil
  if found then return "make",{key=found.key,id=found.id,mats=found.recipe.mats,yield=found.recipe.count or found.recipe.yield or 1,alt=found.alt} end
  return "none"
end

-- Farm places ------------------------------------------------------------------------------------------------------
local function mySide() return type(UnitFactionGroup)=="function" and UnitFactionGroup("player")=="Horde" and "H" or "A" end
-- The other side's starting zones are no place to farm.
local HOME={A={[1426]=true,[1429]=true,[1432]=true,[1436]=true,[1438]=true,[1439]=true},H={[1411]=true,[1412]=true,[1413]=true,[1420]=true,[1421]=true}}
local function outdoors(map)
  if not (C_Map and type(C_Map.GetMapInfo)=="function") then return true end
  local ok,info=pcall(C_Map.GetMapInfo,map)
  if not ok or type(info)~="table" then return false end
  return info.mapType==nil or info.mapType==3
end

-- Every zone with creatures that give the item: how much there is (creatures times chance) and their levels.
local function creatureZones(self,item,entry)
  local side=mySide()
  local zones={}
  for i=2,#entry,2 do
    local npc,chance=entry[i],entry[i+1]/100
    local creature=self:QuestieCreature(npc)
    if creature and not creature.friendly[side] then
      for map,count in pairs(creature.zones) do
        if outdoors(map) then
          local z=zones[map] or {map=map,score=0,levels=0,npcs={}}
          local weight=count*chance*((HOME[side=="H" and "A" or "H"][map]) and .3 or 1)
          zones[map]=z
          z.score=z.score+weight;z.levels=z.levels+weight*(creature.low+creature.high)/2
          z.npcs[#z.npcs+1]={id=npc,weight=weight,low=creature.low,high=creature.high}
        end
      end
    end
  end
  local list={}
  for _,z in pairs(zones) do
    z.level=z.levels/z.score
    table.sort(z.npcs,function(a,b) if a.weight~=b.weight then return a.weight>b.weight end return a.id<b.id end)
    -- the levels of the creatures that make up most of it
    local sum=0
    for _,n in ipairs(z.npcs) do
      if sum<z.score*.8 then z.low=math.min(z.low or n.low,n.low);z.high=math.max(z.high or n.high,n.high) end
      sum=sum+n.weight
    end
    list[#list+1]=z
  end
  return list
end

-- The skill skinning a creature of this level takes.
local function skinSkill(level) return level<=10 and 1 or level<=20 and (level-10)*10 or level*5 end

-- {kind, prof, who, zones={{map,low,high,skill,fits}}}, the best zone for you first.
function CP:FarmInfo(item)
  local kind=self:FarmKind(item)
  if not kind then return nil end
  local prof=PROFESSION[kind]
  local who=prof and self:Gatherers(prof,1) or {}
  local info={kind=kind,prof=prof,who=who,zones={}}
  if kind=="mining" or kind=="herbalism" then
    local gather=self:GatherInfo(item)
    if not gather then return info end
    info.skill=gather.skill
    info.who=self:Gatherers(prof,gather.skill)
    local best=info.who[1] and info.who[1].skill or gather.skill
    for _,z in ipairs(gather.zones) do info.zones[#info.zones+1]={map=z.map,skill=z.skill,score=z.nodes,fits=z.skill<=best} end
  elseif kind=="fish" then
    local pools={}
    for i=2,#self.FarmingItems[item] do pools[self.FarmingItems[item][i]]=1 end
    for _,z in pairs(next(pools) and self:QuestieObjectZones(pools) or {}) do
      if outdoors(z.map) then info.zones[#info.zones+1]={map=z.map,score=z.nodes,fits=true,pool=true} end
    end
  elseif kind=="skin" or kind=="drop" then
    self.farmZones=self.farmZones or {}
    local zones=self.farmZones[item]
    if not zones then
      zones=creatureZones(self,item,self.FarmingItems[item])
      -- do not remember a miss while QuestieDB is not readable yet
      if #zones>0 then self.farmZones[item]=zones end
    end
    local level=type(UnitLevel)=="function" and UnitLevel("player") or 60
    local skill
    if kind=="skin" and who[1] then
      skill=who[1].skill
      if not who[1].me then level=who[1].level or 60 end
    end
    for _,z in ipairs(zones) do
      info.zones[#info.zones+1]={map=z.map,score=z.score,low=z.low,high=z.high,level=z.level,npcs=z.npcs,
        fits=z.level<=level+2 and (not skill or skinSkill(math.floor(z.level))<=skill)}
    end
  end
  table.sort(info.zones,function(a,b)
    if a.fits~=b.fits then return a.fits end
    -- nothing fits yet: the easiest first
    if not a.fits and (a.level or a.skill or 0)~=(b.level or b.skill or 0) then return (a.level or a.skill or 0)<(b.level or b.skill or 0) end
    if a.score~=b.score then return a.score>b.score end
    return a.map<b.map
  end)
  for i=#info.zones,4,-1 do info.zones[i]=nil end
  return info
end

local function zoneText(self,z)
  local name=self:ZoneName(z.map)
  if z.low then return name.." ("..string.format(z.low==z.high and L("Stufe %d") or L("Stufe %d–%d"),z.low,z.high)..")" end
  return name
end
-- The best zone in a few words for the step lines, nil when none is known.
function CP:FarmZoneText(item)
  local info=self:FarmInfo(item)
  return info and info.zones[1] and self:ZoneName(info.zones[1].map) or nil
end
function CP:FarmText(item)
  local info=self:FarmInfo(item)
  if not info then return nil end
  if info.kind=="disenchant" then return L("Durch Entzaubern grüner und blauer Ausrüstung"),info end
  local first=info.zones[1]
  local lines={}
  if first then
    lines[1]=L("Am besten zu farmen in: ")..zoneText(self,first)
    local more={}
    for i=2,#info.zones do if info.zones[i].fits==first.fits then more[#more+1]=zoneText(self,info.zones[i]) end end
    if #more>0 then lines[1]=lines[1].."\n"..L("Auch gut: ")..table.concat(more,", ") end
    if not first.fits then lines[#lines+1]=(first.level or info.kind=="skin") and L("Noch zu schwer: Stufe oder Kürschnerei reicht dort nicht.") or L("Noch zu schwer: der Sammelberuf reicht dort nicht.") end
  elseif info.kind=="fish" then lines[1]=L("Selbst angeln · für diesen Fisch ist kein bestes Gebiet hinterlegt")
  elseif not self:QuestieProvider() then lines[1]=L("Farmgebiete zeigt CraftPilot mit dem Addon QuestieDB.")
  else lines[1]=L("Kein gutes Farmgebiet bekannt") end
  if info.prof then
    local prof=self.Data.professions[info.prof]
    local name=prof and prof.name or ({skinning=L("Kürschnerei"),fishing=L("Angeln")})[info.prof] or info.prof
    local names={};for i,w in ipairs(info.who) do if i<=2 then names[#names+1]=w.name end end
    lines[#lines+1]=name..(info.skill and " "..info.skill or "").." · "..(#names>0 and L("kann: ")..table.concat(names,", ") or L("kann noch keiner deiner Charaktere"))
  end
  return table.concat(lines,"\n"),info
end

-- One card per material to farm: {id, n}.
function CP:FarmOnlyCards(rows)
  local cards={}
  for _,row in ipairs(rows) do
    local text,info=self:FarmText(row.id)
    local map=info and info.zones[1] and info.kind~="disenchant"
    local item=row.id
    cards[#cards+1]={title=row.n.."× "..self:ItemName(item),detail=text or "",footer=map and L("Klick: Farmgebiet auf der Karte zeigen") or "",
      color=info and info.zones[1] and info.zones[1].fits and "green" or "blue",tooltipItem=item,showMarket=false,
      action=map and function() CP:ShowFarmMap(item) end or nil}
  end
  if #cards>0 then table.insert(cards,1,{sectionHeader=true,title=L("SELBST FARMEN")}) end
  return cards
end

function CP:ShowFarmMap(item)
  local info=self:FarmInfo(item)
  if not info or not info.zones[1] then return false end
  if info.kind=="mining" or info.kind=="herbalism" then return self:ShowGatherMap(item) end
  local best={};for _,z in ipairs(info.zones) do if z.fits==info.zones[1].fits then best[z.map]=true end end
  -- Hundreds of creatures would hide the map: one mark for each small patch.
  local points,marked={},{}
  local function add(spawns,name)
    name=name or self:ItemName(item)
    for _,s in ipairs(spawns) do
      local patch=s.map..":"..math.floor(s.x*25)..":"..math.floor(s.y*25)
      if best[s.map] and not marked[patch] then
        marked[patch]=true
        points[#points+1]={map=s.map,x=s.x,y=s.y,kind="node",title=name,icon="Interface\\Icons\\"..(info.kind=="fish" and "Trade_Fishing" or "INV_Misc_Pelt_Wolf_01"),
          location={name=name,zone=self:ZoneName(s.map),map=s.map,x=s.x,y=s.y}}
      end
    end
  end
  if info.kind=="fish" then
    for i=2,#self.FarmingItems[item] do add(self:QuestieObjectPoints(self.FarmingItems[item][i])) end
  else
    local seen={}
    for _,z in ipairs(info.zones) do
      for _,n in ipairs(z.npcs) do if not seen[n.id] then seen[n.id]=true;add(self:QuestieNpcPoints(n.id)) end end
    end
  end
  return self:ShowMap(self:ItemName(item),points,info.zones[1])
end
