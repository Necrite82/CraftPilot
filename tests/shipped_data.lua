-- The generated data that ships with the addon. The other tests use the frozen copies in tests/fixtures/data, so a
-- data update can only fail here: the addon starts with the real files, shows every page and no file is close to empty.
local priorLocale=GetLocale
GetLocale=function() return "deDE" end
CraftPilotProDB={}
local CP={}
for line in io.lines("CraftPilotPro.toc") do
  if line:match("%.lua$") then assert(shippedfile((line:gsub("\\","/"))))("CraftPilot",CP) end
end
CP:Initialize()
for _,key in ipairs(CP.Data.order) do
  CP.db.view=key
  for _,tab in ipairs({"now","stages","mats","plan","trainers","camping","economy"}) do CP:OpenTab(tab) end
end

local least={alchemy=170,blacksmithing=420,enchanting=215,engineering=235,leatherworking=495,tailoring=400,
  mining=15,cooking=120,firstaid=28,herbalism=0,skinning=0,fishing=0} -- the last three only have ranks
local total=0
for profession,count in pairs(least) do
  assert(CP:CatalogCount(profession)>=count,profession..": only "..CP:CatalogCount(profession).." recipes")
  for id,r in pairs((CP:Catalog(profession) or {recipes={}}).recipes) do
    total=total+1
    assert(type(r.name)=="string" and r.name~="" and type(r.mats)=="table" and type(r.get)=="table",profession.." recipe "..id)
    -- orange may lie above yellow (learned late), the other three rise
    local c=r.colors
    assert(not c or (c[2]<=c[3] and c[3]<=c[4]),r.name..": the colours rise from yellow to grey")
    for item,n in pairs(r.mats) do assert(item>0 and n>0,r.name..": material "..item) end
  end
end

-- Generated trainer list (CMaNGOS ranks) plus hand-kept additions.
local profs,seen,generated={}, {},0
for _,npc in ipairs(CP.Data.trainers) do
  local key=npc.profession..":"..npc.name
  assert(not seen[key],"Duplicate trainer "..key)
  seen[key]=true
  profs[npc.profession]=(profs[npc.profession] or 0)+1
  assert(({[75]=true,[150]=true,[225]=true,[300]=true})[npc.cap],"Unexpected rank cap "..tostring(npc.cap))
  if npc.generated then generated=generated+1 end
end
for profession in pairs(least) do assert((profs[profession] or 0)>0,"no trainer for "..profession) end
local nodes=0
for _ in pairs(CP.GatheringItems) do nodes=nodes+1 end
assert(nodes>=35,"only "..nodes.." gathered items")
GetLocale=priorLocale
print("PASS: shipped data loads, "..total.." recipes, "..generated.." generated trainers, "..nodes.." gathered items")
