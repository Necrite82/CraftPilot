-- 2.1 Endgame area: epic recipes with their material paths, long cooldowns, key materials, the profession
-- network and the guild board (roster from the game, skill, cooldowns and recipe lists over the addon channel).
local CP,createdFrames=...
local function named(name) for _,f in ipairs(createdFrames) do if rawget(f,"frameName")==name then return f end end end
local function shownButton(text)
  for _,f in ipairs(createdFrames) do
    if rawget(f,"displayText")==text and f:IsShown() and f:GetScript("OnClick") then return f end
  end
end

-- Epics come from the catalog's product quality.
local epics=CP:EndgameEpics()
assert(#epics>=30,"The catalog knows the epic recipes")
local lionheart
for _,row in ipairs(epics) do
  assert(row.recipe.quality==4 and row.unconfirmed==(row.recipe.unavailable==true))
  if row.id==16729 then lionheart=row end
end
assert(lionheart and lionheart.key=="blacksmithing","Lionheart Helm is an epic of Blacksmithing")
assert(#CP:EndgameEpics("tailoring")>0 and #CP:EndgameEpics("alchemy")==0,"Filtered by profession")
local rifle
for _,row in ipairs(CP:EndgameEpics("engineering")) do if row.recipe.makes==18282 then rifle=row end end
assert(rifle and rifle.unconfirmed,"Epics without a confirmed source are listed and marked")

-- Craftable BiS items from GearPilot's ranks.
assert(CP.Data.bisCrafts and next(CP.Data.bisCrafts.items),"BiS data is loaded")
local all=CP:EndgameBiS()
assert(#all>=40,"Craftable BiS items")
for _,row in ipairs(all) do assert(row.recipe.makes==row.item and #row.uses>0) end
local hunter=CP:EndgameBiS("HUNTER")
assert(#hunter>0 and #hunter<#all,"Filtered by class")
for _,row in ipairs(hunter) do for _,u in ipairs(row.uses) do assert(u.class=="HUNTER") end end
CP.db.ui.endgameBiSAll=true
local bisCards=CP:EndgameBiSCards()
assert(#bisCards>=#all and bisCards[2].infoRows and #bisCards[2].infoRows>0 and #bisCards[2].infoRows[1]==3 and bisCards[2].reagents,"BiS cards with ranks and materials")
CP.db.ui.endgameBiSAll=nil
assert(#CP:EndgameWishlistCards()>0,"The wishlist page builds")

-- The path names the profession and the cooldown of each material.
local arcanite
for _,mat in ipairs(CP:EndgamePath(lionheart.recipe)) do if mat.item==12360 then arcanite=mat end end
assert(arcanite and arcanite.count==12 and arcanite.maker.key=="alchemy" and arcanite.cooldown==169200,
  "Arcanite comes from the alchemists' 47 hour transmute")

-- Long cooldowns: transmutes and Mooncloth, longest first.
local cds=CP:EndgameCooldownRecipes()
local seen={}
for _,row in ipairs(cds) do seen[row.id]=true;assert(row.recipe.cooldown>=20*3600) end
assert(seen[17187] and seen[18560],"Transmute: Arcanite and Mooncloth are long cooldowns")
assert(cds[1].id==18560,"Mooncloth (four days) leads the list")

-- Key materials and the network.
local keys=CP:EndgameKeyMaterials()
local arcaniteKey
for _,u in ipairs(keys) do if u.item==12360 then arcaniteKey=u end end
assert(arcaniteKey and #arcaniteKey.epics>=3,"Arcanite feeds several epics")
local network=CP:EndgameNetwork()
assert(network.blacksmithing and network.blacksmithing.alchemy and network.blacksmithing.alchemy[12360],
  "Blacksmithing needs Alchemy for Arcanite")

-- The cards build for every page.
for _,cards in ipairs({CP:EndgameEpicCards(),CP:EndgameCooldownCards(),CP:EndgameKeyMaterialCards(),CP:EndgameNetworkCards()}) do
  assert(#cards>1,"Every Endgame page has content")
end

-- Epic cards show their materials as tiles with a tooltip, and a map and the wishlist.
local helm
for _,c in ipairs(CP:EndgameEpicCards()) do if c.tooltipItem==12640 then helm=c end end
assert(helm and helm.reagents and #helm.reagents==5 and not (helm.detail or ""):find("×",1,true),"Materials as tiles, not as one line")
local arcTile
for _,m in ipairs(helm.reagents) do if m.item==12360 then arcTile=m end end
assert(arcTile and arcTile.count==12 and arcTile.note:find("47",1,true),"The tile says who makes it and the cooldown")
local wishButton
for _,b in ipairs(helm.buttons or {}) do if b.label=="Auf die Wunschliste" or b.label=="Von der Wunschliste" then wishButton=b end end
assert(wishButton,"Epic cards offer the wishlist")
local tileHeight=CP:ReagentGrid(CreateFrame("Button",nil,UIParent),helm.reagents,55,30,600)
assert(tileHeight>0,"Tiles are drawn")

-- An item the client has not loaded yet takes its name from the catalog.
local savedName,savedInfo=C_Item and C_Item.GetItemNameByID,GetItemInfo
if C_Item then C_Item.GetItemNameByID=function() return nil end end
GetItemInfo=function() return nil end
assert(CP:ItemName(249429)=="Pristine Scale","Catalog name instead of Item #")
if C_Item then C_Item.GetItemNameByID=savedName end
GetItemInfo=savedInfo

-- Quest chains from QuestieDB.
local savedLib=LibQuestieDB
local provider=CP.QuestieProvider
LibQuestieDB={Quest={Get=function(id,field)
  if field=="name" then return ({[2751]="Barbaric Battlements",[100]="Erste"})[id] end
  if field=="preQuestSingle" then return ({[2752]={2751},[2751]={100}})[id] end
end}}
CP.QuestieProvider=function() return LibQuestieDB end
local chain=CP:QuestieQuestChain(2752)
assert(#chain==2 and chain[1].id==100 and chain[2].name=="Barbaric Battlements","Quest chain, oldest first")
CP.QuestieProvider=provider;LibQuestieDB=savedLib

-- The guild board: the game's roster plus what CraftPilot members send.
local saved={IsInGuild=IsInGuild,GetGuildInfo=GetGuildInfo,C_Club=C_Club,C_ChatInfo=C_ChatInfo,C_GuildInfo=C_GuildInfo,
  strsplit=strsplit,GetRealmName=GetRealmName,GetNormalizedRealmName=GetNormalizedRealmName}
local sent={}
IsInGuild=function() return true end
GetGuildInfo=function() return "Pilotengilde" end
GetRealmName=function() return "Forever" end
GetNormalizedRealmName=function() return "Forever" end
strsplit=strsplit or function(sep,text)
  local out={}
  for part in (text..sep):gmatch("(.-)%"..sep) do out[#out+1]=part end
  return (unpack or table.unpack)(out)
end
C_ChatInfo={SendAddonMessage=function(prefix,msg,channel) sent[#sent+1]={prefix=prefix,msg=msg,channel=channel} end,
  RegisterAddonMessagePrefix=function() return true end}
C_Club={GetGuildClubId=function() return 7 end,GetClubMembers=function() return {1,2} end,
  GetMemberInfo=function(_,id)
    if id==1 then return {name="Gorbak-Forever",presence=1,profession1ID=164,profession2ID=186} end
    return {name="Liora",presence=0,profession1ID=197}
  end}
local asked={}
C_GuildInfo={QueryGuildMembersForRecipe=function(skillLine,id) asked[#asked+1]={skillLine,id} end}

-- what a member with CraftPilot sends
local readyAt=(time and time() or 0)+7200
CP:GuildReceive("H|2.1.0|WARRIOR|60|blacksmithing:300,mining:300","Gorbak-Forever")
CP:GuildReceive("C|1/1|17187:"..readyAt,"Gorbak-Forever")
local function b36(n) local d,o="0123456789abcdefghijklmnopqrstuvwxyz","";repeat local r=n%36;o=d:sub(r+1,r+1)..o;n=math.floor(n/36) until n==0;return o end
CP:GuildReceive("R|blacksmithing|1/2|"..b36(16729),"Gorbak-Forever")
assert(#CP:GuildCrafters("blacksmithing",16729)==0,"A list counts only once all its parts arrived")
CP:GuildReceive("R|blacksmithing|2/2|"..b36(16994),"Gorbak-Forever")
local crafters=CP:GuildCrafters("blacksmithing",16729)
assert(#crafters==1 and crafters[1].name=="Gorbak" and crafters[1].skill==300,"Gorbak can make the Lionheart Helm")
for _,c in ipairs(CP:EndgameEpicCards()) do
  if c.tooltipItem==12640 then assert(c.detail and c.detail:find("Gorbak",1,true),"The epic card names the guild crafter") end
end
local guildCds=CP:GuildCooldowns()
assert(guildCds[17187] and guildCds[17187][1].char=="Gorbak" and not guildCds[17187][1].ready,"Guild cooldowns with time left")

-- Liora has no CraftPilot: the server says she knows Mooncloth, a skill 230 tailoring recipe
local savedPost,savedMember=GetGuildRecipeInfoPostQuery,GetGuildRecipeMember
GetGuildRecipeInfoPostQuery=function() return 197,18560,1 end
GetGuildRecipeMember=function() return "Liora","Liora","PRIEST",false end
CP:GuildAsk("tailoring",18560)
CP:GuildRecipeAnswer()
-- and the server answers for Alchemy (nobody knows Arcanite here)
GetGuildRecipeInfoPostQuery=function() return 171,17187,0 end
CP:GuildRecipeAnswer()
GetGuildRecipeInfoPostQuery,GetGuildRecipeMember=savedPost,savedMember
local liora=CP:GuildMemberProfessions("Liora",{tailoring=true})
assert(liora.tailoring.recipes[18560] and liora.tailoring.estimated and liora.tailoring.skill==230,"Without CraftPilot: recipes and a lower bound for the skill")
CP:GuildReceive("H|2.1.0|WARRIOR|60|blacksmithing:300:9788,mining:300","Gorbak-Forever")
local gorbakInfo=CP:GuildMemberProfessions("Gorbak",{blacksmithing=true})
assert(gorbakInfo.blacksmithing.skill==300 and not gorbakInfo.blacksmithing.estimated and gorbakInfo.blacksmithing.spec==9788,"With CraftPilot: exact skill and specialization")
assert(gorbakInfo.blacksmithing.recipes[16729],"and the recipe list")

-- the board: everyone with a profession, sorted by skill, filtered by profession
local function boardNames(cards)
  local names={}
  for _,c in ipairs(cards) do if c.grid and c.title then names[#names+1]=c.title end end
  return names
end
local help
for _,c in ipairs(CP:GuildCards()) do if c.title=="So entsteht die Gildenliste" then help=c end end
assert(help and help.detail:find("Hintergrund",1,true) and help.buttons[1].label=="Ausblenden","The board explains how it is built")
help.buttons[1].action()
for _,c in ipairs(CP:GuildCards()) do assert(c.title~="So entsteht die Gildenliste","and the note can be hidden") end
local names=boardNames(CP:GuildCards())
assert(#names==2 and names[1]:find("Gorbak",1,true) and names[2]:find("Liora",1,true),"Highest skill first")
CP.db.ui.guildSort="skillAsc"
names=boardNames(CP:GuildCards())
assert(names[1]:find("Liora",1,true),"Lowest skill first")
CP.db.ui.guildSort=nil
CP.db.ui.guildFilter="tailoring"
names=boardNames(CP:GuildCards())
assert(#names==1 and names[1]:find("Liora",1,true),"Only tailors")
-- 2.1.2: only recipes with a bit in the guild's recipe masks (guild = true in the catalog) can be asked;
-- in WoW Forever those are the older Alchemy recipes. The background scan asks every one of them.
local alchemy={}
for _,q in ipairs(asked) do if q[1]==171 then alchemy[q[2]]=true end end
local scanAlchemy=CP:GuildScanRecipes("alchemy")
assert(#scanAlchemy>=20,"Alchemy recipes worth knowing that the server can answer")
for _,id in ipairs(scanAlchemy) do assert(alchemy[id] or id==17187,"The background scan asks every one of them (Arcanite is answered already)") end
assert(#CP:GuildScanRecipes("tailoring")==0,"Tailoring recipes have no bit and are not asked")
for _,q in ipairs(asked) do assert(q[1]==171,"Nothing without a bit is ever asked") end
assert(CP:GuildAskable("alchemy",17187) and not CP:GuildAskable("leatherworking",19084))
local crafters,answered=CP:GuildCrafters("leatherworking",19084)
assert(#crafters==0 and not answered,"Recipes without a bit stay unknown, not \"nobody\"")
local yes,no=CP:GuildSupportNames()
assert(#yes==1 and yes[1]=="Alchemie" and #no>=5,"The board names the professions the server answers for")
local percent=CP:GuildScanPercent()
assert(percent==nil or (percent>=0 and percent<=100))
CP.db.ui.guildFilter=nil
local gorbak,lioraCard
for _,c in ipairs(CP:GuildCards()) do
  if c.grid and c.title:find("Gorbak",1,true) then gorbak=c end
  if c.grid and c.title:find("Liora",1,true) then lioraCard=c end
end
assert(gorbak.infoRows[1][3]:find("300",1,true) and gorbak.footer:find("CraftPilot",1,true),"Members with CraftPilot show skill")
assert(lioraCard.footer:find("ohne CraftPilot",1,true) and lioraCard.infoRows[1][3]:find("230",1,true),"Members without CraftPilot with the lower bound")
-- the member's own page: recipe cards with materials
gorbak.buttons[1].action()
local member=CP:GuildCards()
local helmCard
for _,c in ipairs(member) do if c.tooltipItem==12640 then helmCard=c end end
assert(helmCard and helmCard.reagents and #helmCard.reagents==5,"Member recipes as full cards")
CP.db.ui.guildMember=nil

-- "Who can make it?" asks the server too, for members without CraftPilot
CP.db.ui.guildQuery="Lionheart"
local found=CP:GuildCards()
for _,q in ipairs(asked) do assert(q[1]~=164,"Blacksmithing recipes are not asked: the server cannot answer them") end
local hit
for _,c in ipairs(found) do if c.footer and c.footer:find("Lionheart Helm",1,true) then hit=c end end
assert(hit and hit.detail:find("Gorbak",1,true),"Search shows who can make it")
CP.db.ui.guildQuery=""

-- sharing: everything, only cooldowns or nothing
CP.db.ui.guildShare="off"
sent={}
CP:GuildBroadcast(true)
assert(#sent==0,"Nothing is sent when sharing is off")

-- the area: five pages and the search field on the guild page
CP.db.ui.layout="wow"
CP:OpenArea("endgame","guild")
assert(named("CraftPilotProAreaTab5") and named("CraftPilotProAreaTab5"):IsShown(),"Endgame is the fifth tab")
assert(shownButton("Epische Rezepte") and shownButton("BiS") and shownButton("Gilde") and shownButton("Wunschliste"),"Endgame pages in the header")
assert(CP.guildSearchBox and CP.guildSearchBox:IsShown(),"The guild page has its search field")
CP:OpenArea("endgame","epics")
assert(not CP.guildSearchBox:IsShown(),"Other pages hide it")
CP.db.ui.guildShare=nil

for k,v in pairs(saved) do _G[k]=v end
print("PASS: 2.1 Endgame area: epics, cooldowns, key materials, network and the guild board")
