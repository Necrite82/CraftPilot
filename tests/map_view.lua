-- 1.4.0: map window points, rank books/quests of the secondary professions, trainer page and tour on the map.
local CP,createdFrames=...
local saved=CP.db.professions.cooking
local savedFaction=UnitFactionGroup
UnitFactionGroup=function() return "Alliance" end
CP.db.professions.cooking={skill=140,cap=150}
assert(CP.MapOverlays and CP.MapOverlays.maps[1411],"map pieces loaded")
-- Expert cooking: book from Shandrina (Alliance), not from Wulan (Horde)
local entries,rank,recommended=CP:TrainerChoices("cooking")
assert(rank.cap==225 and recommended and recommended.name=="Shandrina" and recommended.how=="book","Expert cookbook vendor recommended")
for _,e in ipairs(entries) do assert(e.npc.name~="Wulan","Horde vendor hidden for Alliance") end
local gate=CP:RankGate("cooking")
assert(gate.how and gate.text:find(gate.how,1,true),"rank gate says how to learn")
local points=CP:TrainerMapPoints("cooking")
local book,trainer
for _,p in ipairs(points) do if p.kind=="book" then book=p end;if p.kind=="trainer" then trainer=p end end
assert(book and book.map==1440 and book.location.name=="Shandrina","book vendor on the map")
assert(trainer,"usual trainers on the map too")
-- The next rank: every text names the vendor and the zone, the map opens there and not in the zone you stand in.
do
  local record,map=CP.db.professions,C_Map.GetBestMapForUnit
  local before={record.firstaid,record.fishing}
  C_Map.GetBestMapForUnit=function() return 1456 end
  for side,places in pairs({Horde={cooking={"Wulan",1443},firstaid={"Balai Lok'Wein",1445},fishing={"Old Man Heming",1434}},
    Alliance={cooking={"Shandrina",1440},firstaid={"Deneb Walker",1417},fishing={"Old Man Heming",1434}}}) do
    UnitFactionGroup=function() return side end
    for key,place in pairs(places) do
      record[key]={skill=150,cap=150}
      local text=CP:RankGate(key).text
      assert(text:find(place[1],1,true) and text:find(CP:RankSource(key).zone,1,true),"vendor and zone named: "..text)
      assert(CP:ShowTrainerMap(key))
      local shown,zones=CP:MapPointsShown()
      assert(zones[1].map==place[2],side.." "..key.." opens in the zone of the book")
      local pins=0
      for _,p in ipairs(shown) do if p.title==place[1] and p.map==place[2] then pins=pins+1;assert(p.kind=="book" and p.label==place[1]) end end
      assert(pins==1,"one pin for the vendor")
      -- nowhere near the cap: your own zone comes first, unless the rank is asked for
      record[key]={skill=80,cap=150}
      CP:ShowTrainerMap(key)
      local _,mine=CP:MapPointsShown()
      local home;for _,z in ipairs(mine) do if z.map==1456 then home=true end end
      if home then assert(mine[1].map==1456,"own zone first") end
      CP:ShowTrainerMap(key,true)
      assert(select(2,CP:MapPointsShown())[1].map==place[2])
    end
  end
  C_Map.GetBestMapForUnit=map
  record.firstaid,record.fishing=before[1],before[2]
  record.cooking={skill=140,cap=150}
  UnitFactionGroup=function() return "Alliance" end
end
-- Artisan: needs 225, quest for first aid
CP.db.professions.cooking={skill=225,cap=225}
local artisan=CP:NextRank("cooking");assert(artisan.cap==300 and artisan.min==225)
assert(CP:RankSources("cooking")[1].name=="Dirge Quikcleave")
local savedAid=CP.db.professions.firstaid
CP.db.professions.firstaid={skill=225,cap=225}
local quest=CP:RankSources("firstaid")
assert(quest[1].how=="quest" and CP:RankQuestName(quest[1])=="Triage")
CP.db.professions.firstaid=savedAid
-- the window: points without a place are left out, a click sets the waypoint
local ok,n=CP:ShowMap("Test",{{map=1453,x=.5,y=.5,kind="vendor",title="A",location={name="A",zone="Z",map=1453,x=.5,y=.5}},{kind="vendor",title="ohne Ort"}})
assert(ok and n==1,"only points with a place")
assert(not CP:ShowMap("Leer",{}),"empty map says so instead of opening")
-- tour stops numbered
local stops={{kind="vendor",name="V",location={name="V",zone="Z",map=1453,x=.4,y=.4},recipes={{name="R1"},{name="R2"}}}}
local sp=CP:StopMapPoints(stops)
assert(#sp==1 and sp[1].label=="1" and sp[1].sub:find("R1",1,true))
assert(type(CP:CollectionMapPoints("cooking"))=="table" and type(CP:VendorMapPoints("cooking"))=="table")
-- 1.4.4: a merchant recipe card opens the map with all its vendors
local browse=CP:VendorRecipeBrowseOptions("cooking","","skill")
local many
for _,e in ipairs(browse) do if #e.vendors>1 then many=e;break end end
assert(many,"a cooking recipe sold by several vendors")
local shownTitle,shownPoints
local realShow=CP.ShowMap;CP.ShowMap=function(_,title,points) shownTitle,shownPoints=title,points;return true end
CP:ActivateRecipeRow("cooking",many)
assert(shownTitle and shownTitle:find(many.name,1,true) and #shownPoints>=1,"click on a merchant card shows its vendors on the map")
assert(CP.db.ui.selectedVendorRecipe==nil,"Looking at a merchant does not change the picked recipe")
assert(CP:RecipeMapPoints("cooking",many.id)[1].kind=="vendor","A recipe has a separate merchant map destination")
CP.ShowMap=realShow;CP.db.ui.selectedVendorRecipe=nil;CP.db.ui.selectedVendorKey=nil
-- No map textures in this client fixture: the map still offers a waypoint to the portal.
assert(CP:ShowMap("Boss",CP:RecipeSourceMapPoints("enchanting",1249107)))
local reached,oldWaypoint
oldWaypoint=CP.SetWaypoint
CP.SetWaypoint=function(_,location) reached=location end
for _,f in ipairs(createdFrames) do
  if type(f.displayText)=="string" and f.displayText:find("Wegpunkt · Blackrock Spire",1,true) and f:IsShown() then
    f:GetScript("OnClick")(f)
  end
end
CP.SetWaypoint=oldWaypoint
assert(reached and reached.map==1427 and reached.indoor,"The map can set the portal waypoint without map art")
CP.db.professions.cooking=saved
UnitFactionGroup=savedFaction
-- using the game's world map from an addon taints it: no file of ours may touch it
do
  local files = 0
  for entry in io.lines("CraftPilotPro.toc") do
    local file = entry:match("^([^#%s].-%.lua)%s*$")
    if file then
      file = "" .. file:gsub("\\", "/")
      files = files + 1
      for line in io.lines(file) do
        local code = line:gsub("%-%-.*", "")
        assert(not (code:find("WorldMapFrame", 1, true) or code:find("ToggleWorldMap", 1, true)
          or code:find("OpenWorldMap", 1, true)), file .. " uses the world map: " .. line)
      end
    end
  end
  assert(files > 5, "files read from the TOC")
end
print("PASS: 1.4.0 map: trainers, rank books and quests, vendors, tour stops; secondary professions Expert/Artisan")
