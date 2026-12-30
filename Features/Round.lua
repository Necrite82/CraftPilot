-- Shopping round at the auction house: the missing materials one by one, each with the price limit, and the
-- bought amount. Purchases arrive by mail, so they count when the auction house confirms them, and from the bags
-- as well (vendors, trades, mail fetched in between). Auctionator searches; buying stays with the player.
local _,CP=...
local L=CP.L

function CP:ShoppingRoundItems()
  local out={}
  -- the same items as the basket: every shown source, the personal list too, without what was taken off
  for id,n in pairs(self:BasketMissing()) do out[#out+1]={id=id,need=n,name=self:ItemName(id)} end
  table.sort(out,function(a,b) return a.name<b.name end)
  return out
end

-- Bags, bank and own mailbox together: fetching a letter or going to the bank buys nothing.
function CP:OwnStock(item)
  return self:RawItemCount(item,false)+(self:BankCount(item))+(self:OwnMail(item))
end
function CP:RoundRemaining(e)
  return math.max(0,e.need-(e.bought or 0)-math.max(0,self:OwnStock(e.id)-e.start))
end

function CP:StartShoppingRound()
  local items=self:ShoppingRoundItems()
  if #items==0 then self:Say(L("Der Korb ist leer"));return false end
  for _,e in ipairs(items) do e.start=self:OwnStock(e.id) end
  self.shopRound,self.roundHidden={items=items,index=1},nil
  self:SearchRoundItem()
  self:ShowRoundPanel()
  return true
end

function CP:SearchRoundItem()
  local round=self.shopRound;if not round then return false end
  local e=round.items[round.index];if not e then return false end
  return self:SearchItems({{id=e.id,quantity=self:RoundRemaining(e)}},L("Einkaufsrunde"),string.format(L("Auctionator sucht %s."),e.name))
end

function CP:AdvanceRound(step)
  local round=self.shopRound;if not round then return end
  round.index=round.index+(step or 1)
  -- Skip what is already bought.
  while (step or 1)>0 and round.items[round.index] and self:RoundRemaining(round.items[round.index])==0 do round.index=round.index+1 end
  if round.index>#round.items then
    self.shopRound=nil
    self:Say(L("Einkaufsrunde fertig."))
  elseif round.index<1 then round.index=1 end
  if self.shopRound then self:SearchRoundItem() end
  self:ShowRoundPanel()
end

-- A commodity purchase: the quantity is known when it is confirmed, the result comes as an event.
function CP:RoundPurchase(item,quantity,inMail)
  local round=self.shopRound;if not round or type(item)~="number" or type(quantity)~="number" then return end
  for _,e in ipairs(round.items) do
    -- with a known mailbox the purchase is already counted there
    if e.id==item and not inMail then e.bought=(e.bought or 0)+quantity end
  end
  self:CheckRound()
end

-- After a purchase: a finished item moves the round on by itself.
function CP:CheckRound()
  local round=self.shopRound;if not round or self.roundHidden then return end
  local e=round.items[round.index]
  if e and self:RoundRemaining(e)==0 then
    self:Say(string.format(L("%s erledigt."),e.name))
    self:AdvanceRound(1)
  else self:ShowRoundPanel() end
end

local function button(parent,w,caption,fn)
  local b=CP:PanelButton(parent);b:SetSize(w,22);b:SetText(caption);b:SetScript("OnClick",fn)
  return b
end

function CP:ShowRoundPanel()
  if not self.db or not (self.AuctionHouseOpen and self:AuctionHouseOpen()) then if self.RoundPanel then self.RoundPanel:Hide() end;return end
  local f=self.RoundPanel
  if not f then
    f=CreateFrame("Frame","CraftPilotProRoundPanel",UIParent,"BackdropTemplate")
    f:SetSize(290,120);f:SetFrameStrata("HIGH");f:SetClampedToScreen(true)
    if type(f.SetBackdrop)=="function" then
      f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
      f:SetBackdropColor(CP:Warm(.07,.08,.10,.96));CP:StyleWindow(f,.88,.69,.31,.8)
    end
    f.title=f:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormal"));f.title:SetPoint("TOPLEFT",f,"TOPLEFT",10,-8);f.title:SetWidth(250);f.title:SetJustifyH("LEFT")
    f.item=f:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlight"));f.item:SetPoint("TOPLEFT",f,"TOPLEFT",10,-30);f.item:SetWidth(270);f.item:SetJustifyH("LEFT")
    f.info=f:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlightSmall"));f.info:SetPoint("TOPLEFT",f,"TOPLEFT",10,-50);f.info:SetWidth(270);f.info:SetJustifyH("LEFT")
    f.close=CP:StyleClose(CreateFrame("Button",nil,f,"UIPanelCloseButton"),-5);f.close:SetPoint("TOPRIGHT",f,"TOPRIGHT",2,2)
    -- stays away until the auction house is opened again or a new round starts
    f.close:SetScript("OnClick",function() CP.roundHidden=true;f:Hide() end)
    f.start=button(f,270,L("Einkaufsrunde starten"),function() CP:StartShoppingRound() end)
    f.search=button(f,86,L("Suchen"),function() CP:SearchRoundItem() end)
    f.back=button(f,86,L("Zurück"),function() CP:AdvanceRound(-1) end)
    f.next=button(f,86,L("Weiter"),function() CP:AdvanceRound(1) end)
    f.stop=button(f,270,L("Runde beenden"),function() CP.shopRound=nil;CP:ShowRoundPanel() end)
    self.RoundPanel=f
  end
  f:ClearAllPoints()
  local host=_G.AuctionHouseFrame or _G.AuctionFrame
  if type(host)=="table" and type(host.IsShown)=="function" and host:IsShown() then f:SetPoint("TOPLEFT",host,"TOPRIGHT",8,0)
  else f:SetPoint("CENTER",UIParent,"CENTER",300,100) end
  local round=self.shopRound
  for _,b in ipairs({f.start,f.search,f.back,f.next,f.stop}) do b:Hide() end
  if not round then
    local items=self:ShoppingRoundItems()
    if #items==0 then f:Hide();return end
    f.title:SetText(L("CraftPilot · Einkaufsrunde"))
    f.item:SetText(string.format(L("%d Gegenstände stehen in deinem Korb"),#items))
    local names={};for i,e in ipairs(items) do if i<=3 then names[#names+1]=e.need.."× "..e.name end end
    f.info:SetText(table.concat(names,", ")..(#items>3 and " …" or ""))
    f.start:ClearAllPoints();f.start:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",10,10);f.start:Show()
    f:SetHeight(110);f:Show()
    return
  end
  local e=round.items[round.index]
  f.title:SetText(string.format(L("Einkaufsrunde %d/%d"),round.index,#round.items))
  local left=self:RoundRemaining(e)
  f.item:SetText(string.format(L("Noch %d× %s"),left,e.name))
  local info={}
  local price=self:PriceDetails(e.id).price
  if price then info[#info+1]=L("AH zuletzt: ")..self:FormatCostMoney(price) end
  local limit=self.PriceLimit and self:PriceLimit(self.db.view,e.id)
  if limit then info[#info+1]="|cff8fd6a6"..L("lohnt sich bis ")..self:FormatCostMoney(limit.price).."|r" end
  f.info:SetText(#info>0 and table.concat(info,"  ·  ") or L("Kein Preis bekannt"))
  f.search:ClearAllPoints();f.search:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",10,38);f.search:Show()
  f.back:ClearAllPoints();f.back:SetPoint("LEFT",f.search,"RIGHT",6,0);f.back:Show()
  f.next:ClearAllPoints();f.next:SetPoint("LEFT",f.back,"RIGHT",6,0);f.next:Show()
  f.stop:ClearAllPoints();f.stop:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",10,10);f.stop:Show()
  f:SetHeight(136);f:Show()
end

local frame=CreateFrame("Frame")
for _,event in ipairs({"AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","BAG_UPDATE_DELAYED","COMMODITY_PURCHASE_SUCCEEDED","COMMODITY_PURCHASE_FAILED"}) do pcall(frame.RegisterEvent,frame,event) end
frame:SetScript("OnEvent",function(_,event)
  if not CP.db then return end
  if event=="COMMODITY_PURCHASE_SUCCEEDED" or event=="COMMODITY_PURCHASE_FAILED" then
    local order=CP.commodityOrder;CP.commodityOrder=nil
    if order and event=="COMMODITY_PURCHASE_SUCCEEDED" then
      local me=CP:CurrentCharacter()
      if me then CP:AddMail(me,order.item,order.quantity) end
      CP:RoundPurchase(order.item,order.quantity,me~=nil)
    end
  elseif event=="AUCTION_HOUSE_SHOW" then
    CP.roundHidden=nil
    if not CP.commodityHooked and type(hooksecurefunc)=="function" and C_AuctionHouse and C_AuctionHouse.ConfirmCommoditiesPurchase then
      CP.commodityHooked=true
      hooksecurefunc(C_AuctionHouse,"ConfirmCommoditiesPurchase",function(item,quantity) CP.commodityOrder={item=item,quantity=quantity} end)
    end
    if C_Timer and C_Timer.After then C_Timer.After(.3,function() CP:ShowRoundPanel() end) else CP:ShowRoundPanel() end
  elseif event=="AUCTION_HOUSE_CLOSED" then
    if CP.RoundPanel then CP.RoundPanel:Hide() end
  elseif CP.shopRound then
    CP:CheckRound()
  end
end)
