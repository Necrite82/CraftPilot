-- 1.3.0: recipe collection: progress, missing with sources, filters, zone tour.
local CP=...
local saved={rec=CP.db.recipes.engineering,zone=CP.CurrentZoneName,goto_=CP.RecipeGoTo,way=CP.SetWaypoint,f=CP.db.ui.collectFilter,z=CP.db.ui.collectZone,tour=CP.tour}
CP.db.recipes.engineering={}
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
CP.db.ui.collectFilter="vendor";CP.db.ui.collectZone=false
local cards=CP:CollectionCards("engineering")
assert(cards[1].title:find("Sammlung",1,true))
-- zone tour
CP.CurrentZoneName=function() return "Tanaris" end
CP.RecipeGoTo=function(_,_,id) return {label="Vendor",kind="vendor",location={name="Vendor",zone="Tanaris",map=1,x=.5,y=.5}} end
local waypoint;CP.SetWaypoint=function(_,loc) waypoint=loc;return true end
local stops=CP:CollectionZoneStops("engineering")
assert(#stops==1 and #stops[1].recipes>0,"One place in Tanaris")
assert(CP:StartCollectionTour("engineering") and CP.tour.collection and waypoint and waypoint.zone=="Tanaris")
CP.db.recipes.engineering,CP.CurrentZoneName,CP.RecipeGoTo,CP.SetWaypoint,CP.db.ui.collectFilter,CP.db.ui.collectZone,CP.tour=saved.rec,saved.zone,saved.goto_,saved.way,saved.f,saved.z,saved.tour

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
CP.QuestieItemDrops=function() return {{id=11443,name="Duplicate Gordok Ogre-Mage"}} end
assert(#CP:RecipeDrops(CP:Catalog("leatherworking").recipes[1255015])==1)
CP.QuestieItemDrops,CP.QuestieNpcRecord=oldDrops,oldRecord
local mooncloth=CP:RecipeSources("tailoring",19435)
assert(#mooncloth==1 and mooncloth[1].kind=="quest" and mooncloth[1].text:find("Meilosh",1,true) and mooncloth[1].text:find("240",1,true))
local questTarget=assert(CP:RecipeGoTo("tailoring",19435))
assert(questTarget.kind=="quest" and questTarget.location.map==1448)
assert(CP:StopMapPoints({{kind=questTarget.kind,name=questTarget.label,location=questTarget.location}})[1].kind=="quest")
print("PASS: 1.3.0 recipe collection: progress, sources, filters, zone tour; wishlist part of it")
