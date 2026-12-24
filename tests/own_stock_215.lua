-- 2.1.5: what you own is used first, only the difference is bought; learning as far as the cap; cooldown crafts.
local CP=...
local db=CP.db
local saved={avail=CP.ItemAvailability,plan=CP.AvailableForPlan,price=CP.PriceDetails,profs=db.professions,recipes=db.recipes,plans=db.plans,
  mode=db.mode,cache=CP.pathCache,level=UnitLevel,owns=CP.OwnsProfession,own=CP.OwnStock,missing=CP.BasketMissing,raw=CP.RawItemCount,
  bank=CP.BankCount,mail=CP.OwnMail,list=db.manualShopping,since=db.manualSince,hidden=db.basketHidden,render=CP.Render,round=CP.shopRound,
  knownOnly=db.ui.knownRecipesOnly,reliable=db.ui.preferReliableSkill,alts=db.ui.includeAlts,stale=CP.pathCaches,projects=db.projects,raid=db.raidStock,capture=db.lastCapture}
local WOOL,POTION,BANDAGE=2592,1244433,3278
local stock={[WOOL]=70}
UnitLevel=function() return 60 end
CP.Render=function() end
CP.OwnsProfession=function() return true end
CP.ItemAvailability=function(_,id) local n=stock[id] or 0;return n,n,0,true,true,0,0 end
CP.AvailableForPlan=function(_,id) return stock[id] or 0 end
CP.PriceDetails=function(_,id) local v=id==WOOL and 400 or 100;return {price=v,auction=v,ageDays=0,freshness="fresh"} end
db.professions={firstaid={skill=131,cap=150}}
db.recipes={firstaid={[POTION]={learned=true,name="Heiltrank",difficulty=0,snapshotSkill=131,mats={{3372,1},{2692,1},{2453,1}}},
  [BANDAGE]={learned=true,name="Schwerer Wollverband",difficulty=1,snapshotSkill=131,mats={{WOOL,2}}}}}
db.lastCapture={key="firstaid",skill=131}
db.plans={};db.projects=nil;db.raidStock=nil;db.mode="cash";db.ui.knownRecipesOnly=true;db.ui.includeAlts=false
local function path() CP.pathCache=nil;CP:InvalidateReservations();return CP:CheapestPath("firstaid") end

-- 70 wool in the bags, nothing for the potion: the bandage comes first although the potion is the cheaper buy.
local p=path()
assert(p.reached==150 and #p.segments==1 and p.segments[1].id==BANDAGE,"Seventy wool are used first")
assert(p.total<1,"and cost nothing")
local rec=CP:Recommendation("firstaid")
assert(rec and rec.id==BANDAGE,"The recommendation says the same")
local route=CP:GenerateAutomaticRoute("firstaid",131,150)
assert(route.steps[1].id==BANDAGE,"and so does the plan")
for _,m in ipairs(route.materials or {}) do assert(m.id~=WOOL or (m.missing or 0)==0,"Nothing to buy for it") end

-- With only a little wool it is used up, then the cheaper buy goes on.
stock[WOOL]=12
p=path()
assert(p.segments[1].id==BANDAGE and p.segments[2].id==POTION and p.segments[1].last<150,"Own wool first, then the cheaper way")
-- Nothing there at all: the market decides. Counting own things at their price does so too.
stock[WOOL]=nil;assert(path().segments[1].id==POTION)
stock[WOOL]=70;db.mode="value";assert(path().segments[1].id==POTION,"Material value: own stock has its price");db.mode="cash"
-- An item nobody sells counts as long as it lasts.
local price=CP.PriceDetails
CP.PriceDetails=function(_,id) if id==WOOL then return {freshness="missing"} end;return price(_,id) end
assert(path().segments[1].id==BANDAGE);CP.PriceDetails=price

-- Long ways are planned to the end, with every recipe worth its fee.
db.ui.knownRecipesOnly=false;stock={}
for _,key in ipairs({"leatherworking","tailoring","engineering"}) do
  db.professions={[key]={skill=1,cap=300}};db.recipes={[key]={}}
  for id,r in pairs(CP:Catalog(key).recipes) do if (r.learn or 1)<=1 then db.recipes[key][id]={learned=true,name=r.name,difficulty=0,mats={}}
    for item,n in pairs(r.mats) do table.insert(db.recipes[key][id].mats,{item,n}) end end end
  CP.pathCache=nil
  local long=CP:CheapestPath(key,1,300)
  assert(long.reached==300,key.." ends at "..long.reached)
end

-- Not only wool: in every crafting profession, at several skills, each known recipe whose materials lie in the bags
-- beats the recipes whose materials would have to be bought.
db.ui.preferReliableSkill=false -- with it green has to be another quarter cheaper
local checked,professions,dear,away,failed=0,0,0,0,{}
for _,key in ipairs({"alchemy","blacksmithing","cooking","enchanting","engineering","firstaid","leatherworking","tailoring"}) do
  local before=checked
  for _,skill in ipairs({40,90,140,190,240,280}) do
    db.professions={[key]={skill=skill,cap=300}};db.recipes={[key]={}}
    local usable={}
    for id,r in pairs(CP:Catalog(key).recipes) do
      local chance=CP:CatalogSkillChance(r,skill)
      if (r.learn or 1)<=skill and chance>0 and next(r.mats or {}) and not CP:LongCooldown(r) and not r.unavailable and not r.twin then
        local mats={};for item,n in pairs(r.mats) do mats[#mats+1]={item,n} end
        db.recipes[key][id]={learned=true,name=r.name,mats=mats,difficulty=CP:ReferenceDifficulty(r.colors,skill),snapshotSkill=skill}
        usable[#usable+1]=id
      end
    end
    for _,id in ipairs(usable) do
      stock={};for item,n in pairs(CP:Catalog(key).recipes[id].mats) do stock[item]=n*40 end
      CP.pathCache=nil;CP:InvalidateReservations()
      local found=CP:CheapestPath(key,skill,skill+1)
      local first=found and found.segments[1]
      checked=checked+1
      -- Another recipe may win when the same stock makes it too. Buying wins only where the own materials for the
      -- point are worth more than fifty times as much: nobody burns a pile of rare bars to save a few copper.
      local value,recipe=0,CP:Catalog(key).recipes[id]
      for item,n in pairs(recipe.mats) do value=value+n*CP:PriceDetails(item).price end
      value=value/CP:RecipeChanceAt(key,id,recipe,skill)
      if first and first.cost>=1 and value>=first.cost*50 then dear=dear+1
      elseif CP:StationMissing(id) then away=away+1 -- no fermenter, no black anvil: it stays the last way out
      elseif not first or first.cost>=1 then failed[#failed+1]=key.." "..skill.." "..id.." -> "..tostring(first and first.id).." costs "..tostring(first and first.cost) end
    end
  end
  assert(checked>before,"No recipe checked for "..key);professions=professions+1
end
assert(#failed==0,#failed.." of "..checked..": "..table.concat(failed,"; ",1,math.min(5,#failed)))
print("Info: own stock first in "..professions.." professions, "..checked.." cases, "..dear.." too dear to burn")

-- The dearest material of a safe recipe lies on a twink, the small rest comes from the vendor: that goes before
-- thirty green crafts bought at the auction house, and before any other purchase from scratch at half the price.
-- First aid takes one material only and has no such case.
local flat=CP.PriceDetails
local main,rest
CP.PriceDetails=function(_,id) local v=id==main and 290 or rest and rest[id] and 40 or 25;return {price=v,auction=v,ageDays=0,freshness="fresh"} end
for _,reliable in ipairs({true,false}) do
  db.ui.preferReliableSkill=reliable
  local tried,bad=0,{}
  for _,key in ipairs({"alchemy","blacksmithing","cooking","enchanting","engineering","firstaid","leatherworking","tailoring"}) do
    for _,skill in ipairs({60,122,170,230,280}) do
      db.professions={[key]={skill=skill,cap=300}};db.recipes={[key]={}}
      local safe={}
      for id,r in pairs(CP:Catalog(key).recipes) do
        local chance=CP:CatalogSkillChance(r,skill)
        if (r.learn or 1)<=skill and chance>0 and next(r.mats or {}) and not CP:LongCooldown(r) and not r.unavailable and not r.twin then
          local mats={};for item,n in pairs(r.mats) do mats[#mats+1]={item,n} end
          db.recipes[key][id]={learned=true,name=r.name,mats=mats,difficulty=CP:ReferenceDifficulty(r.colors,skill),snapshotSkill=skill}
          local others=0;for _,m in ipairs(mats) do others=others+m[2] end
          -- one spice beside the meat
          if chance>=.99 and #mats==2 and others<=3 then safe[#safe+1]=id end
        end
      end
      for _,id in ipairs(safe) do
        rest={};main=nil
        for item,n in pairs(CP:Catalog(key).recipes[id].mats) do if not main or n>CP:Catalog(key).recipes[id].mats[main] or (n==CP:Catalog(key).recipes[id].mats[main] and item<main) then main=item end end
        for item in pairs(CP:Catalog(key).recipes[id].mats) do if item~=main then rest[item]=true end end
        stock={[main]=30};CP.pathCache=nil;CP:InvalidateReservations()
        local found=CP:CheapestPath(key,skill,skill+1)
        local first=found and found.segments[1]
        tried=tried+1
        local uses=first and (found.needs[main] or 0)>0
        if not uses then bad[#bad+1]=key.." "..skill.." "..id.." -> "..tostring(first and first.id).." costs "..tostring(first and first.cost) end
      end
    end
  end
  assert(tried>=40 and #bad==0,#bad.." of "..tried..": "..table.concat(bad,"; ",1,math.min(5,#bad)))
end
CP.PriceDetails=flat;db.ui.preferReliableSkill=false;stock={}
assert(CP:LongCooldown({cooldown=86400}) and not CP:LongCooldown({cooldown=3}) and not CP:LongCooldown({}))

-- Shopping round: fetching letters buys nothing, vendor and auction house add up.
local bags,mail=0,6
CP.RawItemCount=function() return bags end
CP.BankCount=function() return 0,false,true end
CP.OwnMail=function() return mail,true end
local e={id=WOOL,need=10,start=CP:OwnStock(WOOL)}
bags,mail=6,0;assert(CP:RoundRemaining(e)==10,"Six from the mailbox were there before")
bags=8;assert(CP:RoundRemaining(e)==8);mail=3;assert(CP:RoundRemaining(e)==5,"Won at the auction house, waiting in the mail")

-- An item taken off the basket comes back when you add it yourself.
db.manualShopping={};db.manualSince=nil
CP:BasketHidden()[WOOL]=true
CP:ChangePersonalShopping(WOOL,4);assert(not CP:BasketHidden()[WOOL],"Wanted again")
assert(CP:RemoveBoughtItems()==0);bags=12;assert(CP:RemoveBoughtItems()==1)

CP.ItemAvailability,CP.AvailableForPlan,CP.PriceDetails,db.professions,db.recipes,db.plans,db.mode,UnitLevel,CP.OwnsProfession,CP.RawItemCount,
  CP.BankCount,CP.OwnMail,db.manualShopping,db.manualSince,db.basketHidden,CP.Render,db.ui.knownRecipesOnly,db.ui.includeAlts,db.projects,db.raidStock=
  saved.avail,saved.plan,saved.price,saved.profs,saved.recipes,saved.plans,saved.mode,saved.level,saved.owns,saved.raw,saved.bank,saved.mail,
  saved.list,saved.since,saved.hidden,saved.render,saved.knownOnly,saved.alts,saved.projects,saved.raid
db.lastCapture=saved.capture;db.ui.preferReliableSkill=saved.reliable;CP.pathCache=nil;CP.basketUndo=nil;CP:InvalidateReservations()
print("PASS: 2.1.5 own stock first, whole skill paths, shopping round with letters")

-- Second review: a project goal does not take the material away from its own profession, plans are told apart by
-- what others hold back, the logout counts with the last bags, the raid only with what earlier plans leave.
do
  local keep={avail=CP.ItemAvailability,price=CP.PriceDetails,raw=CP.RawItemCount,bank=CP.BankCount,mail=CP.OwnMail,me=CP.CurrentCharacter,
    req=CP.PlanRequirements,raidneed=CP.RaidStockRequirements,cache=CP.pathCache,level=UnitLevel,owns=CP.OwnsProfession,order=db.reservationOrder,
    capture=db.lastCapture,render=CP.Render}
  local world={db.professions,db.recipes,db.plans,db.projects,db.raidStock}
  UnitLevel=function() return 60 end
  CP.OwnsProfession=function() return true end
  CP.Render=function() end
  local there={[2589]=90}
  CP.ItemAvailability=function(_,id) local n=there[id] or 0;return n,n,0,true,true,0,0 end
  CP.PriceDetails=function() return {price=80,auction=80,ageDays=0,freshness="fresh"} end
  db.professions={firstaid={skill=1,cap=75}}
  db.recipes={firstaid={[3275]={learned=true,name="Leinenverband",difficulty=0,mats={{2589,1}}}}}
  db.plans,db.raidStock,db.reservationOrder={},nil,nil
  db.projects={}
  local function way() CP.pathCache=nil;CP:InvalidateReservations();return CP:CheapestPath("firstaid") end
  local alone=way()
  db.projects={{id=1,name="x",steps={{type="skill",key="firstaid",target=75}}}}
  local goal=way()
  assert(goal.total==alone.total and goal.segments[1].id==alone.segments[1].id and goal.segments[1].id==3275,"The goal does not work against itself")
  assert(CP:AvailableForPlan(2589,"firstaid")==90 and CP:AvailableForPlan(2589,"tailoring")<90,"Others find it taken")

  -- the same question gets a new answer once another plan lets go
  db.projects={}
  local held=true
  CP.PlanRequirements=function(_,owner) return owner=="tailoring" and held and {[2589]=90} or {},0,{} end
  CP.pathCache=nil;CP:InvalidateReservations()
  local poor=CP:CheapestPath("firstaid")
  held=false;CP:InvalidateReservations()
  local rich=CP:CheapestPath("firstaid")
  assert(rich.total<poor.total,"The path notices that the linen is free again")

  -- raid stock after the plans before it
  db.raidStock={[118]={count=10}};there[118]=10
  CP.PlanRequirements=function(_,owner) return owner=="tailoring" and {[118]=8} or {},0,{} end
  assert(CP:RaidStockRows()[1].have==2 and CP:RaidStockRows()[1].missing==8)

  -- logging out with everything in the bags
  CP.PlanRequirements=function(self,owner) local n=self:RawItemCount(118,false);return owner=="raid" and (n>=10 and {[118]=10} or {[2447]=20}) or {},0,{} end
  CP.BankCount=function() return 0,false,true end;CP.OwnMail=function() return 0,true end
  CP.RawItemCount=function() return 0 end
  local me={bags={[118]=10}};CP.CurrentCharacter=function() return me end
  CP:SnapshotNeeds(true);assert(next(me.needs)==nil,"Nothing is missing after a logout")
  assert(CP:RawItemCount(118)==0)

  CP.ItemAvailability,CP.PriceDetails,CP.RawItemCount,CP.BankCount,CP.OwnMail,CP.CurrentCharacter,CP.PlanRequirements,UnitLevel,CP.OwnsProfession,db.reservationOrder,CP.Render=
    keep.avail,keep.price,keep.raw,keep.bank,keep.mail,keep.me,keep.req,keep.level,keep.owns,keep.order,keep.render
  db.professions,db.recipes,db.plans,db.projects,db.raidStock=(unpack or table.unpack)(world,1,5)
  CP.projectSkillNeeds=nil;CP.pathCache=nil;CP:InvalidateReservations()
end
print("PASS: 2.1.5 reservations of goals, plans, raid stock and the logout")
