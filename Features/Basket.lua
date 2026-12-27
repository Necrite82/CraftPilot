-- One basket for everything to buy: profession plans, projects, raid stock, camping and the personal list.
-- Each plan counts only what is left after its share of the stock (ReservationLedger order), so an item two plans
-- need is never covered twice. The personal list keeps its quantities as typed, without subtracting stock.
local _,CP=...
local L=CP.L

CP.BasketSources={
  {key="profession",label="Berufe"},
  {key="project",label="Projekte"},
  {key="raid",label="Raid-Vorrat"},
  {key="camping",label="Camping"},
  {key="manual",label="Eigene Liste"},
}

function CP:BasketSourceOf(owner)
  if owner=="project" or owner=="raid" or owner=="camping" or owner=="manual" then return owner end
  return "profession"
end

-- Which sources the basket shows and exports; all of them unless switched off.
function CP:BasketFilter()
  local ui=self.db.ui
  if type(ui.basketSources)~="table" then ui.basketSources={} end
  return ui.basketSources
end
function CP:BasketIncludes(source) return self:BasketFilter()[source]~=false end
function CP:ToggleBasketSource(source)
  local filter=self:BasketFilter()
  if self:BasketIncludes(source) then filter[source]=false else filter[source]=nil end
end

-- Items taken off the basket by hand. They come back by themselves once no plan misses them any more.
function CP:BasketHidden()
  local ui=self.db.ui
  if type(ui.basketHidden)~="table" then ui.basketHidden={} end
  return ui.basketHidden
end
-- Off the list: deleted from the personal list, hidden when a plan still wants it. One step can be undone.
function CP:RemoveFromBasket(id)
  local list,hidden=self:PersonalShopping(),self:BasketHidden()
  local undo={id=id,manual=list[id]}
  list[id]=nil
  for _,row in ipairs(self:Basket(true)) do
    if row.id==id then hidden[id]=true;undo.hidden=true end
  end
  self.basketUndo=undo
  self:ShoppingListChanged()
end
function CP:UndoBasketRemoval()
  local undo=self.basketUndo;if not undo then return end
  self.basketUndo=nil
  local list=self:PersonalShopping()
  for id,n in pairs(undo.list or {}) do if not list[id] then list[id]=n end end
  if undo.id then
    list[undo.id]=list[undo.id] or undo.manual
    if undo.hidden then self:BasketHidden()[undo.id]=nil end
  end
  self:ShoppingListChanged()
end

-- What one plan still has to buy.
function CP:PlanShortfall(owner)
  if owner=="raid" then return (self:RaidStockShopping()) end
  local missing={}
  if owner=="camping" then
    for _,m in ipairs(self:CampingShopping().materials) do if m.missing>0 then missing[m.id]=m.missing end end
    return missing
  end
  for id,n in pairs((self:PlanRequirements(owner))) do
    local left=n-(self:AvailableForPlan(id,owner) or 0)
    if left>0 then missing[id]=left end
  end
  return missing
end

function CP:OwnerLabel(owner)
  if owner=="manual" then return L("Eigene Liste") end
  if owner=="camping" then return L("Camping") end
  if owner=="raid" then return L("Raid-Vorrat") end
  if owner=="project" then return L("Projekte") end
  local prof=self.Data.professions[owner]
  return prof and prof.name or tostring(owner)
end

-- Rows: id, missing (sum of the shown sources), owners {owner=n}, stock in bags/bank/alts and the price.
function CP:Basket(all)
  local rows,byID,wanted={},{},{}
  local hidden=self:BasketHidden()
  local function add(id,n,owner)
    if type(id)~="number" or type(n)~="number" or n<=0 then return end
    wanted[id]=true
    if hidden[id] and not all then return end
    if not all and not self:BasketIncludes(self:BasketSourceOf(owner)) then return end
    local row=byID[id]
    if not row then row={id=id,missing=0,owners={}};byID[id]=row;rows[#rows+1]=row end
    row.missing=row.missing+n
    row.owners[owner]=(row.owners[owner] or 0)+n
  end
  for _,owner in ipairs(self:ReservationOrder()) do
    for id,n in pairs(self:PlanShortfall(owner)) do
      -- without purchases only the vendor's things are left to buy
      if not (self:BuyingOff() and self.Data.professions[owner]) or self:PlanPrice(id).freshness=="vendor" then add(id,n,owner) end
    end
  end
  for id,n in pairs(self:PersonalShopping()) do add(id,tonumber(n),"manual") end
  -- Forget what nobody needs any more, but not while a plan is being calculated and needs nothing for a moment.
  if not self.routeBuildJob then for id in pairs(hidden) do if not wanted[id] then hidden[id]=nil end end end
  for _,row in ipairs(rows) do
    local _,bag,bank,_,_,alts,mail=self:ItemAvailability(row.id)
    row.bag,row.bank,row.alts,row.mail=bag or 0,bank or 0,alts or 0,mail or 0
    local price=self:PriceDetails(row.id).price
    row.price=price;row.cost=price and price*row.missing or nil
    row.name=self:ItemName(row.id)
  end
  table.sort(rows,function(a,b) if a.name~=b.name then return a.name<b.name end return a.id<b.id end)
  return rows
end

function CP:BasketTotals(rows)
  local cost,unpriced,count=0,0,0
  for _,row in ipairs(rows or self:Basket()) do
    count=count+1
    if row.cost then cost=cost+row.cost else unpriced=unpriced+1 end
  end
  return cost,unpriced,count
end

-- The basket as a missing list {id=n} for Auctionator and the shopping round.
function CP:BasketMissing(all)
  local out={}
  for _,row in ipairs(self:Basket(all)) do out[row.id]=row.missing end
  return out
end

function CP:BasketCount()
  local n=0
  for _ in pairs(self:BasketMissing()) do n=n+1 end
  return n
end

local function itemIcon(id)
  if C_Item and type(C_Item.GetItemIconByID)=="function" then
    local ok,icon=pcall(C_Item.GetItemIconByID,id);if ok and icon then return icon end
  end
  if type(GetItemIcon)=="function" then local ok,icon=pcall(GetItemIcon,id);if ok and icon then return icon end end
end

-- The basket page: totals and actions, the source switches, then one tile per item.
function CP:BasketCards()
  local rows=self:Basket()
  local cost,unpriced,count=self:BasketTotals(rows)
  local estimate=count==0 and L("Nichts zu kaufen") or (self:FormatCostMoney(cost)..(unpriced>0 and string.format(L(" · %d ohne Preis"),unpriced) or ""))
  local cards={{title=string.format(L("Einkaufskorb · %d Gegenstände"),count),
    detail=L("Alles, was deine Pläne, Ziele und deine eigene Liste noch brauchen. Vorrat in Taschen, Bank, Briefkasten und bei Twinks ist verrechnet, jeder Gegenstand zählt nur einmal."),
    footer=L("Geschätzter Zukauf: ")..estimate,color="gold",
    buttons={{label=L("An Auctionator"),action=function() CP:ExportToAuctionator("all");CP:Render() end},
      {label=L("Einkaufsrunde"),action=function() CP:StartShoppingRound() end},
      {label=L("Eigene Liste"),action=function() CP:OpenPersonalShopping() end}}}}
  local toggles={}
  for _,source in ipairs(self.BasketSources) do
    local key=source.key
    local on=self:BasketIncludes(key)
    toggles[#toggles+1]={label=(on and "|TInterface\\Buttons\\UI-CheckBox-Check:14:14:0:0|t " or "|cff9aa3ad")..L(source.label)..(on and "" or "|r"),
      action=function() CP:ToggleBasketSource(key);CP:Render() end}
  end
  cards[#cards+1]={sectionHeader=true,title=L("Quellen"),buttons=toggles}
  local undo=self.basketUndo
  if undo then
    cards[#cards+1]={sectionHeader=true,title=undo.list and L("Eigene Liste geleert") or string.format(L("Entfernt: %s"),self:ItemName(undo.id)),
      buttons={{label=L("Rückgängig"),action=function() CP:UndoBasketRemoval() end}}}
  end
  local own=self:PersonalCount()
  if own>0 then
    cards[#cards+1]={sectionHeader=true,title=string.format(L("Eigene Liste · %d Gegenstände"),own),
      buttons={{label=self.pendingListClear and L("Bestätigen?") or L("Leeren"),action=function() CP:ClearPersonalShopping() end},
        {label=L("Bearbeiten"),action=function() CP:OpenPersonalShopping() end}}}
  end
  local away=0;for _ in pairs(self:BasketHidden()) do away=away+1 end
  if away>0 then
    cards[#cards+1]={sectionHeader=true,title=string.format(L("%d Gegenstände ausgeblendet"),away),
      buttons={{label=L("Einblenden"),action=function() CP.db.ui.basketHidden={};CP.basketUndo=nil;CP:ShoppingListChanged() end}}}
  end
  if count==0 then
    cards[#cards+1]={title=L("Der Korb ist leer"),detail=L("Plane einen Skillbereich, ein Projekt, den Raid-Vorrat oder Camping. Fehlendes landet dann hier."),color="green"}
    return cards
  end
  for _,row in ipairs(rows) do
    local owners={}
    for owner,n in pairs(row.owners) do owners[#owners+1]={name=self:OwnerLabel(owner),n=n} end
    table.sort(owners,function(a,b) return a.name<b.name end)
    local parts={}
    for _,o in ipairs(owners) do parts[#parts+1]=o.name.." "..o.n end
    local have={}
    if row.bag>0 then have[#have+1]=L("Tasche ")..row.bag end
    if row.bank>0 then have[#have+1]=L("Bank ")..row.bank end
    if row.mail>0 then have[#have+1]=L("Briefkasten ")..row.mail end
    if row.alts>0 then have[#have+1]=L("Twinks ")..row.alts end
    cards[#cards+1]={grid=true,showMarket=false,tooltipItem=row.id,icon=itemIcon(row.id),
      title=string.format("%d× %s",row.missing,row.name),
      detail=L("für ")..table.concat(parts,", ")..(#have>0 and ("\n"..L("vorhanden: ")..table.concat(have,", ")) or ""),
      footer=row.cost and self:FormatCostMoney(row.cost) or L("Preis offen"),color=row.cost and "gold" or "red",
      remove=function() CP:RemoveFromBasket(row.id) end,
      removeTip=row.owners.manual==row.missing and L("Aus deiner Liste löschen") or L("Nicht kaufen: aus dem Korb nehmen. Deine Pläne bleiben unverändert.")}
  end
  return cards
end
