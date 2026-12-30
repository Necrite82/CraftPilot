local _, CP = ...
local L=CP.L
-- 2.0: the new window is warm like Blizzard's frames. Cool blue-grey colours turn into the matching warm tone
-- (red and blue swap places), so surfaces, tables and accents fit the rock and metal art.
function CP:Warm(r,g,b,a)
  if self.wowButtons and b>r then return b,g,r,a end
  return r,g,b,a
end
_G.CraftPilotPro = CP
local D = CP.Data
local pending = false
local pendingCapture = false

local function safe(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, ...)
  if ok then return value end
  return nil
end

function CP:Say(message)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffddb978CraftPilot:|r " .. tostring(message))
  end
end

function CP:Initialize()
  if type(CraftPilotProDB) ~= "table" then CraftPilotProDB = {} end
  local db = CraftPilotProDB
  if type(db.professions) ~= "table" then db.professions = {} end
  if type(db.recipes) ~= "table" then db.recipes = {} end
  if not D.professions[db.view] then db.view = "engineering" end
  if db.mode ~= "cash" and db.mode ~= "value" then db.mode = "cash" end
  if type(db.includeBank) ~= "boolean" then db.includeBank = true end
  if type(db.ui) ~= "table" then db.ui = {} end
  -- 2.3: the cockpit is the window now; Blizzard's frame and the classic sidebar stay selectable in the settings.
  -- Whoever knows the old window is told once how to get it back, not again on every character.
  if db.ui.cockpitHint == nil then
    local chosen = type(CraftPilotProAccountDB) == "table" and CraftPilotProAccountDB.window
    db.ui.cockpitHint = db.ui.layout == "wow" and chosen == nil
    if db.ui.layout ~= "classic" then db.ui.layout = chosen or "cockpit" end
  end
  if db.ui.layout ~= "classic" and db.ui.layout ~= "wow" then db.ui.layout = "cockpit" end
  -- 2.0: no EllesmereUI skin any more; "auto" becomes the dark colours.
  if db.ui.skin ~= "dark" and db.ui.skin ~= "classic" then
    db.ui.skin = "dark"
  end
  if type(db.ui.selectedTrainers) ~= "table" then db.ui.selectedTrainers = {} end
  if type(db.ui.selectedRecipes) ~= "table" then db.ui.selectedRecipes = {} end
  if type(db.plans) ~= "table" then db.plans = {} end
  if type(db.ui.autoOpen) ~= "boolean" then db.ui.autoOpen = true end
  if type(db.bank) ~= "table" then db.bank = {} end
  if type(db.bank.items) ~= "table" then db.bank.items = {} end
  if not ({cost=true,chance=true,missing=true,name=true})[db.ui.recipeSort] then
    db.ui.recipeSort="cost"
  end
  if type(db.ui.width) ~= "number" then db.ui.width=750 end
  if type(db.ui.height) ~= "number" then db.ui.height=676 end
  if type(db.ui.position) ~= "table" then db.ui.position = nil end
  self.db = db
  -- QuestieDB, when installed, is loaded first (optional dependency); complete the trainer list from it.
  if self.BuildTrainers then self:BuildTrainers() end
  if self.MigrateEconomyState then self:MigrateEconomyState() end
  if self.InitializeCostingState then self:InitializeCostingState() end
  self:InitializePlanning();self:InitializeDiagnostics()
  if self.InitializeControls then self:InitializeControls() end
  if self.InitializeVersionChecks then self:InitializeVersionChecks() end
  self:Refresh(false)
end

-- Bank stock is a saved snapshot from the last actual bank visit.
-- Closed-bank data is never labelled as live.
function CP:RawItemCount(itemID, includeBank)
  local n
  if C_Item then n=safe(C_Item.GetItemCount,itemID,includeBank,false) end
  if type(n)~="number" then n=safe(GetItemCount,itemID,includeBank,false) end
  return type(n)=="number" and math.max(0,n) or 0
end

function CP:BankCount(itemID)
  if not self.db or not self.db.bank then return 0,false end
  local bank=self.db.bank
  if self.bankIsOpen then
    local value=math.max(0,self:RawItemCount(itemID,true)-self:RawItemCount(itemID,false))
    bank.items[itemID]=value
    if type(time)=="function" then bank.scannedAt=time() end
    return value,true,true
  end
  -- Away from the bank the client usually still knows the number. Otherwise the last visit counts, where every slot
  -- was read: an item that was not there is known to be missing, not unknown.
  local live=self:RawItemCount(itemID,true)-self:RawItemCount(itemID,false)
  if live>0 then return live,true,true end
  local me=self.CurrentCharacter and self:CurrentCharacter()
  if me and me.bankScanned then return (me.bank or {})[itemID] or 0,false,true end
  local cached=bank.items[itemID]
  return type(cached)=="number" and math.max(0,cached) or 0,false,
    type(cached)=="number"
end

local unpackValues=unpack or table.unpack
local function packValues(...) return {n=select("#",...),...} end
-- 1.4.4: within one frame (a redraw or a path calculation) the stock of an item does not change; it was counted
-- tens of thousands of times a minute. The game time stays the same during a frame; without it nothing is kept.
function CP:ItemAvailability(itemID)
  local now=type(GetTime)=="function" and GetTime() or nil
  if not now then return self:ItemAvailabilityUncached(itemID) end
  local cache=self.availabilityCache
  if not cache or cache.at~=now or cache.bank~=(self.db and self.db.includeBank) then
    cache={at=now,bank=self.db and self.db.includeBank,items={}};self.availabilityCache=cache
  end
  local hit=cache.items[itemID]
  if not hit then
    hit=packValues(self:ItemAvailabilityUncached(itemID))
    if itemID~=nil then cache.items[itemID]=hit end
  end
  return unpackValues(hit,1,hit.n)
end
function CP:ItemAvailabilityUncached(itemID)
  local bags=self:RawItemCount(itemID,false)
  -- Twinks on the same realm and faction can mail their stock; counted unless switched off.
  local alts=self.AltReachable and self:AltReachable(itemID) or 0
  -- Your own mailbox counts too, as read at the last visit.
  local mail=self.OwnMail and self:OwnMail(itemID) or 0
  if self.db and self.db.includeBank then
    local bank,live,known=self:BankCount(itemID)
    return bags+bank+mail+alts,bags,bank,live,known,alts,mail
  end
  return bags+mail+alts,bags,0,false,true,alts,mail
end

function CP:ItemCount(itemID)
  local count=self:ItemAvailability(itemID)
  return count
end

function CP:BankStatus()
  if not self.db then return L("Bank nicht erfasst") end
  if not self.db.includeBank then return L("Bank aus") end
  if self.bankIsOpen then return "Bank LIVE" end
  if self.db.bank.scannedAt then
    local stamp=type(date)=="function" and date("%d.%m. %H:%M",self.db.bank.scannedAt)
    return L("Bank zuletzt erfasst")..(stamp and (" "..stamp) or "")
  end
  return L("Bank unbekannt – einmal öffnen")
end

function CP:SnapshotBankMaterials()
  if not self.bankIsOpen or not self.db then return end
  local items={}
  for _,recipes in pairs(self.db.recipes) do
    for _,recipe in pairs(recipes) do
      if type(recipe.mats)=="table" then
        for _,mat in ipairs(recipe.mats) do
          if type(mat[1])=="number" then items[mat[1]]=true end
        end
      end
    end
  end
  for itemID in pairs(items) do self:BankCount(itemID) end
  if type(time)=="function" then self.db.bank.scannedAt=time() end
end

function CP:ItemName(itemID)
  local name
  if C_Item then name = safe(C_Item.GetItemNameByID,itemID) end
  if not name then name = safe(GetItemInfo,itemID) end
  if type(name) == "string" then return name end
  -- Not in the client's cache yet: ask for it (the window redraws once it arrives) and use the catalog's name.
  if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
    self.marketRequested = self.marketRequested or {}
    if not self.marketRequested[itemID] then
      self.marketRequested[itemID] = true
      safe(C_Item.RequestLoadItemDataByID,itemID)
    end
  end
  for _,data in pairs(self.CatalogData or {}) do
    local known = type(data) == "table" and type(data.items) == "table" and data.items[itemID]
    if type(known) == "string" then return known end
  end
  return "Item #" .. tostring(itemID)
end

function CP:Price(itemID)
  if type(self.PriceDetails)=="function" then
    local data=self:PriceDetails(itemID)
    return data and data.price
  end
  local a = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  local p = a and safe(a.GetAuctionPriceByItemID, "CraftPilot", itemID)
  if type(p) == "number" and p > 0 then return p end
  return nil
end

-- Read ownership from live character APIs, never from a saved/reference skill.
local function pack(...) return {n=select("#",...),...} end
local function legacyProfessionSkills()
  local found={}
  if type(GetProfessions)~="function" or type(GetProfessionInfo)~="function" then return found end
  local values=pack(pcall(GetProfessions))
  if not values[1] then return found end
  -- Keep nil holes and inspect every returned slot; layouts differ by client.
  for i=2,values.n do
    local index=values[i]
    if type(index)=="number" then
      local ok,name,icon,skill,cap,abilities,offset,id=pcall(GetProfessionInfo,index)
      if ok and type(skill)=="number" and type(cap)=="number" then
        for key,meta in pairs(D.professions) do
          if meta.id==id then found[key]={skill=math.max(0,skill),cap=math.max(0,cap),name=type(name)=="string" and name or meta.name};break end
        end
      end
    end
  end
  return found
end
local function nativeOwnedProfession(key)
  local T=_G.C_TradeSkillUI
  if not T or safe(T.IsTradeSkillLinked) or safe(T.IsTradeSkillGuild) or safe(T.IsNPCCrafting) then return nil end
  local meta=D.professions[key]
  local info=safe(T.GetProfessionInfoBySkillLineID,meta.id)
  if type(info)~="table" or (info.professionID~=meta.id and info.parentProfessionID~=meta.id)
    or type(info.skillLevel)~="number" or info.skillLevel<=0
    or type(info.maxSkillLevel)~="number" or info.maxSkillLevel<=0 then return nil end
  return {skill=info.skillLevel,cap=info.maxSkillLevel,name=type(info.professionName)=="string" and info.professionName or meta.name}
end
function CP:RefreshProfessionSkills()
  local found=legacyProfessionSkills()
  for key in pairs(D.professions) do
    local record=found[key] or nativeOwnedProfession(key)
    if record then
      self.db.professions[key]=record
      if self.unseenProfessions then self.unseenProfessions[key]=nil end
    elseif self.db.professions[key] and next(found) then self:ForgetProfession(key) end
  end
end
-- A dropped profession must not count as yours any more. The list can be incomplete right after login, so it has to
-- be missing several times over more than a minute while other professions are reported.
function CP:ForgetProfession(key)
  local t=type(GetTime)=="function" and GetTime() or nil
  if not t then return end
  self.unseenProfessions=self.unseenProfessions or {}
  local unseen=self.unseenProfessions[key]
  if not unseen then self.unseenProfessions[key]={since=t,count=1};return end
  unseen.count=unseen.count+1
  if unseen.count<5 or t-unseen.since<60 then return end
  self.unseenProfessions[key]=nil
  self.db.professions[key]=nil
  for _,recipe in pairs(self.db.recipes[key] or {}) do recipe.learned=false end
  local me=self.CurrentCharacter and self:CurrentCharacter()
  if me then
    if me.learned then me.learned[key]=nil end
    if me.professions then me.professions[key]=nil end
    for id,cd in pairs(me.cooldowns or {}) do if cd.key==key then me.cooldowns[id]=nil end end
  end
  self.pathCache=nil
end

function CP:RankCharacterLevel(key,rank)
  if not rank then return 0 end
  local exceptions=D.rankLevelExceptions and D.rankLevelExceptions[key]
  return (exceptions and exceptions[rank.cap]) or rank.level
end

function CP:DetectProfession()
  local T = _G.C_TradeSkillUI
  if not T then return nil end
  if safe(T.IsTradeSkillLinked) or safe(T.IsTradeSkillGuild) or safe(T.IsNPCCrafting) then return nil end
  local info = safe(T.GetBaseProfessionInfo)
  if type(info) ~= "table" then return nil end
  local id = info.professionID or info.skillLineID or info.parentProfessionID
  local name = type(info.professionName) == "string" and info.professionName:lower() or ""
  for key, meta in pairs(D.professions) do
    if id == meta.id then return key, info end
  end
  local patterns = {
    engineering={"ingenieur","engineer"}, mining={"bergbau","mining"},
    blacksmithing={"schmiede","blacksmith"}, enchanting={"verzauber","enchant"},
    herbalism={"kräuter","kraeuter","herbal"}, alchemy={"alchem"},
    tailoring={"schneid","tailor"}, leatherworking={"lederverarbeit","leatherwork"},
    skinning={"kürschner","kuerschner","skinning"}, cooking={"kochen","cooking"},
    firstaid={"erste hilfe","first aid"}, fishing={"angeln","fishing"},
  }
  for key, names in pairs(patterns) do
    for _,needle in ipairs(names) do
      if name:find(needle,1,true) then return key,info end
    end
  end
  return nil
end

-- Do not estimate a price when the client reports an optional/multiple-choice
-- reagent: such a recipe cannot be scored accurately from a single item.
local function schematicMats(T,recipeID)
  local schematic = safe(T.GetRecipeSchematic,recipeID,false)
  if type(schematic) ~= "table" or type(schematic.reagentSlotSchematics) ~= "table" then
    return nil,schematic
  end
  local mats={}
  for _,slot in ipairs(schematic.reagentSlotSchematics) do
    local qty = slot.quantityRequired or 0
    if qty > 0 then
      if slot.reagentType ~= nil and slot.reagentType ~= 1 then return nil,schematic end
      if type(slot.reagents) ~= "table" or #slot.reagents ~= 1
          or type(slot.reagents[1].itemID) ~= "number" then return nil,schematic end
      mats[#mats+1] = {slot.reagents[1].itemID,qty}
    end
  end
  if #mats == 0 then return nil,schematic end
  return mats,schematic
end

function CP:CaptureProfession()
  local key, info = self:DetectProfession()
  if not key then return false end
  local skill=math.max(0,tonumber(info.skillLevel) or 0)
  local cap=math.max(0,tonumber(info.maxSkillLevel) or 0)
  self.db.professions[key] = {skill=skill,cap=cap,name=info.professionName or D.professions[key].name}
  -- Follow the profession window when it opens or changes, not with every update of it: a profession picked in
  -- CraftPilot stays picked.
  if self.capturedProfession~=key then self.db.view=key;self.capturedProfession=key end
  local T=C_TradeSkillUI
  local ids=safe(T.GetAllRecipeIDs)
  local filtered=false
  if type(ids)~="table" or #ids==0 then
    ids=safe(T.GetFilteredRecipeIDs)
    filtered=true
  end
  if type(ids)~="table" then return true end
  local known=self.db.recipes[key] or {}
  self.db.recipes[key]=known
  local count=0
  for _,id in ipairs(ids) do
    local detail=safe(T.GetRecipeInfo,id)
    if type(detail)=="table" and type(id)=="number" then
      local old=known[id] or {}
      old.name=detail.name or old.name or (L("Rezept ")..id)
      if detail.icon or detail.iconID then old.icon=detail.icon or detail.iconID end
      local output=safe(T.GetRecipeOutputItemData,id)
      if type(output)=="table" then
        old.outputKnown=true
        old.outputItemID=type(output.itemID)=="number" and output.itemID>0 and output.itemID or nil
        old.icon=output.icon or output.iconID or old.icon
      end
      old.learned=detail.learned == true
      old.disabled=detail.disabled == true
      old.canSkillUp=detail.canSkillUp
      if old.colorObservedDifficulty~=detail.relativeDifficulty or type(old.colorObservedStart)~="number" then
        old.colorObservedStart=skill;old.colorObservedDifficulty=detail.relativeDifficulty
      end
      old.difficulty=detail.relativeDifficulty
      old.snapshotSkill=skill
      local mats,schematic=schematicMats(T,id)
      old.mats=mats
      old.outputMin=schematic and schematic.quantityMin
      old.outputMax=schematic and schematic.quantityMax
      known[id]=old
      count=count+1
    end
  end
  self.db.lastCapture={key=key,skill=skill,filtered=filtered,count=count}
  local selected=self.db.ui.selectedVendorRecipe
  if self.db.ui.selectedVendorKey==key and known[selected] and known[selected].learned then
    self.db.ui.selectedRecipes[key]=selected
    self.db.ui.selectedVendorRecipe=nil;self.db.ui.selectedVendorKey=nil
    self.db.ui.vendorOnly=false
  end
  if self.bankIsOpen then self:SnapshotBankMaterials() end
  return true
end

local odds={ [0]=1, [1]=0.70, [2]=0.35, [3]=0 }
function CP:Options(profession)
  local p=self.db.professions[profession]
  if not p or (type(p.cap)=="number" and p.skill>=p.cap) or (D.professions[profession].gathering and not D.professions[profession].crafting) then return {} end
  local values={}
  -- Recipe difficulty refers only to the skill at the time of capture.
  for id,recipe in pairs(self.db.recipes[profession] or {}) do
    local chance=odds[recipe.difficulty]
    if recipe.learned and not recipe.disabled and recipe.canSkillUp ~= false
       and recipe.snapshotSkill == p.skill and chance and chance > 0
       and self:SkillPolicyAllows(profession,id,nil,p.skill,chance)
       and type(recipe.mats)=="table" then
      local cost,missing,unknown=0,0,{}
      local aggregate={}
      for _,mat in ipairs(recipe.mats) do
        aggregate[mat[1]]=(aggregate[mat[1]] or 0)+mat[2]
      end
      local fromStorage=false
      for item,needed in pairs(aggregate) do
        local owned=self:AvailableForPlan(item,profession)
        local deficit=math.max(0,needed-owned)
        missing=missing+deficit
        -- Owned but not in the bags: the bank or a twink has to supply it first.
        if deficit==0 and self:RawItemCount(item,false)<needed then fromStorage=true end
        local pricedQty=self.db.mode=="value" and needed or deficit
        if pricedQty>0 then
          local price=self:Price(item)
          if price then cost=cost+price*pricedQty else unknown[#unknown+1]=item end
        end
      end
      values[#values+1]={id=id, name=recipe.name, icon=recipe.icon, outputItemID=recipe.outputItemID, mats=recipe.mats,
        chance=chance, difficulty=recipe.difficulty, cost=cost/chance, missing=missing,
        unknown=#unknown>0, unknownItems=unknown, fromStorage=fromStorage}
    end
  end
  table.sort(values,function(a,b)
    if a.unknown~=b.unknown then return not a.unknown end
    if self.db.ui.preferReliableSkill and (a.chance<.5)~=(b.chance<.5) then return a.chance>=.5 end
    if a.cost~=b.cost then return a.cost<b.cost end
    if a.missing~=b.missing then return a.missing<b.missing end
    if a.chance~=b.chance then return a.chance>b.chance end
    return a.id<b.id
  end)
  return values
end

function CP:SortedOptions(profession)
  local items=self:Options(profession)
  local mode=self.db.ui.recipeSort
  if mode=="cost" then return items end
  table.sort(items,function(a,b)
    if mode=="chance" and a.chance~=b.chance then return a.chance>b.chance end
    if mode=="missing" and a.missing~=b.missing then return a.missing<b.missing end
    if mode=="name" and a.name~=b.name then return a.name<b.name end
    if a.unknown~=b.unknown then return not a.unknown end
    if a.cost~=b.cost then return a.cost<b.cost end
    return a.id<b.id
  end)
  return items
end

-- A click on a recipe somewhere in the addon: show exactly this one.
function CP:PickRecipe(key,id)
  self.db.ui.selectedRecipes=self.db.ui.selectedRecipes or {}
  self.db.ui.selectedRecipes[key]=id
  self.db.ui.selectedVendorRecipe=nil;self.db.ui.selectedVendorKey=nil
  self.pickedRecipe={key=key,id=id,skill=(self.db.professions[key] or {}).skill}
end
function CP:SelectedOption(profession)
  local list=self:SortedOptions(profession)
  local selected=self.db.ui.selectedRecipes[profession]
  local picked=self.pickedRecipe
  if type(selected)=="number" then
    for _,entry in ipairs(list) do
      if entry.id==selected then return entry,list end
    end
  end
  -- A recipe opened on purpose that gives no points (grey, or the profession is at its cap) is shown as well, until
  -- another one is picked or the skill changes.
  local native=picked and picked.key==profession and picked.id==selected and (self.db.recipes[profession] or {})[selected]
  if native and native.learned and picked.skill==(self.db.professions[profession] or {}).skill then
    return {id=selected,name=native.name or self:RecipeName(profession,selected),icon=native.icon,outputItemID=native.outputItemID,
      mats=type(native.mats)=="table" and native.mats or {},chance=0,difficulty=3,cost=0,missing=0,unknown=false,unknownItems={},outside=true},list
  end
  local step=self:ForwardRouteStep(profession)
  if step and step.forward and self.db.ui.recipeSort=="cost" then
    for i,entry in ipairs(list) do if entry.id==step.id then table.remove(list,i);table.insert(list,1,entry);return entry,list end end
  end
  return list[1],list
end

function CP:CurrentStage(key)
  local skill=(self.db.professions[key] or {}).skill or 1
  for _,stage in ipairs(D.stages[key] or {}) do
    if skill>=stage[1] and skill<stage[2] then return stage end
  end
  return (D.stages[key] or {})[#(D.stages[key] or {})]
end

function CP:NextRank(key)
  if D.professions[key].ranksUnverified then return nil end
  local p=self.db.professions[key] or {}
  local cap=p.cap or 0
  for _,rank in ipairs(D.ranks) do
    if rank.cap > cap then
      local min=D.rankMinOverrides and D.rankMinOverrides[key] and D.rankMinOverrides[key][rank.cap]
      if min then return {cap=rank.cap,min=min,level=rank.level,name=rank.name} end
      return rank
    end
  end
  return nil
end
-- 1.4.0: who teaches the next rank when it is not a normal trainer (secondary professions: book or quest).
function CP:RankSources(key,rank)
  rank=rank or self:NextRank(key)
  return rank and D.rankSources and D.rankSources[key] and D.rankSources[key][rank.cap] or nil
end

-- The one your faction can use.
function CP:RankSource(key,rank)
  local side=safe(UnitFactionGroup,"player")
  for _,source in ipairs(self:RankSources(key,rank) or {}) do
    if source.faction=="B" or source.faction==side then return source end
  end
end

local function playerMap()
  return C_Map and safe(C_Map.GetBestMapForUnit,"player") or nil
end
local function playerFaction()
  return safe(UnitFactionGroup,"player") or "B"
end

-- 1414 Kalimdor, 1415 Eastern Kingdoms; nil when the client does not say.
local continents={}
function CP:MapContinent(map)
  if type(map)~="number" then return nil end
  if continents[map]==nil then
    local at,found=map,false
    for _=1,6 do
      if at==1414 or at==1415 then found=at;break end
      local info=C_Map and safe(C_Map.GetMapInfo,at)
      at=type(info)=="table" and info.parentMapID or nil
      if not at or at==0 then break end
    end
    continents[map]=found
  end
  return continents[map] or nil
end

-- A map distance is NOT travel distance. Only compare positions on the SAME
-- UiMapID. Do not invent distances between cities, continents or dungeon floors.
function CP:TrainerChoices(key)
  local rank=self:NextRank(key)
  local required=rank and rank.cap or 300
  local faction=playerFaction()
  local map=playerMap()
  local position
  if map and C_Map then position=safe(C_Map.GetPlayerMapPosition,map,"player") end
  local px,py
  if position and type(position.GetXY)=="function" then
    local ok,x,y=pcall(position.GetXY,position)
    if ok then px,py=x,y end
  end
  local entries={}
  local continent=self:MapContinent(map)
  local nearest,nearDist
  local list=D.trainers
  local sources=self:RankSources(key,rank)
  if sources then
    -- Book vendors, quest givers and world trainers for this rank first; the usual trainers follow.
    list={}
    for _,npc in ipairs(sources) do list[#list+1]=npc end
    for _,npc in ipairs(D.trainers) do list[#list+1]=npc end
  end
  for _,npc in ipairs(list) do
    if npc.profession==key and (npc.faction==faction or npc.faction=="B") then
      local inZone=(npc.map==map)
      local distance
      if inZone and type(px)=="number" and type(py)=="number" then
        local dx,dy=(npc.x-px)*100,(npc.y-py)*100
        distance=math.sqrt(dx*dx+dy*dy)
      end
      local entry={
        npc=npc, canTeach=npc.cap>=required,
        inZone=inZone,distance=distance,
        sameContinent=continent~=nil and self:MapContinent(npc.map)==continent
      }
      entries[#entries+1]=entry
      if distance and (not nearDist or distance<nearDist) then
        nearDist,nearest=distance,npc
      end
    end
  end
  table.sort(entries,function(a,b)
    if a.canTeach~=b.canTeach then return a.canTeach end
    if a.inZone~=b.inZone then return a.inZone end
    if a.canTeach and b.canTeach then
      local aExact=a.npc.cap==required
      local bExact=b.npc.cap==required
      if aExact~=bExact then return aExact end
      if a.sameContinent~=b.sameContinent then return a.sameContinent end
    end
    if a.distance and b.distance and a.distance~=b.distance then
      return a.distance<b.distance
    end
    if a.npc.cap~=b.npc.cap then return a.npc.cap>b.npc.cap end
    return a.npc.name<b.npc.name
  end)
  local recommended
  for _,entry in ipairs(entries) do
    if entry.canTeach then recommended=entry.npc;break end
  end
  return entries,rank,recommended,nearest
end

function CP:FindTrainer(key)
  local entries,rank,recommended=self:TrainerChoices(key)
  return recommended,rank
end

function CP:SetWaypoint(npc)
  if not npc then return self:Say(L("Kein passender Standort hinterlegt.")) end
  local title="CraftPilot: "..npc.name.." ("..npc.zone..")"
  local note=npc.indoor and L(npc.approach and "Die Markierung zeigt den Zugang zur Instanz." or "Achtung: Zielmarkierung ist nur der Instanzeingang.")
  local t=_G.TomTom
  if t and type(t.AddWaypoint)=="function" then
    local ok,uid=pcall(t.AddWaypoint,t,npc.map,npc.x,npc.y,
      {title=title,crazy=true,persistent=false,minimap=true,world=true})
    if ok and uid~=false and uid~=nil then
      -- 1.4.3: TomTom's arrow follows the closest waypoint; point it at this one, even when others are set.
      if type(t.SetCrazyArrow)=="function" then
        local arrival=type(t.profile)=="table" and type(t.profile.arrow)=="table" and t.profile.arrow.arrival or 15
        pcall(t.SetCrazyArrow,t,uid,arrival,title)
      end
      self:Say(L("Wegpunkt: ")..title)
      if note then self:Say(note) end
      return true
    end
  end
  if _G.UiMapPoint and type(UiMapPoint.CreateFromCoordinates)=="function"
     and C_Map and type(C_Map.SetUserWaypoint)=="function" then
    local point=safe(UiMapPoint.CreateFromCoordinates,npc.map,npc.x,npc.y)
    if point then
      local ok=pcall(C_Map.SetUserWaypoint,point)
      if ok then
        if C_SuperTrack then safe(C_SuperTrack.SetSuperTrackedUserWaypoint,true) end
        self:Say(L("Kartenmarkierung: ")..title)
        -- 1.4.3: without TomTom the classic client shows the mark on the map only, no arrow on screen.
        if not self.tomtomHintShown then
          self.tomtomHintShown=true
          self:Say(L("Für einen Richtungspfeil auf dem Bildschirm TomTom installieren – ohne TomTom zeigt WoW Forever die Markierung nur auf der Weltkarte."))
        end
        if note then self:Say(note) end
        return true
      end
    end
  end
  self:Say(string.format(L("%s, %s: %.1f / %.1f (Karte %d). TomTom empfohlen."),
    npc.name,npc.zone,npc.x*100,npc.y*100,npc.map))
  return false
end

function CP:TrainerWaypoint(which)
  local choices,rank,recommended,nearest=self:TrainerChoices(self.db.view)
  local npc = which=="nearest" and nearest or recommended
  if which=="nearest" and not nearest then
    return self:Say(L("Der nächste Lehrer ist kartenübergreifend nicht zuverlässig bestimmbar. Bitte in der Lehrerübersicht selbst auswählen."))
  end
  if rank then
    local p=self.db.professions[self.db.view] or {}
    if (p.skill or 0)<rank.min then self:Say(L("Rang ")..rank.name..L(" ab Skill ")..rank.min..".") end
    local requiredLevel=self:RankCharacterLevel(self.db.view,rank)
    if (safe(UnitLevel,"player") or 0)<requiredLevel then
      self:Say(L("Rang ")..rank.name..L(" benötigt Charakterstufe ")..requiredLevel..".")
    end
  end
  self:SetWaypoint(npc)
end

function CP:ShowShopping()
  local chosen,options=self:SelectedOption(self.db.view)
  if #options==0 then
    return self:Say(L("Kein auswertbares gelerntes Rezept. Berufsfenster öffnen."))
  end
  local best=chosen
  self:Say(L("Rezept: ")..best.name..L(" (1 Herstellung; Preisstand: letzter Auctionator-Scan)"))
  for _,mat in ipairs(best.mats) do
    local required=mat[2]
    local missing=math.max(0,required-self:ItemCount(mat[1]))
    if missing>0 then
      local price=self:Price(mat[1])
      self:Say(string.format("%d x %s%s",missing,self:ItemName(mat[1]),
        price and string.format(L(" (ca. %d Kupfer/Stk.)"),price) or L(" (kein AH-Preis)")))
    end
  end
end


-- Opening a profession is hardware-event restricted. Call only from a user
-- click, never from deferred timers, rendering, login or item update events.
function CP:OwnsProfession(key)
  if not self.db or not D.professions[key] then return false end
  return legacyProfessionSkills()[key]~=nil or nativeOwnedProfession(key)~=nil
end

function CP:VisibleProfessions()
  local owned,others={},{}
  for _,key in ipairs(D.order) do
    local list=self:OwnsProfession(key) and owned or others
    list[#list+1]=key
  end
  if self.db.ui.showAllProfessions or #owned==0 then
    for _,key in ipairs(others) do owned[#owned+1]=key end
  elseif not self:OwnsProfession(self.db.view) then
    -- Keep explicitly selected reference professions reachable without switching
    -- the player's view during refresh or opening a profession automatically.
    owned[#owned+1]=self.db.view
  end
  return owned
end

function CP:OpenOwnedProfession(key)
  if not self:OwnsProfession(key) then return false end
  if type(InCombatLockdown)=="function" and InCombatLockdown() then
    self:Say(L("Berufsfenster kann im Kampf gesperrt sein."))
    return false
  end
  -- C_TradeSkillUI.OpenTradeSkill is protected in WoW Forever (ADDON_ACTION_BLOCKED even from a
  -- click). The profession menu opens the window through secure spell buttons instead.
  self:Say(L("Berufsfenster über das Berufsmenü in CraftPilot oder das Zauberbuch öffnen."))
  return false
end

-- This planner intentionally never promises a complete skill-up route. Recipe
-- quantities are explicit decisions; reagents form an exact gross shopping list
-- for those crafts, while future skill-ups remain uncertain.
local function clampSkill(n)
  n=math.floor(tonumber(n) or 1)
  return math.max(1,math.min(300,n))
end
function CP:PlanFor(key)
  if not self.db or not D.professions[key] then return nil end
  local current=(self.db.professions[key] or {}).skill or 1
  local p=self.db.plans[key]
  if type(p)~="table" then
    p={start=math.max(1,math.min(299,math.floor(current))),target=math.min(300,math.max(2,math.floor(current)+25)),crafts={}}
    self.db.plans[key]=p
  end
  if type(p.crafts)~="table" then p.crafts={} end
  if type(p.autoMode)~="boolean" then p.autoMode=false end
  p.start=clampSkill(p.start)
  -- a range nobody has planned yet starts where you are now; one set by hand moves once your skill has grown since
  if not (p.rangeSet and current<=(tonumber(p.rangeSet) or 0)) and not p.autoRoute and not next(p.crafts) and current>p.start then
    p.start=clampSkill(current)
    if p.target<=p.start then p.target=math.min(300,p.start+25) end
  end
  p.target=clampSkill(p.target)
  if p.start>=p.target then p.target=math.min(300,p.start+1) end
  if p.start>=p.target then p.start=299;p.target=300 end
  return p
end

function CP:SetPlanRange(key,first,last)
  local p=self:PlanFor(key)
  if not p then return false end
  local a,b=clampSkill(first),clampSkill(last)
  if a>=b then return false end
  p.start,p.target=a,b
  p.autoRoute=nil
  p.autoMode=false
  self:InvalidateReservations();self:StampPlan(key)
  p.rangeSet=(self.db.professions[key] or {}).skill or 1
  return true
end

function CP:AddPlanCraft(key,recipeID,quantity)
  local p=self:PlanFor(key)
  local recipe=self.db.recipes[key] and self.db.recipes[key][recipeID]
  local count=math.floor(tonumber(quantity) or 0)
  if not p or not recipe or not recipe.learned
     or type(recipe.mats)~="table" or #recipe.mats==0
     or count<1 or count>999 then return false end
  p.crafts[recipeID]=math.min(9999,(p.crafts[recipeID] or 0)+count)
  p.autoMode=false
  self:InvalidateReservations();self:StampPlan(key)
  return true
end

function CP:ClearPlanCraft(key,recipeID)
  if self.CancelRouteBuild then self:CancelRouteBuild(key) end
  local p=self:PlanFor(key)
  if not p then return end
  if type(recipeID)=="number" then p.crafts[recipeID]=nil
  else p.crafts={};p.preferences=nil;p.materialPreferences=nil end
  p.autoMode=false
  p.autoRoute=nil
  if type(recipeID)~="number" then p.rangeSet=nil end
  self:InvalidateReservations();self:StampPlan(key)
end

function CP:DraftPlanStep(key)
  local p=self:PlanFor(key)
  if not p or (D.professions[key].gathering and not D.professions[key].crafting) then return false end
  local current=(self.db.professions[key] or {}).skill or 0
  if current~=p.start then
    self:Say(L("Schnellvorschlag nur ab aktuellem Skill. Startwert anpassen."))
    return false
  end
  local choice=self:SelectedOption(key)
  if not choice or not choice.chance or choice.chance<=0 then
    self:Say(L("Noch kein auswertbares Rezept. Berufsfenster öffnen."))
    return false
  end
  local rank=(self.db.professions[key] or {}).cap or 0
  local points=math.min(10,p.target-current,math.max(0,rank-current))
  if points<=0 then
    self:Say(L("Erst den nächsten Ausbildungsrang lernen."))
    return false
  end
  local expectedCrafts=math.max(1,math.ceil(points/choice.chance))
  local ok=self:AddPlanCraft(key,choice.id,expectedCrafts)
  if ok then
    self:Say(L("Unverbindlicher erster Schritt: ")..expectedCrafts.."x "..choice.name
      ..L(" (ca. ")..points..L(" Skillpunkte bei heutiger Skillfarbe)."))
  end
  return ok
end

function CP:PlanShopping(key)
  local p=self:PlanFor(key)
  if not p then return nil end
  local aggregate={}
  local steps={}
  local craftCount=0
  local expected=0
  local uncertainSkills=false
  for id,qty in pairs(p.crafts) do
    if type(qty)=="number" and qty>0 then
      local recipe=self.db.recipes[key] and self.db.recipes[key][id]
      if recipe and type(recipe.mats)=="table" then
        steps[#steps+1]={id=id,name=self:RecipeName(key,id,recipe.name),quantity=qty}
        craftCount=craftCount+qty
        local snapshot=(self.db.professions[key] or {}).skill or 0
        local chances={ [0]=1,[1]=.70,[2]=.35,[3]=0 }
        local chance=chances[recipe.difficulty]
        if recipe.snapshotSkill==snapshot and chance then
          expected=expected+qty*chance
        else uncertainSkills=true end
        for _,mat in ipairs(recipe.mats) do
          if type(mat[1])=="number" and type(mat[2])=="number" then
            aggregate[mat[1]]=(aggregate[mat[1]] or 0)+qty*mat[2]
          end
        end
      end
    end
  end
  table.sort(steps,function(a,b) return a.name<b.name end)
  local resolved=self:ResolveManualPlan(key)
  if resolved then aggregate=resolved.requirements end
  local materials={}
  local purchaseCopper=0
  local noPrice=0
  local unknownBank=0
  for id,required in pairs(aggregate) do
    local total,bag,bank,live,known,reserved,mail,alts=self:AvailableForPlan(id,key)
    local missing=math.max(0,required-total)
    local price=self:Price(id)
    local estimate=missing>0 and price and price*missing or nil
    if estimate then purchaseCopper=purchaseCopper+estimate end
    if missing>0 and not price then noPrice=noPrice+1 end
    if self.db.includeBank and not known then unknownBank=unknownBank+1 end
    materials[#materials+1]={
      id=id,name=self:ItemName(id),required=required,bag=bag,bank=bank,mail=mail,altStock=alts,
      reserved=reserved,bankKnown=known,bankLive=live,missing=missing,price=price,
      cost=estimate
    }
  end
  table.sort(materials,function(a,b) return a.name<b.name end)
  return {
    first=p.start,last=p.target,steps=steps,materials=materials,
    crafts=craftCount,purchaseCopper=purchaseCopper,noPrice=noPrice,
    unknownBank=unknownBank,expectedSkillUps=expected,
    uncertainSkills=uncertainSkills,chainUnresolved=resolved==nil
  }
end

function CP:PrintPlanShopping(key)
  local plan=self:PlanFor(key)
  if plan and plan.autoMode and self:PrintRouteShopping(key) then return end
  local result=self:PlanShopping(key)
  if not result then return end
  self:Say((L("Einkaufsliste %s, Skill %d–%d: %d geplante Herstellungen"))
    :format(D.professions[key].name,result.first,result.last,result.crafts))
  if #result.steps==0 then return self:Say(L("Noch keine Rezepte im Plan. Im Planer hinzufügen.")) end
  for _,mat in ipairs(result.materials) do
    if mat.missing>0 then
      local total=mat.cost and (math.floor(mat.cost/10000).."g "..math.floor(mat.cost%10000/100).."s") or L("Preis fehlt")
      self:Say(mat.missing.."x "..mat.name..L(" (ca. ")..total..")")
    end
  end
  self:Say(L("Achtung: Liste deckt nur ausdrücklich ausgewählte Rezepte ab. Kein garantierter Skillweg."))
end

function CP:ChangeView(key,openNative)
  if not D.professions[key] then return end
  self.db.view=key
  if self.db.ui.tab=="settings" or self.db.ui.tab=="help" then self.db.ui.tab="now" end
  self:Refresh(false)
end

function CP:Refresh(capture)
  if not self.db then return end
  self:InvalidateReservations()
  self:RefreshProfessionSkills()
  if capture and self:CaptureProfession() then
    self.pathCache=nil
    local key=self.db.lastCapture and self.db.lastCapture.key
    if key and self.SnapshotCooldowns then self:SnapshotCooldowns(key) end
    if self.SnapshotCharacterBags then self:SnapshotCharacterBags() end
    if self.CheckLearnTour then self:CheckLearnTour() end
  end
  -- 1.4.4: a closed window is not redrawn (it made a lot of garbage on every spell or skill change); it is
  -- redrawn when it opens again (UI.lua, OnShow).
  if self.Render then
    if self.frame and type(self.frame.IsShown)=="function" and not self.frame:IsShown() then self.renderStale=true
    else self:Render() end
  end
  if self.UpdateCompanion then self:UpdateCompanion() end
  self:FollowPlansSoon()
  self:RefreshCostWindow()
  if self.RefreshPersonalShopping then self:RefreshPersonalShopping() end
end

local aliases={
  ingi="engineering", engineering="engineering",
  bergbau="mining", mining="mining",
  schmied="blacksmithing", blacksmithing="blacksmithing",
  vz="enchanting", verzauberung="enchanting", enchanting="enchanting",
  schneider="tailoring", tailoring="tailoring",
  leder="leatherworking", leatherworking="leatherworking",
  kraeuter="herbalism", ["kräuter"]="herbalism", kraut="herbalism", herbalism="herbalism",
  alchemie="alchemy", alchemy="alchemy",
  kuerschner="skinning", ["kürschner"]="skinning", skinning="skinning",
  kochen="cooking", cooking="cooking", erstehilfe="firstaid", firstaid="firstaid",
  angeln="fishing", fishing="fishing",
}
local function command(input)
  if not CP.db then return end
  local text=(input or ""):match("^%s*(.-)%s*$"):lower()
  if text=="" or text=="show" then
    if CP.ToggleWindow then CP:ToggleWindow() end
  elseif aliases[text] then
    CP:ChangeView(aliases[text])
    if CP.frame then CP.frame:Show() end
  elseif text=="refresh" then
    CP:Refresh(true); CP:Say(L("Aktualisiert."))
  elseif text=="trainer" then CP:TrainerWaypoint()
  elseif text=="naechster" or text=="nächster" then CP:TrainerWaypoint("nearest")
  elseif text=="lehrer" or text=="lehrerlist" then
    if CP.OpenTab then CP:OpenTab("trainers") end
  elseif text=="etappen" or text=="stages" then
    if CP.OpenTab then CP:OpenTab("stages") end
  elseif text=="plan" or text=="einkaufsliste" then
    if CP.OpenPlan then CP:OpenPlan() end
  elseif text=="einkauf" or text=="shop" then
    CP:PrintPlanShopping(CP.db.view)
  elseif text=="autoplan" then
    local ok,result=CP:BuildRouteForCurrentPlan(CP.db.view)
    if ok then
      CP:Say(L("Vorschlag erstellt: ")..#result.steps..L(" Schritte, bis Skill ")..result.reached..".")
      CP:Refresh(false)
    else CP:Say(result or L("Kein geeigneter Rezeptkatalog.")) end
  elseif text=="autoopen on" or text=="autoopen off" then
    CP.db.ui.autoOpen=text=="autoopen on"
    CP:Say(L("Berufsfenster automatisch öffnen: ")..(CP.db.ui.autoOpen and L("AN") or L("AUS")))
  elseif text=="discord" then
    if CP.OpenDiscordLink then CP:OpenDiscordLink() end
  elseif text:match("^item") or text:match("^gegenstand") then
    -- /cpp item <name or link>: opens the item database with that search or item.
    local rest=(input or ""):match("^%s*%S+%s*(.-)%s*$") or ""
    local id=tonumber(rest:match("item:(%d+)") or rest:match("^(%d+)$") or "")
    CP.db.ui.itemPage="search"
    if id then CP:OpenItemInDB(id) else CP.db.ui.itemQuery=rest;CP.db.ui.itemSelected=nil;CP:OpenTab("items") end
  elseif text=="speicher" or text=="memory" then
    CP:StartMemoryWatch(60)
  elseif text=="hilfe" or text=="help" then
    if CP.OpenTab then CP:OpenTab("help") end
  elseif text=="resetpos" then
    if CP.ResetWindowPosition then CP:ResetWindowPosition() end
  elseif text=="skin dark" or text=="skin classic" then
    CP.db.ui.skin=text:sub(6)
    if CP.ApplyTheme then CP:ApplyTheme() end
    CP:Refresh(false)
    CP:Say(L("Darstellung: ")..CP.db.ui.skin)
  elseif text=="liste" or text=="list" then CP:ShowShopping()
  elseif text=="mode cash" or text=="mode value" then
    CP.db.mode=text:sub(6);CP:Refresh(false)
  elseif text=="bank on" or text=="bank off" then
    CP.db.includeBank=text=="bank on";CP:Refresh(false)
  elseif text=="sort cost" or text=="sort chance" or text=="sort missing" or text=="sort name" then
    CP.db.ui.recipeSort=text:sub(6);CP:Refresh(false)
  else
    CP:Say(L("Hilfe im Addon: /cpp hilfe. Direkt: /cpp plan | lehrer | trainer | naechster | refresh | resetpos | discord | skin dark|classic."))
  end
end

local events=CreateFrame("Frame")
local names={"PLAYER_LOGIN","TRADE_SKILL_SHOW","TRADE_SKILL_LIST_UPDATE",
  "TRADE_SKILL_DATA_SOURCE_CHANGED","NEW_RECIPE_LEARNED","BAG_UPDATE_DELAYED","PLAYER_LEVEL_UP",
  "BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED","UNIT_SPELLCAST_SUCCEEDED","AUCTION_HOUSE_CLOSED","SKILL_LINES_CHANGED","SPELLS_CHANGED","GET_ITEM_INFO_RECEIVED"}
for _,name in ipairs(names) do pcall(events.RegisterEvent,events,name) end
local function schedule(capture)
  pendingCapture=pendingCapture or capture
  if pending then return end
  pending=true
  local function run()
    pending=false
    local requested=pendingCapture
    pendingCapture=false
    if CP.db then CP:Refresh(requested) end
  end
  if C_Timer and type(C_Timer.After)=="function" then
    C_Timer.After(0.3,run)
  else
    run()
  end
end
CP.SlashCommand=command
events:SetScript("OnEvent",function(_,event,...)
  if event=="TRADE_SKILL_SHOW" then CP.capturedProfession=nil end
  if event=="NEW_RECIPE_LEARNED" then CP.wishIndex=nil;CP.wishItems=nil;CP.tooltipCache=nil end
  local watch=CP.memoryWatch
  if watch then watch.events[event]=(watch.events[event] or 0)+1 end
  if event=="PLAYER_LOGIN" then
    CP:Initialize()
    -- /cpp and /craftpilotpro: another addon also calls itself CraftPilot and takes /cpp and /craftpilot.
    SLASH_CRAFTPILOTPRO1="/cpp"
    SLASH_CRAFTPILOTPRO2="/craftpilotpro"
    SlashCmdList.CRAFTPILOTPRO=command
  elseif event=="GET_ITEM_INFO_RECEIVED" then
    local item,success=...
    if CP.marketRequested and CP.marketRequested[item]==true then
      CP.marketRequested[item]="done"
      if success and CP.db and ((CP.frame and CP.frame:IsShown()) or (CP.personalShoppingWindow and CP.personalShoppingWindow:IsShown()) or (CP.costWindow and CP.costWindow:IsShown())) then schedule(false) end
    end
  elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
    if CP.db and CP:RecordPlannedCraft(...) then schedule(true) end
    -- any recipe, planned or not: it used materials and may have brought a skill point
    local unit,_,spell=...
    if CP.db and unit=="player" and type(spell)=="number" then
      for _,recipes in pairs(CP.db.recipes) do if recipes[spell] then CP:FollowPlansSoon();break end end
    end
  elseif event=="BANKFRAME_OPENED" then
    CP.bankIsOpen=true
    CP:SnapshotBankMaterials()
    if CP.db then CP:Refresh(false) end
  elseif event=="BANKFRAME_CLOSED" then
    CP.bankIsOpen=false
    if CP.db then CP:Refresh(false) end
  elseif event=="PLAYERBANKSLOTS_CHANGED" then
    if CP.bankIsOpen then CP:SnapshotBankMaterials() end
    if CP.db then CP:Refresh(false) end
  elseif CP.db and event=="BAG_UPDATE_DELAYED" and not (CP.frame and CP.frame:IsShown()) then
    -- nothing to redraw, but the helpers at the merchant and the bank ask for fresh numbers
    CP:InvalidateReservations()
    if CP.companion and CP.companion:IsShown() then CP:FollowPlansSoon() end
    if (CP.personalShoppingWindow and CP.personalShoppingWindow:IsShown()) or (CP.costWindow and CP.costWindow:IsShown()) then schedule(false) end
  elseif CP.db and (event~="BAG_UPDATE_DELAYED" or (CP.frame and CP.frame:IsShown()) or (CP.personalShoppingWindow and CP.personalShoppingWindow:IsShown()) or (CP.costWindow and CP.costWindow:IsShown())) then
    schedule(event=="TRADE_SKILL_SHOW" or event=="TRADE_SKILL_LIST_UPDATE"
      or event=="TRADE_SKILL_DATA_SOURCE_CHANGED" or event=="NEW_RECIPE_LEARNED")
  end
end)
