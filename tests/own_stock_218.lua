-- 2.1.8: the bear meat case. Meat in the bank, a safe recipe, only the spice missing; a character stored twice.
local CP=...
local db=CP.db
local names={"ItemAvailability","AvailableForPlan","PriceDetails","Render","OwnsProfession"}
local keep,world={},{db.professions,db.recipes,db.plans,db.projects,db.raidStock,db.mode,db.lastCapture}
for _,n in ipairs(names) do keep[n]=CP[n] end
local ui={known=db.ui.knownRecipesOnly,reliable=db.ui.preferReliableSkill,source=db.ui.recSource}
local level=UnitLevel
local BEAR,LION,CLAMS,TUNA=3397,3398,6501,7827
local MEAT,LIONMEAT,SPICE=3730,3731,2692
UnitLevel=function() return 60 end
CP.Render=function() end
CP.OwnsProfession=function() return true end
local stock,price={},{[MEAT]=290,[LIONMEAT]=123,[SPICE]=40,[6361]=12}
CP.ItemAvailability=function(_,id) local n=stock[id] or 0;return n,n,0,true,true,0,0 end
CP.AvailableForPlan=function(_,id) return stock[id] or 0 end
CP.PriceDetails=function(_,id) local v=price[id];return {price=v,auction=v,ageDays=0,freshness=v and "fresh" or "missing"} end
db.professions={cooking={skill=122,cap=150}}
local function recipe(id,name,difficulty)
  local mats={};for item,n in pairs(CP:Catalog("cooking").recipes[id].mats) do mats[#mats+1]={item,n} end
  return {learned=true,name=name,mats=mats,difficulty=difficulty,snapshotSkill=122}
end
db.recipes={cooking={[BEAR]=recipe(BEAR,"Steak",0),[TUNA]=recipe(TUNA,"Tuna",2)}}
db.lastCapture={key="cooking",skill=122}
db.plans,db.projects,db.raidStock,db.mode={},nil,nil,"cash"
db.ui.knownRecipesOnly=true;db.ui.recSource={}
local function path() CP.pathCache=nil;CP:InvalidateReservations();return CP:CheapestPath("cooking") end

for _,reliable in ipairs({true,false}) do
  db.ui.preferReliableSkill=reliable
  stock={[MEAT]=30}
  local p=path()
  assert(#p.segments==1 and p.segments[1].id==BEAR and p.reached==150,"Thirty bear meat are cooked, not thirty fish bought")
  local rec=CP:Recommendation("cooking")
  assert(rec.id==BEAR and rec.count==28)
  for _,m in ipairs(rec.materials) do assert(m.id==SPICE or (m.quantity or 0)==0,"Only the spice is missing") end
  assert(not table.concat({rec.detail or "",rec.extra or ""}," "):find("Spartipp",1,true),"No tip to buy fish instead")
  assert(CP:GenerateAutomaticRoute("cooking",122,150).steps[1].id==BEAR,"The plan says the same")
  -- rare meat is still not burned for a few copper
  price[MEAT]=90000;assert(path().segments[1].id==TUNA);price[MEAT]=290
end
-- The recipe in the bags is seen although its meat would be gone by the time it is needed.
db.ui.preferReliableSkill=true;stock={[MEAT]=19,[LIONMEAT]=12}
db.recipes.cooking[LION]=recipe(LION,"Chops",0)
local both=path();assert(both.reached==150)
for _,s in ipairs(both.segments) do assert(s.id==BEAR or s.id==LION,"Two kinds of meat reach to the end") end

for _,n in ipairs(names) do CP[n]=keep[n] end
db.professions,db.recipes,db.plans,db.projects,db.raidStock,db.mode,db.lastCapture=(unpack or table.unpack)(world,1,7)
db.ui.knownRecipesOnly,db.ui.preferReliableSkill,db.ui.recSource=ui.known,ui.reliable,ui.source
UnitLevel=level;CP.pathCache=nil;CP:InvalidateReservations()

-- Buying the basket ends the shopping: the plan does not spend it elsewhere and ask for more.
do
  local jobs,saved={},{CP.CanDeferRouteBuild,C_Timer,GetTimePreciseSec,db.professions,db.recipes,db.plans,db.projects,db.raidStock,db.mode,UnitLevel,CP.ItemAvailability,CP.PriceDetails,CP.Render,CP.OwnsProfession}
  local reliable,known=db.ui.preferReliableSkill,db.ui.knownRecipesOnly
  UnitLevel=function() return 60 end
  CP.CanDeferRouteBuild=function() return true end
  C_Timer={After=function(_,fn) jobs[#jobs+1]=fn end}
  GetTimePreciseSec=function() return 0 end
  CP.Render=function() end;CP.OwnsProfession=function() return true end
  db.projects,db.raidStock,db.mode=nil,nil,"cash"
  db.ui.preferReliableSkill,db.ui.knownRecipesOnly=true,false
  local bags={}
  CP.ItemAvailability=function(_,id) local n=bags[id] or 0;return n,n,0,true,true,0,0 end
  CP.PriceDetails=function(_,id) local v=20+id*7919%180;return {price=v,auction=v,ageDays=0,freshness="fresh"} end
  local function work() local n=0;while #jobs>0 do n=n+1;assert(n<100000,"never ends");table.remove(jobs,1)() end end
  local shopped=0
  for _,key in ipairs({"firstaid","engineering","enchanting","tailoring"}) do
    bags={};db.professions={[key]={skill=85,cap=150}};db.recipes={[key]={}}
    db.plans={[key]={start=85,target=135,crafts={},autoMode=true}}
    CP.pathCache=nil;CP:InvalidateReservations()
    assert(CP:RequestRouteBuild(key,nil,true));work()
    local route=db.plans[key].autoRoute
    if route and route.unpriced==0 then
      for _,m in ipairs(route.materials) do bags[m.id]=(bags[m.id] or 0)+m.missing end
      CP.pathCache=nil;CP:InvalidateReservations()
      assert(CP:ReevaluatePlan(key,true,true));work()
      local again=db.plans[key].autoRoute
      assert(again~=route and #again.materials==0,key.." wants "..#again.materials.." more things")
      shopped=shopped+1
    end
  end
  assert(shopped>=3)
  CP.CanDeferRouteBuild,C_Timer,GetTimePreciseSec,db.professions,db.recipes,db.plans,db.projects,db.raidStock,db.mode,UnitLevel,CP.ItemAvailability,CP.PriceDetails,CP.Render,CP.OwnsProfession=(unpack or table.unpack)(saved,1,14)
  db.ui.preferReliableSkill,db.ui.knownRecipesOnly=reliable,known
  CP.routeBuildJob,CP.followToken,CP.pathCache=nil,nil,nil;CP:InvalidateReservations()
end

-- One character under two realm names is one character.
local account,me=CP.account,CP.characterKey
CP.characterKey="Main-"
CP.account={characters={
  ["Main-"]={name="Main",realm="",class="SHAMAN",faction="Horde",updated=900,bags={},bank={}},
  ["Bank-Old"]={name="Bank",realm="Old",class="SHAMAN",faction="Horde",updated=100,bankScanned=100,bags={},bank={[MEAT]=11},learned={cooking={[1]=true}}},
  ["Bank-"]={name="Bank",realm="",class="SHAMAN",faction="Horde",updated=800,bankScanned=700,bags={},bank={[SPICE]=2}},
  ["Bank-Else"]={name="Bank",realm="Else",class="MAGE",faction="Horde",updated=50,bags={},bank={[MEAT]=3}},
  ["Main-New"]={name="Main",realm="New",class="SHAMAN",faction="Horde",updated=50,bankScanned=50,bags={},bank={[MEAT]=4}},
}}
assert(CP:MergeCharacters()==2)
local c=CP.account.characters
assert(not c["Bank-Old"] and not c["Bank-"].bank[MEAT] and c["Bank-"].bank[SPICE]==2,"The newer bank counts")
assert(c["Bank-"].learned.cooking[1],"What only the old entry knew stays")
assert(c["Main-"].bank[MEAT]==4 and not c["Main-New"],"A bank never read under the new name is taken over")
assert(c["Bank-Else"],"Another character with that name is left alone")
assert(CP:MergeCharacters()==0)
-- The same name on two realms: a login without a realm name belongs to neither for sure.
CP.characterKey="Anna-"
CP.account={characters={
  ["Anna-"]={name="Anna",realm="",class="MAGE",faction="Horde",updated=900,bags={},bank={}},
  ["Anna-R1"]={name="Anna",realm="R1",class="MAGE",faction="Horde",updated=800,bags={},bank={[MEAT]=7}},
  ["Anna-R2"]={name="Anna",realm="R2",class="MAGE",faction="Horde",updated=700,bags={},bank={[MEAT]=500}},
}};CP.onlyRealm=nil
assert(CP:MergeCharacters()==0 and CP.account.characters["Anna-R2"].bank[MEAT]==500,"Nobody's bank is lost")
assert(not CP:SameHome(CP.account.characters["Anna-"],CP.account.characters["Anna-R2"]))
CP.account.characters["Anna-R2"]=nil;CP.onlyRealm=nil
assert(CP:SameHome(CP.account.characters["Anna-"],CP.account.characters["Anna-R1"]),"Only one realm: letters arrive")

-- Two plans that want the same item, one now and one later, hold it both.
local req,list,owners,plans=CP.PlanRequirements,CP.KeepList,CP.PlanOwners,db.plans
db.plans={mining={},blacksmithing={}}
CP.PlanRequirements=function(_,owner) return owner=="blacksmithing" and {[2840]=80} or {},0,{} end
CP.KeepList=function(_,owner) return owner=="mining" and {{item=2840,need=15,uses={{}}}} or {} end
for _,order in ipairs({{"mining","blacksmithing"},{"blacksmithing","mining"}}) do
  CP.PlanOwners=function() return order end
  CP.reservedCache=nil
  local r=CP:ReservedItems()[2840]
  assert(r.need==95 and r.kind=="keep","All of it is needed")
end
CP.PlanRequirements,CP.KeepList,CP.PlanOwners,db.plans,CP.reservedCache=req,list,owners,plans,nil

-- Ore and stone from the same vein each took the whole time.
local gather,rate,moment,stamp=CP.GatheringItems,(CP.account or db).farmRate,CP.gatherMoment
CP.GatheringItems={[2770]=true,[2835]=true};CP.account.farmRate=nil;CP.gatherMoment=nil
for i=0,40 do
  local first,second=2770,2835;if i%2==0 then first,second=second,first end
  CP:RecordGather(first,1,1,1000+i*60);CP:RecordGather(second,1,1,1000+i*60)
end
for _,id in ipairs({2770,2835}) do local pace=CP:FarmPace(id);assert(pace.perHour>59 and pace.perHour<63,"One a minute is sixty an hour") end
CP.GatheringItems,CP.gatherMoment=gather,moment
CP.account,CP.characterKey=account,me;CP.altIndex=nil
print("PASS: 2.1.8 meat from the bank before fish from the auction house, one entry per character")
