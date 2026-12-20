-- 2.0 basket: every plan and the personal list in one list, each plan after its share of the stock.
local CP=...
local saved={db=CP.db,avail=CP.ItemAvailability,name=CP.ItemName,price=CP.PriceDetails,
  catalog=CP.RecipeVendorCatalog,producers=CP.ItemProducers,raid=CP.RaidStockShopping,camping=CP.CampingShopping,
  auction=Auctionator}
local stock={[93001]=10}
local catalog={recipes={[91001]={makes=92001,yield=1,mats={[93001]=8}}}}
CP.db={ui={},professions={},recipes={engineering={[91001]={learned=true,mats={{93001,8}},outputMin=1}},
  tailoring={[91004]={learned=true,mats={{93001,6}}}}},plans={tailoring={crafts={[91004]=1}}},
  projects={{id=1,steps={{type="item",item=92001,count=1,key="engineering",id=91001}}}},
  manualShopping={[94001]=3}}
CP.ItemAvailability=function(_,id) local n=stock[id] or 0;return n,n,0,true,true,0 end
CP.ItemName=function(_,id) return "Material "..id end
CP.PriceDetails=function() return {price=100,auction=100,ageDays=0} end
CP.RecipeVendorCatalog=function(_,key) return key=="engineering" and catalog or {recipes={}} end
CP.ItemProducers=function() return {} end
CP.RaidStockShopping=function() return {[93001]=2,[95001]=4},0,0 end
CP.CampingShopping=function() return {materials={{id=96001,missing=5}},unknown=0} end
CP.db.reservationOrder={"tailoring","project"}
CP:InvalidateReservations()

local rows=CP:Basket()
local byID={};for _,row in ipairs(rows) do byID[row.id]=row end
-- Ten bars: tailoring keeps six, the project gets four and buys four more; the raid adds its own two.
assert(byID[93001].owners.tailoring==nil,"The first plan is covered by the stock")
assert(byID[93001].owners.project==4 and byID[93001].owners.raid==2 and byID[93001].missing==6,"No bar is counted twice")
assert(byID[95001].missing==4 and byID[96001].missing==5,"Raid and camping items join the basket")
assert(byID[94001].missing==3 and byID[94001].owners.manual==3,"The personal list keeps its typed quantity")
local cost,unpriced,count=CP:BasketTotals(rows)
assert(count==4 and unpriced==0 and cost==(6+4+5+3)*100)

-- Sources can be left out of the list and the export.
CP:ToggleBasketSource("raid")
assert(not CP:BasketIncludes("raid") and CP:BasketMissing()[95001]==nil and CP:BasketMissing()[93001]==4)
assert(CP:BasketMissing(true)[95001]==4,"The full basket ignores the filter")
CP:ToggleBasketSource("raid");assert(CP:BasketIncludes("raid"))

-- One Auctionator list for everything.
local created,terms,name=0,nil,nil
Auctionator={API={v1={ConvertToSearchString=function(_,term) return term.searchString..":"..term.quantity end,
  CreateShoppingList=function(_,listName,list) created=created+1;name=listName;terms=list end}}}
assert(CP:ExportToAuctionator("all"))
table.sort(terms)
assert(created==1 and name=="CraftPilot - Einkaufskorb" and #terms==4)
assert(terms[1]=="Material 93001:6" and terms[4]=="Material 96001:5")
-- The shopping round reads the same plans, without the personal list.
local missing=CP:MissingForPlans()
assert(missing[93001]==6 and missing[95001]==4 and missing[96001]==5 and missing[94001]==nil)
assert(CP:BasketCount()==4)

local render,drawn=CP.Render,0
CP.Render=function() drawn=drawn+1 end
if CP.frame then CP.frame:Show() end
-- Taking items off the basket: a typed one is deleted, a planned one hidden, and one step can be undone.
local function tile(title)
  for _,card in ipairs(CP:BasketCards()) do if card.title and card.title:find(title,1,true) then return card end end
end
tile("3× Material 94001").remove()
assert(CP:PersonalShopping()[94001]==nil and not CP:BasketHidden()[94001] and CP:BasketCount()==3,"Deleted from the personal list")
local undo=tile("Entfernt: Material 94001");assert(undo.buttons[1].label=="Rückgängig")
undo.buttons[1].action();assert(CP:PersonalShopping()[94001]==3 and CP:BasketCount()==4 and not tile("Entfernt"),"Undone")
tile("6× Material 93001").remove()
assert(CP:BasketMissing()[93001]==nil and CP:BasketMissing(true)[93001]==6 and CP:MissingForPlans()[93001]==6,"Hidden, the plans still count it")
for _,e in ipairs(CP:ShoppingRoundItems()) do assert(e.id~=93001,"The shopping round skips it") end
assert(#CP:ShoppingRoundItems()==3,"The round covers the basket with the personal list")
tile("1 Gegenstände ausgeblendet").buttons[1].action();assert(CP:BasketMissing()[93001]==6,"Shown again")
CP:RemoveFromBasket(93001);stock[93001]=99
local raid=CP.RaidStockShopping;CP.RaidStockShopping=function() return {},0,0 end
CP:InvalidateReservations();CP:Basket();assert(not CP:BasketHidden()[93001],"Forgotten once nothing is missing")
CP.RaidStockShopping=raid;stock[93001]=10;CP:InvalidateReservations();CP.basketUndo=nil
-- both at once: typed and planned
CP:PersonalShopping()[96001]=2;CP:RemoveFromBasket(96001)
assert(CP:PersonalShopping()[96001]==nil and CP:BasketHidden()[96001] and CP:BasketMissing()[96001]==nil)
CP:UndoBasketRemoval();assert(CP:BasketMissing()[96001]==7,"Both come back");CP:PersonalShopping()[96001]=nil
-- clearing asks first (the question goes away by itself, here it must stay)
local timer=C_Timer;C_Timer=nil
assert(not CP:ClearPersonalShopping() and CP:PersonalCount()==1 and tile("Eigene Liste ·").buttons[1].label=="Bestätigen?")
assert(CP:ClearPersonalShopping() and CP:PersonalCount()==0);CP:UndoBasketRemoval();assert(CP:PersonalShopping()[94001]==3)
C_Timer=timer
-- bought items leave the list
local own=CP.OwnStock;CP.OwnStock=function(_,id) return stock[id] or 0 end
stock[95001]=4;CP:ChangePersonalShopping(95001,5)
assert(CP:RemoveBoughtItems()==0,"The four from before were not bought for the list");stock[95001]=9
assert(CP:RemoveBoughtItems()==1 and CP:PersonalShopping()[95001]==nil and CP:PersonalShopping()[94001]==3)
stock[95001]=nil;CP.basketUndo=nil;CP.OwnStock=own
assert(drawn>=8,"Every change redraws the open window")
CP.Render=render

CP.db,CP.ItemAvailability,CP.ItemName,CP.PriceDetails,CP.RecipeVendorCatalog,CP.ItemProducers,CP.RaidStockShopping,
  CP.CampingShopping,Auctionator=saved.db,saved.avail,saved.name,saved.price,saved.catalog,saved.producers,saved.raid,
  saved.camping,saved.auction
CP:InvalidateReservations()
print("PASS: 2.0 basket across plans, shared stock, personal list, source filter, one Auctionator list and shopping round")
