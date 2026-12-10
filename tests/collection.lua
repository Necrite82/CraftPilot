-- 1.3.0: recipe collection: progress, missing with sources, filters, zone tour.
local CP=...
local saved={rec=CP.db.recipes.engineering,owns=CP.OwnsProfession,zone=CP.CurrentZoneName,goto_=CP.RecipeGoTo,way=CP.SetWaypoint,f=CP.db.ui.collectFilter,tour=CP.tour}
CP.db.recipes.engineering={}
CP.OwnsProfession=function(_,key) return key=="engineering" end
local c=CP:RecipeCollection("engineering")
assert(c.total>50 and c.learned>0 and #c.missing>0 and c.learned+#c.missing==c.total,"Start recipes count as learned, the rest is missing")
local kinds={}
for _,row in ipairs(c.missing) do for k in pairs(row.kinds) do kinds[k]=true end end
assert(kinds.trainer and kinds.vendor,"Sources classified")
-- learning one moves it out of missing
local first=c.missing[1].id
CP.db.recipes.engineering={[first]={learned=true}}
assert(CP:RecipeCollection("engineering").learned==c.learned+1)
-- filter and cards
CP.db.ui.collectFilter="vendor"
local cards=CP:CollectionCards("engineering")
assert(cards[1].title:find("Gelernt",1,true) and type(cards[1].action)=="function")
assert(cards[2].title:find("Fehlend",1,true),"Learned recipes start collapsed")
local view=CP:CollectionView("engineering")
CP.db.ui.collectFilter="all"
assert(#CP:CollectionCards("engineering")[2].buttons>0,"The missing recipes can be browsed beyond the first page")
CP.db.recipes.engineering[999991]={name="Live-only fixture",learned=true}
view.query="live-only fixture"
view.knownOpen=true
local liveCards=CP:CollectionCards("engineering")
assert(liveCards[2].recipeID==999991,"A recipe read from the client is searchable even without a catalog row")
view.knownOpen=false
view.query="274389"
local unknown=CP:CollectionCards("engineering")
assert(unknown[3].title==CP.L("Keine passenden Rezepte") and unknown[4].title:find(CP.L("Noch nicht verfügbar"),1,true)
  and not unknown[5],"Recipes without a source sit in their own collapsed section")
assert(CP:RecipeCollection("engineering").pending[1] and c.total==#c.missing+c.learned)
view.pendingOpen=true
unknown=CP:CollectionCards("engineering")
assert(unknown[5].recipeID==1293849 and unknown[5].detail==CP.L("Bezugsquelle noch offen"))
view.pendingOpen=false
for _,b in ipairs(unknown[5].buttons) do assert(b.label~=CP.L("Karte"),"Do not set a waypoint for an unknown source") end
assert(CP:CollectionView("alchemy").query=="","Profession views keep independent search state")
-- zone tour
CP.CurrentZoneName=function() return "Tanaris" end
CP.RecipeGoTo=function(_,_,id) return {label="Vendor",kind="vendor",location={name="Vendor",zone="Tanaris",map=1,x=.5,y=.5}} end
local waypoint;CP.SetWaypoint=function(_,loc) waypoint=loc;return true end
local stops=CP:CollectionZoneStops("engineering")
assert(#stops==1 and #stops[1].recipes>0,"One place in Tanaris")
assert(CP:StartCollectionTour("engineering") and CP.tour.collection and waypoint and waypoint.zone=="Tanaris")
CP.db.recipes.engineering,CP.OwnsProfession,CP.CurrentZoneName,CP.RecipeGoTo,CP.SetWaypoint,CP.db.ui.collectFilter,CP.tour=
  saved.rec,saved.owns,saved.zone,saved.goto_,saved.way,saved.f,saved.tour
CP.collectionViews=nil

local oldDrops,oldRecord=CP.QuestieItemDrops,CP.QuestieNpcRecord
CP.QuestieItemDrops=function() return {} end
CP.QuestieNpcRecord=function() return nil end
for _,row in ipairs({
  {"engineering",1266930,8545,"Abomination",1423},
  {"enchanting",1249107,16080,"Mor Grayhoof"},
  {"leatherworking",1255015,11443,"Gordok Ogre-Mage",1444},
}) do
  local key,id,npc,name,map=row[1],row[2],row[3],row[4],row[5]
  local recipe=CP:Catalog(key).recipes[id]
  assert(not recipe.unavailable and CP:RecipeSourceKinds(recipe).drop)
  local sources=CP:RecipeSources(key,id)
  assert(#sources==1 and sources[1].npc==npc and sources[1].text:find(name,1,true))
  if map then assert(CP:RecipeGoTo(key,id).location.map==map) end
end
local portal=CP:RecipeSourceMapPoints("enchanting",1249107)[1]
assert(portal and portal.location.indoor and portal.map==1427 and portal.title:find("Instanzeingang",1,true))
assert(portal.sub:find("Mor Grayhoof",1,true),"A portal pin identifies the boss inside")
local outdoor=CP:RecipeSourceMapPoints("leatherworking",1255015)[1]
assert(outdoor and not outdoor.location.indoor and outdoor.map==1444,"Outdoor drops point to the creature")
CP.QuestieItemDrops=function() return {{id=11443,name="Duplicate Gordok Ogre-Mage"}} end
assert(#CP:RecipeDrops(CP:Catalog("leatherworking").recipes[1255015])==1)
CP.QuestieItemDrops,CP.QuestieNpcRecord=oldDrops,oldRecord
local mooncloth=CP:RecipeSources("tailoring",19435)
assert(#mooncloth==1 and mooncloth[1].kind=="quest" and mooncloth[1].text:find("Meilosh",1,true) and mooncloth[1].text:find("240",1,true))
local questTarget=assert(CP:RecipeGoTo("tailoring",19435))
assert(questTarget.kind=="quest" and questTarget.location.map==1448)
assert(CP:StopMapPoints({{kind=questTarget.kind,name=questTarget.label,location=questTarget.location}})[1].kind=="quest")

local mapAPI,journalAPI,instanceForMap=C_Map,C_EncounterJournal,EJ_GetInstanceForMap
local dropList,npcPoints=CP.RecipeDrops,CP.QuestieNpcPoints
CP.RecipeDrops=function() return {{id=123,name="Fixture boss",zone="Fixture dungeon"}} end
CP.QuestieNpcPoints=function() return {{map=8800,x=.22,y=.34}} end
C_Map={GetBestMapForUnit=function() return 1444 end,
  GetMapInfo=function(id) return {mapType=id==8800 and 4 or 3,name=id==8800 and "Fixture dungeon" or "Fixture zone"} end,
  GetMapChildrenInfo=function(continent) return continent==1414 and {{mapID=1444,name="Fixture zone"}} or {} end}
C_EncounterJournal={GetDungeonEntrancesForMap=function() return {{journalInstanceID=41,name="Fixture dungeon",
  position={GetXY=function() return .41,.63 end}}} end}
EJ_GetInstanceForMap=function(id) return id==8800 and 41 or 0 end
local dynamicPortal=CP:RecipeSourceMapPoints("alchemy",1293559)[1]
assert(dynamicPortal and dynamicPortal.map==1444 and dynamicPortal.x==.41 and dynamicPortal.y==.63)
assert(dynamicPortal.location.indoor and dynamicPortal.sub:find("Fixture boss",1,true))
C_EncounterJournal=nil
assert(#CP:RecipeSourceMapPoints("alchemy",1293559)==0,"Do not route through an indoor pin on a different map")
local provider=CP.QuestieProvider
local support={Npc={Get=function(_,field) if field=="zoneID" then return 101 end end},
  Item={},Support={Get=function() return {private={areaIdToUiMapId="{[14]=1444,[101]=8800}",dungeons={
    [100]={"Fixture dungeon",{101},14,{{14,61,72}}}}}} end}}
CP.QuestieProvider=function() return support end
local approach=CP:RecipeSourceMapPoints("alchemy",1293559)[1]
assert(approach and approach.location.approach and approach.x==.61 and approach.y==.72)
CP.QuestieProvider=provider
C_Map,C_EncounterJournal,EJ_GetInstanceForMap=mapAPI,journalAPI,instanceForMap
CP.RecipeDrops,CP.QuestieNpcPoints=dropList,npcPoints
print("PASS: profession recipe pages, collapse, pagination, live recipes, unknown sources, zone tour and drop navigation")
