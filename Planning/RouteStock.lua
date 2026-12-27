-- Where the material of a route comes from, step by step: bags, bank, mailbox, which twink, or the shop. The stock
-- is handed out once from the first step to the last, so nothing is promised twice, and what the route makes itself
-- is on no list.
local _,CP=...
local L=CP.L

local function planned(self,key)
  local plan=self.db and self.db.plans[key]
  return type(plan)=="table" and plan or nil
end

-- The steps, and what the route makes on the side: {id, first, last, crafts, mats, output, yield}.
local function routeSteps(self,key,path)
  local plan=planned(self,key)
  local steps,sides={},{}
  if plan and plan.autoMode and type(plan.autoRoute)=="table" then
    local own={}
    for _,s in ipairs(plan.autoRoute.steps or {}) do
      steps[#steps+1]={id=s.id,key=key,first=s.first,last=s.last,crafts=s.crafts,mats=s.mats,output=s.output,yield=s.yield}
      own[s.id]=(own[s.id] or 0)+(s.crafts or 0)
    end
    for _,s in ipairs(plan.autoRoute.intermediates or {}) do
      local left=(s.count or 0)-(own[s.id] or 0)
      if s.output and left>0 then
        sides[s.output]=sides[s.output] or {}
        table.insert(sides[s.output],{id=s.id,key=s.key or key,mats=s.mats,yield=s.yield,left=left})
      end
    end
    return steps,sides,"plan"
  end
  if plan and next(plan.crafts or {}) then
    local resolved=self:ResolveManualPlan(key)
    local order=resolved and resolved.order
    if not order then order={};for id in pairs(plan.crafts) do order[#order+1]=id end;table.sort(order) end
    for _,id in ipairs(order) do
      local recipe,n=(self.db.recipes[key] or {})[id],plan.crafts[id]
      if recipe and type(n)=="number" and n>0 then
        local mats={}
        for _,m in ipairs(recipe.mats or {}) do mats[m[1]]=(mats[m[1]] or 0)+m[2] end
        steps[#steps+1]={id=id,key=key,crafts=n,mats=mats,output=recipe.outputItemID,yield=recipe.outputMin}
      end
    end
    return steps,sides,"plan"
  end
  local catalog=path and self:RecipeVendorCatalog(key)
  for _,s in ipairs(catalog and path.segments or {}) do
    local recipe=catalog.recipes[s.id]
    local native=(self.db.recipes[key] or {})[s.id]
    local mats=recipe and recipe.mats
    if native and native.learned and type(native.mats)=="table" then
      mats={}
      for _,m in ipairs(native.mats) do mats[m[1]]=(mats[m[1]] or 0)+m[2] end
    end
    if mats then
      steps[#steps+1]={id=s.id,key=key,first=s.first,last=s.last,crafts=s.crafts,mats=mats,
        output=recipe and recipe.makes or native and native.outputItemID,yield=recipe and (recipe.count or recipe.yield)}
    end
  end
  return steps,sides,#steps>0 and "path" or nil
end

-- Twinks who hold the most different things the plans need come first: one login instead of three.
local function twinkOrder(self,wanted)
  local ids,score={},{}
  for _,required in pairs(self:ReservationLedger().owners) do for id in pairs(required) do ids[id]=true end end
  for id in pairs(wanted) do ids[id]=true end
  for id in pairs(ids) do
    for _,a in ipairs(self:AltStock(id)) do if a.reachable then score[a.name]=(score[a.name] or 0)+1 end end
  end
  return score
end

-- Every place an item lies in, nearest first, without what plans before this one take from there.
local function placesOf(self,key,id,score)
  local list={}
  local function put(kind,n,name,at,where) if (n or 0)>0 then list[#list+1]={kind=kind,left=n,name=name,at=at,where=where} end end
  local me=self:CurrentCharacter()
  put("bags",self:RawItemCount(id,false))
  if self.db.includeBank then
    local n,live=self:BankCount(id)
    put("bank",n,nil,not live and me and me.bankScanned or nil)
  end
  put("mail",(self:OwnMail(id)),nil,me and me.mailScanned)
  if self.db.ui.includeAlts~=false then
    local alts={}
    for _,a in ipairs(self:AltStock(id)) do if a.reachable then alts[#alts+1]=a end end
    table.sort(alts,function(a,b)
      local x,y=score[a.name] or 0,score[b.name] or 0
      if x~=y then return x>y end
      if a.count~=b.count then return a.count>b.count end
      return a.name<b.name
    end)
    for _,a in ipairs(alts) do
      put("alt",a.bags,a.name,a.updated,"bags");put("alt",a.bank,a.name,a.bankScanned or a.updated,"bank")
      put("alt",a.mail,a.name,a.mailScanned,"mail")
    end
  end
  local available,_,_,_,_,other=self:AvailableForPlan(id,key)
  local ledger=self:ReservationLedger()
  local skip=0
  if ((ledger.allocated[key] or {})[id] or 0)>0 then
    for _,owner in ipairs(self:ReservationOrder()) do
      if owner==key then break end
      skip=skip+((ledger.allocated[owner] or {})[id] or 0)
    end
    skip=math.min(skip,other or 0)
  else skip=other or 0 end
  for _,p in ipairs(list) do
    local gone=math.min(skip,p.left);p.left=p.left-gone;skip=skip-gone
    p.left=math.min(p.left,available);available=available-p.left
  end
  return list
end

-- upTo: only as far as this skill. path: used when there is no plan.
function CP:RouteSupply(key,upTo,path)
  if not self.db or not self.Data.professions[key] then return nil end
  local steps,sides,source=routeSteps(self,key,path)
  if #steps==0 then return nil end
  local skill=(self.db.professions[key] or {}).skill or 0
  local wanted={}
  for _,s in ipairs(steps) do for id in pairs(s.mats or {}) do wanted[id]=true end end
  for _,list in pairs(sides) do for _,m in ipairs(list) do for id in pairs(m.mats or {}) do wanted[id]=true end end end
  local score=twinkOrder(self,wanted)
  local result={key=key,source=source,steps={},makes={},twinks={},bank={},mail={},bags={},buy={},required={},ends={}}
  local places,made,active,twinks,books={},{},{},{},{}
  local function placeList(id)
    if not places[id] then places[id]=placesOf(self,key,id,score) end
    return places[id]
  end
  local function part(entry,id,kind,n,place)
    local mat=entry.byID[id]
    if not mat then mat={id=id,need=0,parts={}};entry.byID[id]=mat;entry.mats[#entry.mats+1]=mat end
    mat.need=mat.need+n
    local found
    for _,p in ipairs(mat.parts) do if p.kind==kind and p.name==(place and place.name) then found=p;break end end
    if not found then found={kind=kind,name=place and place.name,n=0,at=place and place.at};mat.parts[#mat.parts+1]=found end
    found.n=found.n+n
    if place and place.at and found.at then found.at=math.min(found.at,place.at) end
  end
  local function collect(list,id,n,place)
    local row=list[id]
    if not row then row={id=id,n=0};list[id]=row end
    row.n=row.n+n
    if place then
      row.at=place.at and math.min(row.at or place.at,place.at) or row.at
      if place.where then row[place.where]=(row[place.where] or 0)+n end
    end
  end
  local function owned(id)
    local n=made[id] or 0
    for _,p in ipairs(placeList(id)) do n=n+p.left end
    return n
  end
  -- Without a plan nobody has decided what to make on the side: your own recipes, as far as your own things go.
  local function makersOf(id)
    local kind,maker
    if self:BuyingOff() then kind,maker=self:SupplyKind(id,key) end
    if maker then maker.left=math.huge end
    if source=="plan" then return kind=="make" and not sides[id] and {maker} or sides[id] or {} end
    local list={}
    for _,m in ipairs(self.ItemMakers and self:ItemMakers(id) or {}) do
      if not m.alt and next(m.recipe.mats or {}) then
        local runs=math.huge
        for mat,q in pairs(m.recipe.mats) do runs=math.min(runs,math.floor(owned(mat)/q)) end
        if runs>0 then list[#list+1]={id=m.id,key=m.key,mats=m.recipe.mats,yield=m.recipe.count or m.recipe.yield,left=runs} end
      end
    end
    if kind=="make" then list[#list+1]=maker end
    return list
  end
  local draw
  -- A recipe that lies in the bank or on a twink has to be fetched as well.
  local function book(entry,recipeKey,id)
    if books[id] then return end
    books[id]=true
    local native,reference=self:CostRecipeData(recipeKey,id)
    local item=not (native and native.learned) and reference and reference.item
    if type(item)=="number" and owned(item)>0 then draw(entry,item,1,0) end
  end
  draw=function(entry,id,n,depth)
    local take=math.min(n,made[id] or 0)
    if take>0 then made[id]=made[id]-take;n=n-take;part(entry,id,"made",take) end
    for _,p in ipairs(placeList(id)) do
      if n<=0 then break end
      take=math.min(n,p.left)
      if take>0 then
        p.left=p.left-take;n=n-take
        part(entry,id,p.kind,take,p)
        result.required[id]=(result.required[id] or 0)+take
        if p.kind=="alt" then
          local twink=twinks[p.name]
          if not twink then twink={name=p.name,items={}};twinks[p.name]=twink;result.twinks[#result.twinks+1]=twink end
          collect(twink.items,id,take,p)
        else collect(result[p.kind],id,take,p) end
      end
    end
    if n>0 and depth<8 and not active[id] then
      active[id]=true
      for _,m in ipairs(makersOf(id)) do
        if n<=0 then break end
        local yield=math.max(1,m.yield or 1)
        local runs=math.min(m.left,math.ceil(n/yield))
        if runs>0 then
          if m.left<math.huge then m.left=m.left-runs end
          local side=result.makes[m.id]
          if not side then side={id=m.id,key=m.key,output=id,crafts=0,mats={},byID={}};result.makes[m.id]=side end
          side.crafts=side.crafts+runs
          book(side,m.key,m.id)
          for mat,q in pairs(m.mats or {}) do draw(side,mat,q*runs,depth+1) end
          take=math.min(n,runs*yield)
          part(entry,id,"make",take);n=n-take
          made[id]=(made[id] or 0)+runs*yield-take
        end
      end
      active[id]=nil
    end
    if n>0 then
      local kind=self:SupplyKind(id,key)
      part(entry,id,kind,n)
      collect(result.buy,id,n);result.buy[id].kind=kind
      result.required[id]=(result.required[id] or 0)+n
    end
  end
  for index,s in ipairs(steps) do
    local crafts=s.crafts or 0
    if s.first and s.last then
      if s.last>skill then result.ends[#result.ends+1]=s.last end
      local from,to=math.max(s.first,skill),math.min(s.last,upTo or s.last)
      crafts=to>from and math.ceil(crafts*(to-from)/(s.last-s.first)-1e-9) or 0
    end
    if crafts>0 then
      local entry={id=s.id,first=s.first,last=s.last,crafts=crafts,mats={},byID={}}
      result.steps[index]=entry
      book(entry,s.key,s.id)
      local ids={};for id in pairs(s.mats or {}) do ids[#ids+1]=id end;table.sort(ids)
      for _,id in ipairs(ids) do draw(entry,id,s.mats[id]*crafts,0) end
      if type(s.output)=="number" then made[s.output]=(made[s.output] or 0)+crafts*math.max(1,s.yield or 1) end
    end
  end
  local function sorted(list)
    local out={}
    for _,row in pairs(list) do row.name=self:ItemName(row.id);out[#out+1]=row end
    table.sort(out,function(a,b) if a.name~=b.name then return a.name<b.name end return a.id<b.id end)
    return out
  end
  for _,kind in ipairs({"bags","bank","mail","buy"}) do result[kind]=sorted(result[kind]) end
  for _,t in ipairs(result.twinks) do t.items=sorted(t.items) end
  table.sort(result.twinks,function(a,b) if #a.items~=#b.items then return #a.items>#b.items end return a.name<b.name end)
  result.upTo=upTo
  return result
end

-- How far the list looks ahead: the whole route unless you chose less.
function CP:RouteReach(key)
  local choice=type(self.db.ui.routeUpTo)=="table" and self.db.ui.routeUpTo[key]
  local plan=planned(self,key)
  local route=plan and plan.autoMode and plan.autoRoute
  if type(choice)~="number" or not route then return nil end
  local skill=(self.db.professions[key] or {}).skill or 0
  if choice<=skill or choice>=(route.reached or route.target or 300) then return nil end
  return choice
end
function CP:ChangeRouteReach(key,ends,direction)
  local now=self:RouteReach(key)
  local choice
  if direction>0 then
    for _,at in ipairs(ends) do if now and at>now then choice=at;break end end
  else
    for _,at in ipairs(ends) do if at<(now or math.huge) and at<ends[#ends] then choice=at end end
    choice=choice or now
  end
  self.db.ui.routeUpTo=type(self.db.ui.routeUpTo)=="table" and self.db.ui.routeUpTo or {}
  self.db.ui.routeUpTo[key]=choice
end

local PART_COLOR={bags="|cff7fc898",made="|cff9aa3ad",make="|cff9aa3ad",vendor="|cffffa54d",ah="|cffffa54d",farm="|cff8cc8ff",none="|cffff7f66"}
local function partName(p,id)
  if p.kind=="alt" then return p.name end
  if p.kind=="farm" then
    local zone=id and CP:FarmZoneText(id)
    return zone and string.format(L("farmen in %s"),zone) or L("selbst farmen")
  end
  return ({bags=L("Tasche"),bank=L("Bank"),mail=L("Post"),made=L("aus früherem Schritt"),make=L("selbst herstellen"),
    vendor=L("beim Händler kaufen"),ah=L("im AH kaufen"),none=L("nur im AH zu haben")})[p.kind]
end
-- One line per material: "40× Leder: 12 Tasche · 20 Bank · 8 Nimue". Everything in the bags is one short line.
function CP:SupplyText(entry)
  if not entry or #entry.mats==0 then return nil end
  local lines,ready={},true
  for _,mat in ipairs(entry.mats) do
    local parts={}
    for _,p in ipairs(mat.parts) do
      if p.kind~="bags" then ready=false end
      local color=PART_COLOR[p.kind]
      parts[#parts+1]=(color or "|cfff0d08a")..p.n.." "..partName(p,mat.id).."|r"
    end
    lines[#lines+1]=mat.need.."× "..self:ItemName(mat.id)..": "..table.concat(parts," · ")
  end
  if ready then return PART_COLOR.bags..L("Material liegt in deinen Taschen").."|r",1 end
  return table.concat(lines,"\n"),#lines
end
function CP:AddSupplyTooltip(entry)
  local tip=GameTooltip
  if not entry or #entry.mats==0 or not tip or type(tip.AddDoubleLine)~="function" then return end
  tip:AddLine(" ");tip:AddDoubleLine(L("Woher das Material kommt"),string.format(L("%d Herstellungen"),entry.crafts),1,.8,.35,1,.8,.35)
  for _,mat in ipairs(entry.mats) do
    tip:AddDoubleLine(self:ItemName(mat.id),tostring(mat.need),1,1,1,1,1,1)
    for _,p in ipairs(mat.parts) do
      local stored=p.kind=="bank" or p.kind=="mail" or p.kind=="alt"
      local label="   "..(p.kind=="mail" and L("Briefkasten") or partName(p,mat.id))
      if stored and p.at then label=label.." · "..string.format(L("Stand %s"),self:AgeText(p.at)) end
      tip:AddDoubleLine(label,tostring(p.n),.72,.75,.80,.85,.87,.90)
    end
  end
  tip:Show()
end

local function whereText(row)
  local where={}
  if row.bags then where[#where+1]=row.bags.." "..L("Tasche") end
  if row.bank then where[#where+1]=row.bank.." "..L("Bank") end
  if row.mail then where[#where+1]=row.mail.." "..L("Post") end
  return table.concat(where," · ")
end
local function oldest(rows)
  local at
  for _,row in ipairs(rows) do if row.at then at=math.min(at or row.at,row.at) end end
  return at
end
-- What stands behind a mailbox count: the last visit, what came after it and what the client could not show.
function CP:MailNote(c)
  local state=self:MailState(c)
  if not state then return "" end
  local notes={state.scanned and string.format(L("Stand %s"),self:AgeText(state.scanned)) or L("Briefkasten noch nie geöffnet")}
  if state.pending>0 then notes[#notes+1]=string.format(L("%d Stück seitdem unterwegs"),state.pending) end
  if state.more>0 then notes[#notes+1]=string.format(L("%d weitere Briefe waren nicht sichtbar"),state.more) end
  return table.concat(notes," · ")
end
local function infoRows(list,right)
  local out={}
  for _,row in ipairs(list) do out[#out+1]={row.n.."×",row.name,right and right(row) or ""} end
  return out
end
-- One card per twink with everything they should send at once.
function CP:SupplyTwinkCards(supply)
  local cards={}
  for _,t in ipairs(supply and supply.twinks or {}) do
    local at=oldest(t.items)
    cards[#cards+1]={title=string.format(L("Auf %s einloggen und alles auf einmal schicken"),t.name),infoRows=infoRows(t.items,whereText),color="gold",
      footer=(at and string.format(L("Stand %s"),self:AgeText(at)).." · " or "")..L("Bank und Briefkasten dort zeigen dir dieselbe Liste und packen den Brief.")}
  end
  return cards
end
function CP:RouteSupplyCards(supply)
  local cards={}
  if not supply then return cards end
  local key,ends=supply.key,supply.ends
  local closed=self.db.ui.routeSupplyClosed==true
  local buttons={{label=closed and L("Aufklappen") or L("Zuklappen"),action=function() CP.db.ui.routeSupplyClosed=not closed;CP:Render() end}}
  if not closed and supply.source=="plan" and #ends>1 then
    if supply.upTo then buttons[#buttons+1]={label=L("Mehr"),action=function() CP:ChangeRouteReach(key,ends,1);CP:Render() end} end
    if (supply.upTo or math.huge)>ends[1] then buttons[#buttons+1]={label=L("Weniger"),action=function() CP:ChangeRouteReach(key,ends,-1);CP:Render() end} end
  end
  local last=supply.upTo or ends[#ends]
  cards[1]={sectionHeader=true,buttons=buttons,title=supply.upTo and string.format(L("MATERIAL HOLEN · BIS SKILL %d"),last)
    or last and string.format(L("MATERIAL HOLEN · GANZE ROUTE BIS %d"),last) or L("MATERIAL HOLEN · GANZER PLAN")}
  if closed then return cards end
  for _,card in ipairs(self:SupplyTwinkCards(supply)) do cards[#cards+1]=card end
  if #supply.mail>0 then
    cards[#cards+1]={title=L("Aus deinem Briefkasten"),infoRows=infoRows(supply.mail),color="gold",footer=self:MailNote(self:CurrentCharacter())}
  end
  if #supply.bank>0 then
    local at=oldest(supply.bank)
    cards[#cards+1]={title=L("Aus deiner Bank"),infoRows=infoRows(supply.bank),color="gold",footer=at and string.format(L("Stand %s"),self:AgeText(at)) or ""}
  end
  if self:BuyingOff() then
    local lists={farm={},vendor={},none={}}
    for _,row in ipairs(supply.buy) do if lists[row.kind] then table.insert(lists[row.kind],row) end end
    if #lists.vendor>0 then cards[#cards+1]={title=L("Beim Händler kaufen"),infoRows=infoRows(lists.vendor),color="gold",footer=L("Das gibt es nur beim Händler.")} end
    if #lists.none>0 then cards[#cards+1]={title=L("Ohne Auktionshaus nicht zu bekommen"),infoRows=infoRows(lists.none),color="red",
      footer=L("Weder farmbar noch beim Händler: anderes Rezept wählen oder oben auf „Mit Zukauf“ stellen.")} end
    for _,card in ipairs(self:FarmOnlyCards(lists.farm)) do cards[#cards+1]=card end
  elseif #supply.buy>0 then
    cards[#cards+1]={title=L("Kaufen"),infoRows=infoRows(supply.buy,function(row) return row.kind=="vendor" and L("Händler") or L("Auktionshaus") end),color="red",
      footer=L("Anklicken: Einkaufsliste öffnen"),action=function() CP.db.ui.planPage="shopping";CP:OpenTab("plan") end}
  end
  if #cards==1 then cards[2]={title=L("Alles für diese Strecke liegt in deinen Taschen"),detail=L("Du kannst direkt herstellen."),color="green"} end
  return cards
end
-- "Nimue (5), Hilda (2)": how many materials for the whole way wait with whom.
function CP:SupplyTwinkText(supply)
  local parts={}
  for _,t in ipairs(supply and supply.twinks or {}) do parts[#parts+1]=t.name.." ("..#t.items..")" end
  return #parts>0 and table.concat(parts,", ") or nil
end
