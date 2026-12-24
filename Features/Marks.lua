-- Marks on reserved items in any bag or bank view, a rescue when one is sold anyway and a warning at the
-- auction house. WoW gives addons no way to lock an item against selling, so CraftPilot marks and warns.
--
-- Bag views differ between addons (default bags, EllesmereUI, Baganator, Bagnon, AdiBags, ...). Instead of
-- supporting each one, item buttons are found by what they expose: a bag and slot (GetBagID/GetID, bagID/slotID,
-- bag/slot, GetSlotAndBagID) or an item (GetItemID, itemID, GetItemLink, itemLink, link). Anything shown as a
-- normal item button therefore gets the mark.
local _,CP=...
local L=CP.L

local function safe(fn,...)
  if type(fn)~="function" then return nil end
  local ok,a,b,c,d=pcall(fn,...)
  if ok then return a,b,c,d end
end
local function clock() return type(GetTime)=="function" and GetTime() or 0 end
-- Newer clients hand some values to addons as "secret": comparing them raises an error. Never touch those.
local function secret(v) return type(issecretvalue)=="function" and issecretvalue(v)==true end
local function plain(v) if v~=nil and not secret(v) then return v end end
local DOT="Interface\\CharacterFrame\\TempPortraitAlphaMask"
local COLORS={keep={.98,.76,.22},plan={.40,.68,1}}

-- Reserved items: kept for a later step (gold) or needed by a plan now (blue).
function CP:ReservedItems()
  local cache=self.reservedCache
  -- 1.4.3: valid until bags or plans change (InvalidateReservations, BAG_UPDATE_DELAYED), at most a minute; it was
  -- rebuilt every 2 seconds for the bag marks, around the clock.
  if cache and clock()-cache.at<60 then return cache.items end
  local items={}
  for _,owner in ipairs(self.db and self:PlanOwners() or {}) do
    -- What one plan needs now and keeps for later is the same stock; different plans add up.
    local mine={}
    for id,n in pairs((self:PlanRequirements(owner))) do if n>0 then mine[id]={kind="plan",need=n} end end
    -- Kept for a later step: marked even when there is enough, so it is not sold by mistake.
    for _,e in ipairs(self.KeepList and self.db.plans[owner] and self:KeepList(owner) or {}) do
      mine[e.item]={kind="keep",need=math.max(e.need,mine[e.item] and mine[e.item].need or 0),use=e.uses[1]}
    end
    for id,m in pairs(mine) do
      local r=items[id]
      if not r then m.raid=owner=="raid" or nil;items[id]=m
      else
        r.need=r.need+m.need;r.raid=nil
        if m.kind=="keep" and r.kind~="keep" then r.kind,r.use="keep",m.use end
      end
    end
  end
  self.reservedCache={at=clock(),items=items}
  return items
end

local function call(b,name)
  local fn=b[name]
  if type(fn)=="function" then
    local a,c=safe(fn,b)
    return plain(a),plain(c)
  end
end
-- The item a button shows, from whatever the bag addon exposes; nil for anything else.
function CP:ButtonItem(b)
  if type(b)~="table" then return nil end
  local bag,slot
  if type(rawget(b,"GetSlotAndBagID") or b.GetSlotAndBagID)=="function" then slot,bag=call(b,"GetSlotAndBagID") end
  if bag==nil and type(b.GetBagID)=="function" then bag=call(b,"GetBagID");slot=call(b,"GetID") end
  if bag==nil then
    bag=plain(rawget(b,"bagID") or rawget(b,"bag") or rawget(b,"bagId"))
    slot=plain(rawget(b,"slotID") or rawget(b,"slot") or rawget(b,"slotId"))
  end
  if type(bag)=="number" and type(slot)=="number" and slot>0 then
    local id
    if C_Container and type(C_Container.GetContainerItemID)=="function" then id=safe(C_Container.GetContainerItemID,bag,slot)
    elseif type(GetContainerItemID)=="function" then id=safe(GetContainerItemID,bag,slot) end
    id=plain(id)
    if type(id)=="number" then return id end
  end
  local id=plain(rawget(b,"itemID") or rawget(b,"itemId"))
  if type(id)~="number" and type(b.GetItemID)=="function" then id=call(b,"GetItemID") end
  if type(id)=="number" then return id end
  local link=plain(rawget(b,"itemLink") or rawget(b,"link"))
  if type(link)~="string" and type(b.GetItemLink)=="function" then link=call(b,"GetItemLink") end
  if type(link)=="string" then return tonumber(link:match("item:(%d+)")) end
  return nil
end

-- Only what an item button offers is read: no sizes or positions of foreign frames (those can be secret).
-- CraftPilot's own rows (material lists, cards) show items too, but already say what they are for.
-- 1.4.4: no closures here. This runs over every frame of the UI (tens of thousands); a new function per frame and
-- two per parent made several MB of garbage on each scan.
local function frameName(node) return node:GetName() end
local function frameParent(node) return node:GetParent() end
local function isButton(f) return f:IsObjectType("Button") end
local function ownFrame(f)
  local node=f
  for _=1,25 do
    if type(node)~="table" then return false end
    local ok,name=pcall(frameName,node)
    if ok and type(name)=="string" and not secret(name) and name:sub(1,13)=="CraftPilotPro" then return true end
    local okParent,parent=pcall(frameParent,node)
    if not okParent or parent==nil or parent==node then return false end
    node=parent
  end
  return false
end
local function offersItem(f)
  return type(f.GetBagID)=="function" or type(f.GetSlotAndBagID)=="function" or rawget(f,"bagID")~=nil or rawget(f,"bag")~=nil
    or type(f.GetItemID)=="function" or rawget(f,"itemID")~=nil or rawget(f,"itemLink")~=nil
end
local function looksLikeItemButton(f)
  if type(f)~="table" then return false end
  -- Cheap field checks first; only real candidates are asked for their type and walked up to the top.
  local okOffers,offers=pcall(offersItem,f)
  if not okOffers or not offers then return false end
  local ok,button=pcall(isButton,f)
  if not ok or button~=true then return false end
  return not ownFrame(f)
end

local buttons=setmetatable({},{__mode="k"})
local lastScan=0
-- Collect item buttons once in a while; bag addons create theirs lazily.
function CP:FindItemButtons(force)
  if not force and clock()-lastScan<30 then return buttons end
  lastScan=clock()
  if type(EnumerateFrames)~="function" then return buttons end
  local f=EnumerateFrames()
  local guard=0
  while f and guard<100000 do
    guard=guard+1
    if not buttons[f] and looksLikeItemButton(f) then buttons[f]=true end
    f=EnumerateFrames(f)
  end
  return buttons
end

-- Marks live in CraftPilot's own table, never as a field on another addon's or Blizzard's button.
local marks=setmetatable({},{__mode="k"})
CP.itemMarks=marks
local function mark(b,kind)
  local m=marks[b]
  if not kind then if m then m:Hide() end;return end
  if not m then
    local holder=CreateFrame("Frame",nil,b)
    holder:SetAllPoints(b)
    if type(holder.SetFrameLevel)=="function" and type(b.GetFrameLevel)=="function" then holder:SetFrameLevel((b:GetFrameLevel() or 1)+5) end
    m=holder:CreateTexture(nil,"OVERLAY")
    m:SetSize(10,10);m:SetPoint("TOPLEFT",holder,"TOPLEFT",2,-2)
    m:SetTexture(DOT)
    m.holder=holder
    marks[b]=m
  end
  local c=COLORS[kind]
  m:SetVertexColor(c[1],c[2],c[3],1)
  m.holder:Show();m:Show()
end

function CP:UpdateItemMarks(force)
  if not self.db or self.db.ui.itemMarks==false then
    for b in pairs(buttons) do mark(b,nil) end
    return
  end
  if type(InCombatLockdown)=="function" and InCombatLockdown() then return end
  local reserved=self:ReservedItems()
  for b in pairs(self:FindItemButtons(force)) do
    local visible=true
    if type(b.IsVisible)=="function" then visible=plain(safe(b.IsVisible,b)) end
    if visible then
      local item=self:ButtonItem(b)
      local r=item and reserved[item]
      mark(b,r and r.kind or nil)
    end
  end
end

-- Finished goods a goal asks for: the raid stock and projects reserve only what is already there, so their need shrinks
-- with every piece that leaves. The goal itself does not.
function CP:FinishedGoal(item)
  local n=0
  local raid=self.RaidStock and self:RaidStock()[item]
  if type(raid)=="table" then n=tonumber(raid.count) or 0 end
  for _,project in ipairs(type(self.db.projects)=="table" and self.db.projects or {}) do
    for _,step in ipairs(project.steps or {}) do if step.type=="item" and step.item==item then n=n+(tonumber(step.count) or 0) end end
  end
  return n
end
-- A plan only misses an item when less than it needs stays behind (bags and bank).
function CP:ReservedShort(item,leaving)
  local r=self:ReservedItems()[item]
  local goal=self:FinishedGoal(item)
  if not r and goal==0 then return false end
  return self:RawItemCount(item,true)-(leaving or 0)<math.max(r and r.need or 0,goal,1)
end

-- Rescue: reserved items sold at a vendor are offered for buyback right away. Bags also get emptier by crafting,
-- eating or using something while the vendor window is open; only what shows up in the buyback list was sold.
local function buybackCounts()
  local counts={}
  for i=1,tonumber((plain(safe(GetNumBuybackItems)))) or 0 do
    local link=plain(safe(GetBuybackItemLink,i))
    local item=type(link)=="string" and tonumber(link:match("item:(%d+)"))
    if item then
      local _,_,_,quantity=safe(GetBuybackItemInfo,i)
      counts[item]=(counts[item] or 0)+math.max(1,tonumber((plain(quantity))) or 1)
    end
  end
  return counts
end
local function bagCounts(self)
  local counts={}
  for id in pairs(self:ReservedItems()) do counts[id]=self:RawItemCount(id,false) end
  for id in pairs(self.merchantCounts or {}) do counts[id]=counts[id] or self:RawItemCount(id,false) end -- the last one sold
  return counts
end

function CP:CheckSoldReserved()
  local before=self.merchantCounts
  if not before or not self.db then return end
  local reserved=self.merchantReserved or {}
  for id,r in pairs(self:ReservedItems()) do reserved[id]=r end
  local now,back=bagCounts(self),buybackCounts()
  local backBefore=self.merchantBuyback or {}
  local sold={}
  for id,n in pairs(before) do
    local count=math.min(n-(now[id] or n),(back[id] or 0)-(backBefore[id] or 0))
    if reserved[id] and count>0 and self:ReservedShort(id) then sold[#sold+1]={id=id,count=count,r=reserved[id]} end
  end
  table.sort(sold,function(a,b) return a.id<b.id end)
  self.merchantCounts,self.merchantBuyback=now,back
  if #sold==0 or self.db.ui.itemMarks==false then return end
  local s=sold[1]
  local use=s.r.raid and (" · "..L("für deinen Raid-Vorrat")) or s.r.use and string.format(L(" · gebraucht für %s ab Skill %d"),s.r.use.name,s.r.use.at) or L(" · für deinen Plan")
  local text=string.format(L("Achtung: %d× %s verkauft"),s.count,self:ItemName(s.id))..use
  if self.CompanionNotice then self:CompanionNotice(text) else self:Say(text) end
  self:ShowBuybackHelper(s.id,text)
end

function CP:BuybackIndex(item)
  local n=safe(GetNumBuybackItems) or 0
  for i=n,1,-1 do
    local link=safe(GetBuybackItemLink,i)
    if type(link)=="string" and tonumber(link:match("item:(%d+)"))==item then return i end
  end
end

function CP:ShowBuybackHelper(item,text)
  local f=self.BuybackHelper
  if not f then
    f=CreateFrame("Frame","CraftPilotProBuybackHelper",UIParent,"BackdropTemplate")
    f:SetSize(300,96);f:SetFrameStrata("DIALOG");f:SetClampedToScreen(true)
    if type(f.SetBackdrop)=="function" then
      f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
      f:SetBackdropColor(.10,.05,.05,.97);f:SetBackdropBorderColor(.93,.42,.36,1)
    end
    f.text=f:CreateFontString(nil,"OVERLAY","GameFontHighlight");f.text:SetPoint("TOPLEFT",f,"TOPLEFT",10,-10);f.text:SetWidth(280);f.text:SetJustifyH("LEFT")
    f.buy=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");f.buy:SetSize(160,24);f.buy:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",10,10)
    f.buy:SetText(L("Zurückkaufen"))
    f.close=CreateFrame("Button",nil,f,"UIPanelButtonTemplate");f.close:SetSize(100,24);f.close:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-10,10)
    f.close:SetText(L("Schließen"));f.close:SetScript("OnClick",function() f:Hide() end)
    self.BuybackHelper=f
  end
  f:ClearAllPoints()
  local host=_G.MerchantFrame
  if type(host)=="table" and type(host.IsShown)=="function" and host:IsShown() then f:SetPoint("TOPLEFT",host,"BOTTOMLEFT",0,-8)
  else f:SetPoint("CENTER",UIParent,"CENTER",0,150) end
  f.text:SetText(text)
  f.buy:SetScript("OnClick",function()
    local i=CP:BuybackIndex(item)
    if i and type(BuybackItem)=="function" then safe(BuybackItem,i);f:Hide()
    else CP:Say(L("Nicht mehr im Rückkauf des Händlers.")) end
  end)
  f.buy:SetShown(self:BuybackIndex(item)~=nil)
  f:Show()
end

-- Auction house: an item picked up or put into the sell slot that a plan still needs gets a clear warning.
function CP:CheckAuctionPick(bag,slot)
  if not self.db or not (self.AuctionHouseOpen and self:AuctionHouseOpen()) or type(bag)~="number" or type(slot)~="number" then return end
  local locked,stack
  if C_Container and type(C_Container.GetContainerItemInfo)=="function" then
    local info=safe(C_Container.GetContainerItemInfo,bag,slot)
    locked=type(info)=="table" and info.isLocked
    stack=type(info)=="table" and tonumber((plain(info.stackCount))) or nil
  end
  if not locked then return end
  if self.db.ui.itemMarks==false then return end
  local item=self:ButtonItem({bagID=bag,slotID=slot})
  local r=item and self:ReservedItems()[item]
  if not r or not self:ReservedShort(item,stack) then return end
  local use=r.raid and L("für deinen Raid-Vorrat") or r.use and string.format(L("für %s ab Skill %d"),r.use.name,r.use.at) or L("für deinen Plan")
  local text=string.format(L("Nicht einstellen: %s wird %s gebraucht."),self:ItemName(item),use)
  if _G.UIErrorsFrame and type(UIErrorsFrame.AddMessage)=="function" then UIErrorsFrame:AddMessage(text,1,.3,.3) end
  self:Say(text)
end

-- Events ------------------------------------------------------------------------------------------------------------
local frame=CreateFrame("Frame")
for _,event in ipairs({"PLAYER_LOGIN","BAG_UPDATE_DELAYED","BANKFRAME_OPENED","PLAYERBANKSLOTS_CHANGED","MERCHANT_SHOW","MERCHANT_CLOSED","MERCHANT_UPDATE","ITEM_LOCK_CHANGED"}) do
  pcall(frame.RegisterEvent,frame,event)
end
local pending=false
local function soon(force)
  if pending then return end
  pending=true
  local function run() pending=false;CP:UpdateItemMarks(force) end
  if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(.2,run) else run() end
end
CP.ScheduleItemMarks=soon
-- The bags and the buyback list arrive one after the other: compare once both had a moment.
local checking=false
local function checkSales()
  if checking or not CP.merchantCounts then return end
  checking=true
  local function run() checking=false;CP:CheckSoldReserved() end
  if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(.4,run) else run() end
end
frame:SetScript("OnEvent",function(_,event,a,b)
  if not CP.db then return end
  if event=="PLAYER_LOGIN" then
    -- Bag windows open through many paths; refresh the marks whenever a bag view may have changed.
    for _,name in ipairs({"ToggleAllBags","OpenAllBags","ToggleBackpack","ToggleBag","OpenBag"}) do
      if type(_G[name])=="function" and type(hooksecurefunc)=="function" then pcall(hooksecurefunc,name,function() soon(true) end) end
    end
    if C_Timer and type(C_Timer.NewTicker)=="function" then C_Timer.NewTicker(1.5,function() CP:UpdateItemMarks(false) end) end
  elseif event=="MERCHANT_SHOW" then
    CP.merchantCounts=nil
    CP.merchantCounts,CP.merchantBuyback,CP.merchantReserved=bagCounts(CP),buybackCounts(),{}
    for id,r in pairs(CP:ReservedItems()) do CP.merchantReserved[id]=r end
  elseif event=="MERCHANT_UPDATE" then
    checkSales()
  elseif event=="MERCHANT_CLOSED" then
    CP.merchantCounts,CP.merchantBuyback,CP.merchantReserved=nil,nil,nil
  elseif event=="BAG_UPDATE_DELAYED" then
    CP:InvalidateReservations()
    checkSales()
    soon(false)
  elseif event=="ITEM_LOCK_CHANGED" then
    CP:CheckAuctionPick(a,b)
  else
    soon(true)
  end
end)
