-- 2.1.9: where a recipe is made. Anvils and forges on the map, camp stations with their blueprint, and no plan that
-- leans on a tanning rack nobody has.
local CP=...
local L=CP.L
local db=CP.db
local saved={db.professions,db.recipes,db.plans,db.projects,db.raidStock,db.mode,UnitLevel,CP.ItemAvailability,CP.AvailableForPlan,
  CP.PriceDetails,CP.OwnsProfession,UnitFactionGroup,C_Map.GetBestMapForUnit,C_Map.GetMapInfo,CP.QuestieNpcEntrance}
local stock={}
local map,side=1456,"Horde"
UnitFactionGroup=function() return side end
C_Map.GetBestMapForUnit=function() return map end
local parents={[1456]=1414,[1454]=1414,[1457]=1414,[1412]=1414,[1450]=1414,[1458]=1415,[1453]=1415,[1455]=1415,[1420]=1415}
C_Map.GetMapInfo=function(id) return {name="Zone"..id,mapID=id,mapType=3,parentMapID=parents[id] or 947} end
UnitLevel=function() return 60 end
CP.OwnsProfession=function() return true end
CP.ItemAvailability=function(_,id) local n=stock[id] or 0;return n,n,0,true,true,0,0 end
CP.AvailableForPlan=function(_,id) return stock[id] or 0 end
CP.PriceDetails=function(_,id) local v=20+(id*7919)%180;return {price=v,auction=v,ageDays=0,freshness="fresh"} end
db.plans,db.projects,db.raidStock,db.mode={},nil,nil,"cash"
db.professions={leatherworking={skill=125,cap=225},tailoring={skill=125,cap=225},blacksmithing={skill=50,cap=75}}
db.recipes={leatherworking={},tailoring={},blacksmithing={},mining={}}

-- every recipe that needs a place says so, in words the player's language knows
local kinds={}
for id,kind in pairs(CP.PLACES.recipes) do
  local station=CP:RecipeStation(id)
  assert(station and station.name and CP.PLACES.kinds[kind],"place without a name")
  kinds[kind]=id
end
for kind,id in pairs(kinds) do
  local text=CP:StationText(id)
  assert(text and text:find(L("Herstellungsort: "),1,true)==1 and not text:find("nil",1,true),"text for "..CP.PLACES.kinds[kind].name)
  assert(CP.PLACES.kinds[kind].camp==nil or CP.PLACES.spots[kind] or CP:RecipeStation(id).camp,"camp station found in the camp data: "..kind)
end
assert(CP:StationText(2881)==nil,"Light Leather is made anywhere")

-- anvil: in your zone, else the capital on your continent; never the other faction's
local anvil=2661
local at=CP:NearestStation(CP:RecipeStation(anvil));assert(at==1456)
map=1412;assert(CP:NearestStation(CP:RecipeStation(anvil))==1412)
map=1420;at=CP:NearestStation(CP:RecipeStation(3292));assert(at,"an anvil from Tirisfal")
for _,p in ipairs((CP:StationMapPoints(anvil))) do assert(p.map~=1453 and p.map~=1455,"no anvil in Stormwind for the Horde") end
side="Alliance";map=1450
at=CP:NearestStation(CP:RecipeStation(anvil));assert(at==1453 or at==1455 or at==1450)
for _,p in ipairs((CP:StationMapPoints(anvil))) do assert(p.map~=1454 and p.map~=1456) end
side="Horde";map=1450
assert(CP:ShowStationMap(anvil) and select(2,CP:MapPointsShown())[1].map==1454 or select(2,CP:MapPointsShown())[1].map==1450 or
  select(2,CP:MapPointsShown())[1].map==1456,"the map opens at the nearest anvil")

-- tanning rack: missing, then learnable, then in the bags
local rack,maker,leather=279941,1263031
for id,kind in pairs(CP.PLACES.recipes) do local r=CP:Catalog("leatherworking").recipes[id];if kind==2249 and r and not r.unavailable then leather=id end end
assert(leather and CP:StationMissing(leather))
local text=CP:StationText(leather)
assert(text:find(L("fehlt dir"),1,true) and text:find("125",1,true),text)
assert(text:find("Razorclaw",1,true) and text:find("Shadowfang Keep",1,true),"the boss of the blueprint: "..text)
assert(CP:StationHasMap(leather) and CP:ShowStationMap(leather) and CP:MapPointsShown()[1].map==1421,"the way to Shadowfang Keep")
db.recipes.leatherworking[maker]={name="Tanning Rack",learned=true}
assert(not CP:StationMissing(leather) and CP:StationText(leather):find(L("selbst herstellen, dann neben einem Lagerfeuer aufstellen"),1,true))
db.recipes.leatherworking[maker]=nil;stock[rack]=1
assert(not CP:StationMissing(leather) and CP:StationText(leather):find(L("liegt bereit, neben einem Lagerfeuer aufstellen"),1,true))
stock[rack]=nil

-- the plan: a station out of reach only where nothing else goes on, also for learned recipes
for _,key in ipairs({"leatherworking","tailoring"}) do
  for _,learned in ipairs({false,true}) do
    db.recipes[key]={}
    if learned then
      for id,r in pairs(CP:Catalog(key).recipes) do
        if CP:StationMissing(id) and not r.unavailable then db.recipes[key][id]={name=r.name,learned=true} end
      end
    end
    CP.pathCache=nil;CP:InvalidateReservations()
    local path=CP:CheapestPath(key)
    for _,s in ipairs(path.segments) do
      if CP:StationMissing(s.id) then
        for k=s.first,s.last-1 do for id,r in pairs(CP:Catalog(key).recipes) do
          assert(r.guess or CP:StationMissing(id) or not CP:CatalogSource(key,id,k) or CP:CatalogSkillChance(r,k)<=0,
            key.." "..k..": "..tostring(r.name).." needs no station")
        end end
      end
    end
  end
end

-- main professions name the trainer of the next rank too, on your continent
map=1456
db.professions.blacksmithing={skill=60,cap=75}
local gate=CP:RankGate("blacksmithing")
local trainer=select(3,CP:TrainerChoices("blacksmithing"))
assert(trainer and gate.text:find(trainer.name,1,true) and gate.text:find(trainer.zone,1,true),gate.text)
assert(CP:MapContinent(trainer.map)==1414 or not CP:MapContinent(trainer.map),"trainer on this continent")

db.professions,db.recipes,db.plans,db.projects,db.raidStock,db.mode,UnitLevel,CP.ItemAvailability,CP.AvailableForPlan,
  CP.PriceDetails,CP.OwnsProfession,UnitFactionGroup,C_Map.GetBestMapForUnit,C_Map.GetMapInfo,CP.QuestieNpcEntrance=(unpack or table.unpack)(saved,1,15)
CP.pathCache=nil;CP:InvalidateReservations()
print("PASS: 2.1.9 crafting places: anvils on the map, camp stations with their blueprint, no plan around a missing rack")
