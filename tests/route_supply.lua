-- The material of a whole route at once: every place named, nothing promised twice, nothing listed that is made.
local CP=...
local db=CP.db
local keep={account=CP.account,key=CP.characterKey,only=CP.onlyRealm,plans=db.plans,profs=db.professions,recipes=db.recipes,order=db.reservationOrder,
  price=CP.PriceDetails,raw=CP.RawItemCount,name=CP.ItemName,bank=db.bank,include=db.includeBank,alts=db.ui.includeAlts,render=CP.Render,
  camping=db.campingPlan,projects=db.projects,raid=db.raidStock,time=time,needs=CP.currentRecommendation,upTo=db.ui.routeUpTo,open=CP.bankIsOpen,
  mail=GetSendMailItem,tip=GameTooltip,dismissed=db.ui.helperDismissed,closed=db.ui.routeSupplyClosed}
local clock=1794140000
time=function() return clock end
CP.Render=function() end
CP.ItemName=function(_,id) return "Item"..id end
CP.PriceDetails=function(_,id) return id==3 and {price=5,vendor=5,freshness="vendor"} or {price=100,auction=100,freshness="fresh",ageDays=0} end
local bags={}
CP.RawItemCount=function(_,id) return bags[id] or 0 end
CP.bankIsOpen=false;db.includeBank=true;db.bank={items={}};db.ui.includeAlts=true
db.campingPlan,db.projects,db.raidStock,db.reservationOrder,db.ui.routeUpTo,db.ui.routeSupplyClosed={},{},{},{},{},nil
db.professions={tailoring={skill=100,cap=150},leatherworking={skill=50,cap=75}}
db.recipes={tailoring={},leatherworking={}}
local me={name="Hilda",realm="",faction="Horde",bags={},bank={[1]=20},bankScanned=clock-7200,mail={[1]=5},mailScanned=clock-3*86400}
local nimue={name="Nimue",realm="",faction="Horde",bags={[1]=10},bank={[1]=30,[4]=6},updated=clock-86400*4,bankScanned=clock-86400*5}
local packer={name="Packer",realm="",faction="Horde",bags={[1]=500},bank={},updated=clock}
CP.account={characters={["Hilda-"]=me,["Nimue-"]=nimue,["Packer-"]=packer}};CP.characterKey,CP.onlyRealm="Hilda-",nil
local function fresh() CP.altIndex=nil;CP:InvalidateReservations() end
-- cloth 1, bolt 2 (two cloth), thread 3 from the vendor, dye 4
local function plan(own)
  db.plans.tailoring={start=100,target=130,crafts={},autoMode=true,autoRoute={first=100,target=130,reached=130,plannerVersion=CP.RoutePlannerVersion,
    steps={{id=901,first=100,last=110,crafts=10,mats={[2]=2,[3]=1},source="known"},{id=902,first=110,last=130,crafts=20,mats={[2]=3,[4]=1},output=9,yield=1,source="known"}},
    intermediates={{id=900,key="tailoring",count=80,output=2,yield=1,mats={[1]=2},skill=100},{id=901,count=10,mats={[2]=2,[3]=1}},{id=902,count=20,output=9,yield=1,mats={[2]=3,[4]=1}}},
    materials={{id=4,missing=14},{id=3,missing=10}},ownedMaterials=own or {[1]=160,[4]=6}}}
end
db.plans={};plan();bags={[1]=8};fresh()
local function amount(list,id) for _,row in ipairs(list) do if row.id==id then return row.n end end return 0 end
local function parts(entry,id)
  local out={}
  for _,mat in ipairs(entry.mats) do if mat.id==id then for _,p in ipairs(mat.parts) do out[#out+1]=p.n..(p.name or p.kind) end end end
  return table.concat(out," ")
end

local s=CP:RouteSupply("tailoring")
assert(s.source=="plan" and s.makes[900].crafts==80,"Eighty bolts for both steps")
assert(parts(s.steps[1],2)=="20make" and parts(s.steps[2],2)=="60make" and parts(s.steps[1],3)=="10vendor")
assert(amount(s.bags,1)==8 and amount(s.bank,1)==20 and amount(s.mail,1)==5,"Your own places first")
assert(#s.twinks==2 and s.twinks[1].name=="Nimue" and amount(s.twinks[1].items,1)==40 and amount(s.twinks[2].items,1)==87,"The twink with most of the different things, then the other")
assert(amount(s.twinks[1].items,4)==6 and amount(s.buy,4)==14 and amount(s.buy,1)==0,"Dye: six with the twink, the rest from the shop")
assert(amount(s.buy,2)==0 and amount(s.buy,9)==0 and not s.required[2],"What the route makes is on no list")
for id,held in pairs({[1]={8,20,5},[4]={0,0,0}}) do
  local taken={0,0,0};for _,entry in pairs(s.makes) do for _,mat in ipairs(entry.mats) do if mat.id==id then for _,p in ipairs(mat.parts) do
    local at=({bags=1,bank=2,mail=3})[p.kind];if at then taken[at]=taken[at]+p.n end end end end end
  for i=1,3 do assert(taken[i]<=held[i],"Never more than there is") end
end

-- a surplus of one step feeds a later one
plan();db.plans.tailoring.autoRoute.intermediates[1].yield=3;fresh()
s=CP:RouteSupply("tailoring");assert(s.makes[900].crafts==27 and parts(s.steps[2],2)=="1made 59make","Three bolts at once: one is left over")

-- a shorter reach: only the first step, and half of the second
plan();fresh()
s=CP:RouteSupply("tailoring",110);assert(s.steps[1] and not s.steps[2] and s.makes[900].crafts==20 and #s.twinks==1)
s=CP:RouteSupply("tailoring",120);assert(s.steps[2].crafts==10)
assert(CP:RouteReach("tailoring")==nil)
CP:ChangeRouteReach("tailoring",s.ends,-1);assert(CP:RouteReach("tailoring")==110)
CP:ChangeRouteReach("tailoring",s.ends,-1);assert(CP:RouteReach("tailoring")==110,"The first step is the least")
CP:ChangeRouteReach("tailoring",s.ends,1);assert(CP:RouteReach("tailoring")==nil,"Back to the whole route")

-- skill points made since: the first step is half done
db.professions.tailoring.skill=105;s=CP:RouteSupply("tailoring");assert(s.steps[1].crafts==5);db.professions.tailoring.skill=100

-- another plan in front takes from the bags first
db.reservationOrder={"leatherworking","tailoring"}
db.plans.leatherworking={start=50,target=60,crafts={},autoMode=true,autoRoute={first=50,target=60,reached=60,steps={{id=950,first=50,last=60,crafts=10,mats={[1]=2},source="known"}},
  intermediates={{id=950,count=10,mats={[1]=2}}},materials={},ownedMaterials={[1]=20}}}
fresh();s=CP:RouteSupply("tailoring")
local other=CP:RouteSupply("leatherworking")
assert(amount(other.bags,1)==8 and amount(other.bank,1)==12 and amount(s.bags,1)==0 and amount(s.bank,1)==8,"Two plans never count the same cloth")
db.plans.leatherworking=nil;db.reservationOrder={}

-- what the twinks are asked for: the whole route, or as far as you chose
fresh();CP.currentRecommendation=nil;CP:SnapshotNeeds();assert(me.needs[1]==127 and me.needs[4]==20 and me.needs[2]==nil)
db.ui.routeUpTo={tailoring=110};fresh();CP:SnapshotNeeds();assert(me.needs[1]==7 and me.needs[4]==nil,"Only for the first step")
db.ui.routeUpTo={}

-- the texts
s=CP:RouteSupply("tailoring")
local text,lines=CP:SupplyText(s.steps[2]);assert(lines==2 and text:find("60× Item2: ",1,true) and text:find("6 Nimue",1,true) and text:find("14 im AH kaufen",1,true))
bags={[1]=500,[3]=99,[4]=99};fresh()
text,lines=CP:SupplyText(CP:RouteSupply("tailoring").makes[900]);assert(lines==1 and text:find("in deinen Taschen",1,true))
bags={[1]=8};fresh();s=CP:RouteSupply("tailoring")
local cards=CP:RouteSupplyCards(s)
assert(cards[1].title:find("130",1,true) and cards[2].title:find("Auf Nimue einloggen",1,true) and #cards[2].infoRows==2)
assert(cards[2].infoRows[1][3]=="10 Tasche · 30 Bank" and cards[2].footer:find("vor 5 Tagen",1,true),"The oldest number decides")
local mailbox;for _,card in ipairs(cards) do if card.title=="Aus deinem Briefkasten" then mailbox=card end end
assert(mailbox and mailbox.footer=="Stand vor 3 Tagen","The mailbox count says how old it is")
local tab={}
for _,card in ipairs(CP:TwinkCards("tailoring")) do if card.title:find("einloggen",1,true) then tab[#tab+1]=card end end
assert(#tab==#s.twinks and tab[1].title==cards[2].title and #tab[1].infoRows==#cards[2].infoRows and tab[1].infoRows[1][1]==cards[2].infoRows[1][1],
  "The Twinks tab asks for the same as the route")
local held=bags;bags={[1]=500,[2]=500,[3]=500,[4]=500};fresh()
for _,card in ipairs(CP:TwinkCards("tailoring")) do assert(not card.title:find("einloggen",1,true),"Your own stock covers it: nothing to send") end
bags=held;fresh()
me.mailMore=12;CP:AddMail(me,1,4);assert(CP:MailNote(me)=="Stand vor 3 Tagen · 4 Stück seitdem unterwegs · 12 weitere Briefe waren nicht sichtbar")
db.ui.routeSupplyClosed=true;assert(#CP:RouteSupplyCards(s)==1);db.ui.routeSupplyClosed=nil
local tipped={}
GameTooltip={AddLine=function() end,Show=function() end,AddDoubleLine=function(_,l,r) tipped[#tipped+1]=l.."="..r end}
CP:AddSupplyTooltip(s.makes[900])
assert(table.concat(tipped,"|"):find("Bank · Stand vor 2 Std.=20",1,true),"The tooltip names place, age and amount")
tipped={}
local grid=CreateFrame("Frame")
bags={};me.mail,me.mailPending={[7]=6},nil;fresh();CP:ReagentGrid(grid,{{item=7,count=5}},0,0,600)
GameTooltip.SetOwner,GameTooltip.SetText=function() end,function() end
grid.reagentTiles[1]:GetScript("OnEnter")(grid.reagentTiles[1])
assert(table.concat(tipped,"|"):find("Im Briefkasten=6",1,true),"The mailbox counts in the material tooltip too")
bags={[1]=8};me.mail={[1]=5};fresh()

-- without a plan: the recommended way
db.plans={};db.recipes.tailoring[901]={learned=true,name="Robe",mats={{4,3}}};fresh()
local catalog=CP.RecipeVendorCatalog
CP.RecipeVendorCatalog=function() return {recipes={[901]={mats={[4]=3}}}} end
s=CP:RouteSupply("tailoring",nil,{segments={{id=901,first=100,last=110,crafts=10}}})
assert(s.source=="path" and amount(s.twinks[1].items,4)==6 and amount(s.buy,4)==24 and CP:SupplyTwinkText(s)=="Nimue (1)")
CP.RecipeVendorCatalog=catalog
assert(CP:RouteSupply("tailoring")==nil,"No plan and no way: no list")

-- on the twink: bags to send now, bank and mailbox to fetch first
CP.characterKey="Nimue-";me.needs={[1]=45,[4]=2};bags={[1]=10};db.plans={};nimue.mail={[1]=3};nimue.mailScanned=clock;db.bank={items={}};fresh()
local wanted;for _,t in ipairs(CP:MailForTwinks()) do if t.name=="Hilda" then wanted=t end end
assert(wanted.items[1].count==10 and wanted.bank[1].count==30 and wanted.mail[1].count==3 and wanted.bank[2].count==2,"Bags, bank and mailbox")
db.ui.helperDismissed=nil
CP:ShowBankHelper();assert(CP.BankHelper:IsShown() and CP.BankHelper.lines[1]:GetText():find("30× Item1",1,true),"The bank names what to take for the other character")
CP:ShowMailHelper();assert(CP.MailHelper.lines[1]:GetText():find("10× Item1",1,true) and CP.MailHelper.lines[2]:GetText():find("3× Item1",1,true))
CP.BankHelper:Hide();CP.MailHelper:Hide()

db.plans,db.professions,db.recipes,db.reservationOrder,db.bank,db.includeBank,db.ui.includeAlts,db.campingPlan,db.projects,db.raidStock,db.ui.routeUpTo,db.ui.helperDismissed,db.ui.routeSupplyClosed=
  keep.plans,keep.profs,keep.recipes,keep.order,keep.bank,keep.include,keep.alts,keep.camping,keep.projects,keep.raid,keep.upTo,keep.dismissed,keep.closed
CP.account,CP.characterKey,CP.onlyRealm,CP.PriceDetails,CP.RawItemCount,CP.ItemName,CP.Render,CP.currentRecommendation,CP.bankIsOpen=
  keep.account,keep.key,keep.only,keep.price,keep.raw,keep.name,keep.render,keep.needs,keep.open
time,GetSendMailItem,GameTooltip=keep.time,keep.mail,keep.tip
fresh()
print("PASS: material for the whole route per character, no double use, reach, sources per step and lists on the twink")
