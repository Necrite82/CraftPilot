-- 2.1.5: what you own is used first, only the difference is bought; learning as far as the cap; cooldown crafts.
local CP=...
local db=CP.db
local saved={avail=CP.ItemAvailability,plan=CP.AvailableForPlan,price=CP.PriceDetails,profs=db.professions,recipes=db.recipes,plans=db.plans,
  mode=db.mode,cache=CP.pathCache,level=UnitLevel,owns=CP.OwnsProfession,own=CP.OwnStock,missing=CP.BasketMissing,raw=CP.RawItemCount,
  bank=CP.BankCount,mail=CP.OwnMail,list=db.manualShopping,since=db.manualSince,hidden=db.basketHidden,render=CP.Render,round=CP.shopRound,
  knownOnly=db.ui.knownRecipesOnly,alts=db.ui.includeAlts,stale=CP.pathCaches,projects=db.projects,raid=db.raidStock,capture=db.lastCapture}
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
db.lastCapture=saved.capture;CP.pathCache=nil;CP.basketUndo=nil;CP:InvalidateReservations()
print("PASS: 2.1.5 own stock first, whole skill paths, shopping round with letters")
