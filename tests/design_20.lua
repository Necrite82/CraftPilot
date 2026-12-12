-- 2.0 window: four areas as bottom tabs, their pages in the header, classic pages reached through the areas.
local CP,createdFrames=...
local function named(name) for _,f in ipairs(createdFrames) do if rawget(f,"frameName")==name then return f end end end
local function shownButton(text)
  for _,f in ipairs(createdFrames) do
    if rawget(f,"displayText")==text and f:IsShown() and f:GetScript("OnClick") then return f end
  end
end
local saved={layout=CP.db.ui.layout,tab=CP.db.ui.tab,area=CP.db.ui.area,planPage=CP.db.ui.planPage,endgame=CP.db.ui.endgamePage,
  filter=CP.db.ui.collectFilter,trainer=CP.db.ui.trainerPage,vendor=CP.db.ui.vendorBrowser}
CP.db.ui.layout="wow"
CP:OpenTab("now")
assert(CP.db.ui.tab=="area" and CP.db.ui.area=="skill" and CP:AreaPage("skill")=="now","Jetzt skillen is the first page of Skillen")
local tabs={}
for i=1,4 do tabs[i]=named("CraftPilotProAreaTab"..i);assert(tabs[i] and tabs[i]:IsShown(),"Four area tabs") end
assert(not named("CraftPilotProSidebar"):IsShown(),"No sidebar in the new window")
assert(shownButton("Jetzt") and shownButton("Route") and shownButton("Details"),"Skillen pages in the header")

-- Classic links land on the matching area and page.
CP.db.ui.planPage="projects";CP:OpenTab("plan")
assert(CP.db.ui.area=="goals" and CP:AreaPage("goals")=="projects")
CP.db.ui.endgamePage="stock";CP:OpenTab("endgame")
assert(CP.db.ui.area=="goals" and CP:AreaPage("goals")=="raid")
CP.db.ui.endgamePage="wish";CP:OpenTab("endgame")
assert(CP.db.ui.area=="book" and CP:AreaPage("book")=="collection" and CP.db.ui.collectFilter=="wish")
CP.db.ui.vendorBrowser=true;CP:OpenTab("trainers")
assert(CP.db.ui.area=="book" and CP:AreaPage("book")=="merchants")
CP:OpenTab("reservations");assert(CP.db.ui.area=="goals" and CP:AreaPage("goals")=="order")

-- Tabs and pages switch by click.
tabs[3]:GetScript("OnClick")(tabs[3])
assert(CP.db.ui.area=="basket" and shownButton("Einkaufen") and shownButton("Verwerten"))
assert(shownButton("An Auctionator") and shownButton("Einkaufsrunde"),"Basket actions")
tabs[2]:GetScript("OnClick")(tabs[2])
local raid=shownButton("Raid-Vorrat");assert(raid);raid:GetScript("OnClick")(raid)
assert(CP.db.ui.area=="goals" and CP:AreaPage("goals")=="raid")
tabs[4]:GetScript("OnClick")(tabs[4])
local gold=shownButton("Gold");assert(gold);gold:GetScript("OnClick")(gold)
assert(CP:AreaPage("book")=="gold")
local lehrer=shownButton("Lehrer");lehrer:GetScript("OnClick")(lehrer)
assert(CP:AreaPage("book")=="trainers" and CP.db.ui.vendorBrowser==false)
tabs[1]:GetScript("OnClick")(tabs[1])
local route=shownButton("Route");route:GetScript("OnClick")(route)
assert(CP.db.ui.planPage=="crafts" and CP.db.ui.tab=="area","Route uses the plan page without leaving the area")

-- Extra pages keep their own place: Twinks from the header, the item search opens the items.
local twinks=shownButton("Twinks");assert(twinks);twinks:GetScript("OnClick")(twinks)
assert(CP.db.ui.tab=="twinks")
CP:OpenArea("skill")
local search=named("CraftPilotProItemSearch")
search:SetText("Linen");search:GetScript("OnTextChanged")(search,true)
assert(CP.db.ui.tab=="items" and CP.db.ui.itemQuery=="Linen")

local four=false
for _,card in ipairs(CP:HelpCards()) do if card.title=="DIE VIER BEREICHE" then four=true end end
assert(four,"The help explains the four areas")
-- The classic layout stays selectable and comes back as it was.
local layout
for _,card in ipairs(CP:SettingsCards()) do if (card.title or ""):find("Fensteraufbau",1,true) then layout=card end end
assert(layout);layout.action()
assert(CP.db.ui.layout=="classic" and named("CraftPilotProSidebar"):IsShown() and not tabs[1]:IsShown())
CP:OpenTab("plan");assert(CP.db.ui.tab=="plan")

CP.db.ui.layout,CP.db.ui.tab,CP.db.ui.area,CP.db.ui.planPage,CP.db.ui.endgamePage,CP.db.ui.collectFilter,CP.db.ui.trainerPage,CP.db.ui.vendorBrowser=
  saved.layout,saved.tab,saved.area,saved.planPage,saved.endgame,saved.filter,saved.trainer,saved.vendor
CP.db.ui.itemQuery=nil
CP:Render()
print("PASS: 2.0 window with area tabs, header pages, classic links, basket actions, item search and classic layout switch")
