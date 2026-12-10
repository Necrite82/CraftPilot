-- 1.4.2: a plan from 1 to 300 for cooking and first aid (full catalog, start recipes, vendor recipes, no holiday vendors).
local CP=...
local saved={price=CP.PriceDetails,cook=CP.db.professions.cooking,aid=CP.db.professions.firstaid,
  rc=CP.db.recipes.cooking,ra=CP.db.recipes.firstaid,pc=CP.db.plans.cooking,pa=CP.db.plans.firstaid}
CP.PriceDetails=function(self,id) local d=saved.price(self,id) or {};if not d.price then d.price=100;d.auction=100 end;return d end
CP.pathCache=nil;CP.pathCaches={}
assert(CP:Catalog("cooking") and CP:Catalog("firstaid"),"full catalog for cooking and first aid")
assert(not CP.CatalogData.cooking.recipes[8604].unavailable,"Herb Baked Egg comes with the profession")
local cookie=CP.CatalogData.cooking.recipes[21143]
assert(cookie.get[1].event=="winterveil","Winter Veil vendor marked")
for _,key in ipairs({"cooking","firstaid"}) do
  CP.db.professions[key]={skill=1,cap=75};CP.db.recipes[key]={};CP.db.plans[key]=nil
  local p=CP:PlanFor(key)
  assert(CP:SetPlanRange(key,1,300))
  local route=assert(CP:GenerateAutomaticRoute(key,1,300,p.preferences,p.materialPreferences,{}))
  assert(route.reached==300,key.." plan reaches 300, got "..tostring(route.reached))
  for _,s in ipairs(route.steps) do assert(s.id~=21143 and s.id~=21144,"no holiday recipe in the plan") end
  if key=="firstaid" then
    local vendor=false
    for _,s in ipairs(route.steps) do if s.source=="vendor" then vendor=true end end
    assert(vendor,"first aid uses the vendor manuals between 180 and 240")
  end
end
CP.PriceDetails=saved.price
CP.db.professions.cooking,CP.db.professions.firstaid,CP.db.recipes.cooking,CP.db.recipes.firstaid,CP.db.plans.cooking,CP.db.plans.firstaid=
  saved.cook,saved.aid,saved.rc,saved.ra,saved.pc,saved.pa
CP.pathCache=nil;CP.pathCaches={};CP:InvalidateReservations()
print("PASS: 1.4.2 plan 1-300 for cooking and first aid: start and vendor recipes, no holiday vendors")

-- Check the real catalogs across the whole range with an empty spellbook and both factions.
-- This tests candidate coverage, independently of the player's stock or AH prices.
local originalDB,originalLevel,originalFaction=CP.db,UnitLevel,UnitFactionGroup
CP.db={ui={allowYellow=true,allowGreen=true},professions={},recipes={},plans={},includeBank=false}
UnitLevel=function() return 60 end
for _,faction in ipairs({"Alliance","Horde"}) do
  UnitFactionGroup=function() return faction end
  for _,key in ipairs(CP.Data.order) do
    local prof=CP.Data.professions[key]
    if CP:Catalog(key) and not (prof.gathering and not prof.crafting) then
      CP.db.professions[key]={skill=1,cap=300}
      CP.db.recipes[key]={}
      local seen={}
      for skill=1,299 do
        local candidates=CP:CatalogCandidateRecipes(key,skill)
        assert(#candidates>0,string.format("%s %s has no candidate at %d",faction,key,skill))
        for _,entry in ipairs(candidates) do seen[entry.source]=true end
      end
      assert(seen.trainer and seen.vendor,faction.." "..key.." should consider both recipe sources")
    end
  end
end
CP.db,UnitLevel,UnitFactionGroup=originalDB,originalLevel,originalFaction
print("PASS: vendor and trainer candidates for all eight crafting professions at every skill from 1 to 299, both factions")
