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

CP.db,CP.ItemAvailability,CP.ItemName,CP.PriceDetails,CP.RecipeVendorCatalog,CP.ItemProducers,CP.RaidStockShopping,
  CP.CampingShopping,Auctionator=saved.db,saved.avail,saved.name,saved.price,saved.catalog,saved.producers,saved.raid,
  saved.camping,saved.auction
CP:InvalidateReservations()
print("PASS: 2.0 basket across plans, shared stock, personal list, source filter, one Auctionator list and shopping round")
