-- "Ohne Zukauf": no auction house, own things first, the rest farmed with the best zone named.
local CP=...
local db=CP.db
local keep={plans=db.plans,profs=db.professions,recipes=db.recipes,order=db.reservationOrder,items=CP.FarmingItems,price=CP.PriceDetails,raw=CP.RawItemCount,
  name=CP.ItemName,account=CP.account,render=CP.Render,map=C_Map,quest=LibQuestieDB,level=UnitLevel,faction=UnitFactionGroup,needs=CP.ItemMakers,provider=CP.QuestieCreature,
  owns=CP.OwnsProfession,index=CP.BuildOutputIndex,source=CP.CatalogSource,changed=CP.SkillPolicyChanged,build=CP.RequestRouteBuild,show=CP.ShowMap,points=CP.QuestieNpcPoints,
  camping=db.campingPlan,projects=db.projects,raid=db.raidStock,vendorValue=CP.ItemVendorValue,closed=db.ui.routeSupplyClosed,bank=db.bank,view=db.view}
CP.Render=function() end
CP.ItemName=function(_,id) return "Item"..id end
CP.ItemVendorValue=function() return 0 end
-- hide 1 (skinned), thread 2 (vendor), leather 3 (made of two hides), pearl 4 (auction house only), cloth 5 (dropped)
local market={[1]={price=100,auction=100,freshness="fresh",ageDays=0},[2]={price=8,auction=8,vendor=20,freshness="fresh",ageDays=0},
  [3]={price=50,auction=50,freshness="fresh",ageDays=0},[4]={price=900,auction=900,freshness="fresh",ageDays=0},[5]={freshness="missing"},[8]={price=600,vendor=600,freshness="vendor"}}
CP.PriceDetails=function(_,id) return market[id] or {freshness="missing"} end
CP.FarmingItems={[1]={"skin",11,50,12,50,13,80},[5]={"drop",11,30},[6]={"fish"},[7]={"disenchant"},[8]={"skin",11,50}}
local creatures={[11]={low=30,high=32,friendly={},zones={[901]=40,[902]=10}},[12]={low=44,high=46,friendly={},zones={[903]=90}},[13]={low=20,high=20,friendly={A=true,H=true},zones={[902]=500}}}
CP.QuestieCreature=function(_,id) return creatures[id] end
C_Map={GetMapInfo=function(id) return {name="Zone"..id,mapType=3} end}
UnitLevel=function() return 31 end
UnitFactionGroup=function() return "Horde" end
local bags={}
CP.RawItemCount=function(_,id) return bags[id] or 0 end
db.bank={items={}};CP.account={characters={}};db.campingPlan,db.projects,db.raidStock,db.reservationOrder={},{},{},{}
db.professions={leatherworking={skill=100,cap=150},skinning={skill=160,cap=225}}
db.recipes={leatherworking={}}
CP.OwnsProfession=function(_,k) return db.professions[k]~=nil end
CP.ItemMakers=function(_,id) return id==3 and {{key="leatherworking",id=900,recipe={mats={[1]=2},count=1}}} or {} end
CP.BuildOutputIndex=function() return {} end
local function fresh() CP.farmZones=nil;CP.planPrices=nil;CP.altIndex=nil;CP:InvalidateReservations() end
fresh()

-- with purchases nothing changes
db.ui.noBuy=nil
assert(CP:PlanPrice(1)==market[1] and CP:SupplyKind(4,"leatherworking")=="ah")
-- the switch
local changed=0
CP.SkillPolicyChanged=function() changed=changed+1 end;CP.RequestRouteBuild=function() end
db.plans={};db.view="leatherworking"
local settings=CP:RouteSettings()
assert(CP:SetBuying(false) and CP:BuyingOff() and changed==1 and CP:RouteSettings()~=settings,"Plans are made anew")
assert(not CP:SetBuying(false) and changed==1)

-- prices: the vendor is paid, farming is an effort, the auction house is gone
assert(CP:PlanPrice(2).price==20 and CP:PlanPrice(2).freshness=="vendor" and CP:PlanPrice(1).freshness=="farm" and CP:PlanPrice(1).price==100)
assert(CP:SupplyKind(8,"leatherworking")=="farm","Leather from the vendor is not what you want")
assert(CP:PlanPrice(5).price==100 and CP:PlanPrice(4).price==nil and CP:PlanPrice(3).price==nil)
db.professions.skinning=nil;fresh();assert(CP:PlanPrice(1).price==300,"Nobody can skin it: the last choice");db.professions.skinning={skill=160,cap=225};fresh()
assert(CP:SupplyKind(1,"leatherworking")=="farm" and CP:SupplyKind(2,"leatherworking")=="vendor" and CP:SupplyKind(4,"leatherworking")=="none")
local kind,maker=CP:SupplyKind(3,"leatherworking");assert(kind=="make" and maker.id==900)
local makers=CP.ItemMakers
CP.ItemMakers=function(_,id) return id==3 and {{key="leatherworking",id=900,recipe={mats={[4]=1}}}} or id==4 and {{key="leatherworking",id=901,recipe={mats={[3]=1}}}} or {} end
assert(CP:SupplyKind(3,"leatherworking")=="none","Two things made of each other lead nowhere");CP.ItemMakers=makers

-- the best zone: what your level and skinning allow, not simply the fullest one
local info=CP:FarmInfo(1)
assert(info.zones[1].map==901 and info.zones[1].fits and info.zones[2].map==902 and info.zones[3].map==903 and not info.zones[3].fits)
assert(#info.zones[1].npcs==1 and info.zones[1].low==30 and info.zones[1].high==32,"Friendly creatures do not count")
UnitLevel=function() return 60 end;db.professions.skinning.skill=300;assert(CP:FarmInfo(1).zones[1].map==903)
UnitLevel=function() return 31 end;db.professions.skinning.skill=160
assert(CP:FarmText(1):find("Zone901",1,true) and CP:FarmText(1):find("30–32",1,true) and CP:FarmText(6) and CP:FarmText(7) and CP:FarmText(4)==nil)
local shown;CP.QuestieNpcPoints=function() return {{map=901,x=.5,y=.5},{map=901,x=.505,y=.505},{map=903,x=.5,y=.5},{map=777,x=.1,y=.1}},"Boar" end
CP.ShowMap=function(_,_,points) shown=points;return true end
assert(CP:ShowFarmMap(1) and #shown==1,"One mark a patch, only in the named zones");for _,p in ipairs(shown) do assert(p.map==901) end

-- a saved plan that wanted to buy leather is broken down to the hide
db.plans.leatherworking={start=100,target=110,crafts={},autoMode=true,autoRoute={first=100,target=110,reached=110,plannerVersion=CP.RoutePlannerVersion,settings=CP:RouteSettings(),
  steps={{id=950,first=100,last=110,crafts=10,mats={[3]=2,[2]=1,[4]=1},source="known"}},intermediates={},materials={},ownedMaterials={}}}
bags={[3]=4,[1]=5};fresh();db.ui.routeSupplyClosed=nil
local s=CP:RouteSupply("leatherworking")
local got={};for _,row in ipairs(s.buy) do got[row.id]=row.kind..row.n end
assert(got[1]=="farm27" and got[2]=="vendor10" and got[4]=="none10" and got[3]==nil,"Sixteen leather of 32 hides, five are there")
local text=CP:SupplyText(s.steps[1]);assert(text:find("16 selbst herstellen",1,true) and text:find("10 nur im AH zu haben",1,true))
assert(CP:SupplyText(s.makes[900]):find("27 farmen in Zone901",1,true))
local titles={};for _,card in ipairs(CP:RouteSupplyCards(s)) do titles[#titles+1]=card.title;assert(card.title~="Kaufen") end
assert(table.concat(titles,"|"):find("Beim Händler kaufen|Ohne Auktionshaus nicht zu bekommen|SELBST FARMEN|27× Item1",1,true))

-- costs: only the vendor
local cost=CP:CalculateMaterialCosts({[1]=10,[2]=5},0,false,nil,true)
assert(cost.buy==100 and cost.farming==1 and cost.cashComplete,"Five hides to farm, five threads to buy")
cost=CP:CalculateMaterialCosts({[4]=1},0,false,nil,true);assert(not cost.cashComplete)
cost=CP:CalculateMaterialCosts({[1]=10},0,false,nil);assert(cost.buy==500,"Everywhere else as before")

db.ui.noBuy=nil
db.plans,db.professions,db.recipes,db.reservationOrder,db.bank,db.view=keep.plans,keep.profs,keep.recipes,keep.order,keep.bank,keep.view
db.campingPlan,db.projects,db.raidStock,db.ui.routeSupplyClosed=keep.camping,keep.projects,keep.raid,keep.closed
CP.FarmingItems,CP.PriceDetails,CP.RawItemCount,CP.ItemName,CP.account,CP.Render=keep.items,keep.price,keep.raw,keep.name,keep.account,keep.render
CP.ItemMakers,CP.QuestieCreature,CP.OwnsProfession,CP.BuildOutputIndex=keep.needs,keep.provider,keep.owns,keep.index
CP.SkillPolicyChanged,CP.RequestRouteBuild,CP.ShowMap,CP.QuestieNpcPoints,CP.ItemVendorValue=keep.changed,keep.build,keep.show,keep.points,keep.vendorValue
C_Map,UnitLevel,UnitFactionGroup=keep.map,keep.level,keep.faction
fresh()

-- the whole planner with the real catalog: no route may contain anything bought at the auction house
local record={skill=1,cap=75}
local oldProf,oldPlan,oldRecipes=db.professions.tailoring,db.plans.tailoring,db.recipes.tailoring
db.professions.tailoring,db.plans.tailoring,db.recipes.tailoring=record,nil,{}
db.ui.noBuy=true;CP.pathCache=nil;fresh()
local path=CP:CheapestPath("tailoring",1,75)
assert(path and path.farmOnly and path.reached>1,"Tailoring gets going without the auction house")
for item in pairs(path.needs) do local k=CP:SupplyKind(item,"tailoring");assert(k~="none" and k~="ah","Everything can be farmed, made or bought from a vendor: "..item) end
for _,seg in ipairs(path.segments) do assert(seg.source~="ah") end
local route=CP:GenerateLocalRoute("tailoring",1,40)
assert(route and #route.steps>0)
for _,m in ipairs(route.materials) do assert(m.freshness=="farm" or m.freshness=="vendor","Not from the auction house: "..m.id) end
assert(CP:BudgetLine("tailoring").text:find("Ohne Zukauf",1,true) and #CP:RouteCompareCards("tailoring",1,75)==0)
for _,row in ipairs(CP:PathTooltip(path)) do assert(type(row.left)=="string") end
db.ui.noBuy=nil;CP.pathCache=nil
db.professions.tailoring,db.plans.tailoring,db.recipes.tailoring=oldProf,oldPlan,oldRecipes
fresh()

-- the switch is on the skill pages only
local tab,area,pages,view=db.ui.tab,db.ui.area,db.ui.areaPages,db.view
if CP.buyingSwitch then
  db.ui.tab="now";CP:Render();assert(CP.buyingSwitch[1]:IsShown() and CP.buyingSwitch[2]:IsShown())
  db.ui.tab="settings";CP:Render();assert(not CP.buyingSwitch[1]:IsShown())
end
db.ui.tab,db.ui.area,db.ui.areaPages,db.view=tab,area,pages,view;CP:Render()
