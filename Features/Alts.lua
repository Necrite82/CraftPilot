-- Stock on your other characters (twinks): bags and bank per character in an account-wide store.
-- Only counts are kept. Stock on same-realm, same-faction characters can be mailed and is planned
-- with by default; everything else is shown for information only.
local _,CP=...
local L=CP.L

local function safe(fn,...)
  if type(fn)~="function" then return nil end
  local ok,a,b,c,d,e,f,g,h,i,j=pcall(fn,...)
  if ok then return a,b,c,d,e,f,g,h,i,j end
end

local function now() return type(time)=="function" and time() or 0 end

function CP:CharacterKey()
  local name=safe(UnitName,"player")
  local realm=safe(GetRealmName)
  if type(name)~="string" or name=="" then return nil end
  return name.."-"..(type(realm)=="string" and realm or "?"),name,realm
end

-- The client names the realm at one time and leaves it empty at another, so one character ended up in the store
-- twice and its old bank counted as a second one. The newer scans stay, the rest is filled from the older entry.
local function unnamed(c) return type(c.realm)~="string" or c.realm=="" end
local function absorb(c,old)
  if (old.updated or 0)>(c.updated or 0) then c.bags,c.updated=old.bags,old.updated end
  if (old.bankScanned or 0)>(c.bankScanned or 0) then c.bank,c.bankScanned=old.bank,old.bankScanned end
  if (old.mailScanned or 0)>(c.mailScanned or 0) then c.mail,c.mailScanned=old.mail,old.mailScanned end
  for field,value in pairs(old) do if c[field]==nil then c[field]=value end end
  for key,ids in pairs(type(old.learned)=="table" and old.learned or {}) do if not c.learned[key] then c.learned[key]=ids end end
end
function CP:MergeCharacters()
  local characters=self.account.characters
  local merged,nameless=0,{}
  for key,c in pairs(characters) do if c.name~=nil and c.class~=nil and unnamed(c) then nameless[#nameless+1]=key end end
  for _,key in ipairs(nameless) do
    local c,twin,many=characters[key],nil,false
    for other,o in pairs(characters) do
      if not unnamed(o) and o.name==c.name and o.class==c.class and o.faction==c.faction then many=twin~=nil;twin=twin or other;if many then break end end
    end
    -- The same name on two realms: nobody can say which of them this is.
    if twin and not many then
      local keep,drop=key,twin
      if twin==self.characterKey or key~=self.characterKey and (characters[twin].updated or 0)>(c.updated or 0) then keep,drop=twin,key end
      local stays=characters[keep]
      stays.learned=type(stays.learned)=="table" and stays.learned or {}
      absorb(stays,characters[drop]);characters[drop]=nil;merged=merged+1
    end
  end
  return merged
end
-- Same realm and faction, so letters reach each other. Without a name it is the only realm there is, if there is one.
function CP:SameHome(a,b)
  if a.faction~=b.faction then return false end
  if a.realm==b.realm then return true end
  if not unnamed(a) and not unnamed(b) then return false end
  if self.onlyRealm==nil then
    local only
    for _,c in pairs(self.account.characters) do
      if not unnamed(c) then if only and only~=c.realm then only=false;break end;only=c.realm end
    end
    self.onlyRealm=only or false
  end
  return self.onlyRealm~=false or unnamed(a) and unnamed(b)
end
-- Damaged saved data: throw away what cannot be read instead of failing at every login.
local function repair(characters)
  for key,c in pairs(characters) do
    if type(c)~="table" then characters[key]=nil
    else
      for _,field in ipairs({"bags","bank","mail","needs","learned","professions","cooldowns"}) do
        if c[field]~=nil and type(c[field])~="table" then c[field]=nil end
      end
      for _,field in ipairs({"bags","bank","mail","needs"}) do
        for id,n in pairs(c[field] or {}) do if type(id)~="number" or type(n)~="number" then c[field][id]=nil end end
      end
      for _,field in ipairs({"learned","professions","cooldowns"}) do
        for id,v in pairs(c[field] or {}) do if type(v)~="table" then c[field][id]=nil end end
      end
      for _,field in ipairs({"updated","bankScanned","mailScanned"}) do if type(c[field])~="number" then c[field]=nil end end
    end
  end
end

function CP:InitializeAlts()
  if type(CraftPilotProAccountDB)~="table" then CraftPilotProAccountDB={} end
  local account=CraftPilotProAccountDB
  if type(account.characters)~="table" then account.characters={} end
  repair(account.characters)
  self.account=account;self.onlyRealm=nil
  local key,name,realm=self:CharacterKey()
  self.characterKey=key
  if not key then return end
  local entry=account.characters[key] or {}
  entry.name,entry.realm=name,realm
  entry.faction=safe(UnitFactionGroup,"player") or entry.faction
  local _,class=safe(UnitClass,"player")
  entry.class=class or entry.class
  entry.level=safe(UnitLevel,"player") or entry.level
  entry.bags=type(entry.bags)=="table" and entry.bags or {}
  entry.bank=type(entry.bank)=="table" and entry.bank or {}
  account.characters[key]=entry
  self:MergeCharacters()
  self.altIndex=nil;self.onlyRealm=nil
  if self.db and type(self.db.ui.includeAlts)~="boolean" then self.db.ui.includeAlts=true end
end

function CP:CurrentCharacter()
  return self.account and self.characterKey and self.account.characters[self.characterKey]
end

-- Count every item in the given containers. Works with C_Container and the older global API.
function CP:ScanContainers(bags)
  local counts,readable={},0
  local api=_G.C_Container
  for _,bag in ipairs(bags) do
    local slots=api and safe(api.GetContainerNumSlots,bag) or safe(_G.GetContainerNumSlots,bag) or 0
    if type(slots)=="number" then readable=readable+slots end
    for slot=1,(type(slots)=="number" and slots or 0) do
      local id,count
      if api and type(api.GetContainerItemInfo)=="function" then
        local info=safe(api.GetContainerItemInfo,bag,slot)
        if type(info)=="table" then id,count=info.itemID,info.stackCount end
      elseif type(_G.GetContainerItemInfo)=="function" then
        local _,n,_,_,_,_,_,_,_,itemID=safe(_G.GetContainerItemInfo,bag,slot)
        id,count=itemID,n
      end
      if type(id)=="number" and type(count)=="number" and count>0 then counts[id]=(counts[id] or 0)+count end
    end
  end
  return counts,readable
end

local function bagList()
  local list={0}
  for bag=1,(tonumber(_G.NUM_BAG_SLOTS) or 4) do list[#list+1]=bag end
  if type(_G.REAGENTBAG_CONTAINER)=="number" then list[#list+1]=_G.REAGENTBAG_CONTAINER end
  return list
end

local function bankList()
  local index=_G.Enum and Enum.BagIndex
  if type(index)=="table" and type(index.CharacterBankTab_1)=="number" then
    -- Forever's client: the bank is made of up to nine tabs, and -1 is the key ring.
    local list={}
    for tab=1,9 do list[#list+1]=index["CharacterBankTab_"..tab] end
    if type(_G.BANK_CONTAINER)=="number" and _G.BANK_CONTAINER~=index.Keyring and _G.BANK_CONTAINER<index.CharacterBankTab_1 then
      list[#list+1]=_G.BANK_CONTAINER
    end
    return list
  end
  local list={type(_G.BANK_CONTAINER)=="number" and _G.BANK_CONTAINER or -1}
  local first=(tonumber(_G.NUM_BAG_SLOTS) or 4)+1
  for bag=first,first+(tonumber(_G.NUM_BANKBAGSLOTS) or 6)-1 do list[#list+1]=bag end
  return list
end

-- At logout, on a reload and early at login the client hands out empty bags. Taking that for real wiped the stock
-- of every character, so an empty result only counts while playing and when the slots can be read.
function CP:SnapshotCharacterBags(changing)
  local entry=self:CurrentCharacter();if not entry then return end
  local counts,readable=self:ScanContainers(bagList())
  if next(counts) or readable>0 and not changing then
    entry.bags=counts
    entry.updated=now()
    self.availabilityCache=nil
  end
  entry.level=safe(UnitLevel,"player") or entry.level
  local profs={}
  entry.learned=type(entry.learned)=="table" and entry.learned or {}
  for key in pairs(self.Data.professions) do
    local p=self.db and self.db.professions[key]
    if p and self:OwnsProfession(key) then
      profs[key]={skill=p.skill,cap=p.cap}
      -- Learned recipe IDs, so other characters know what this one can make for them.
      local learned={}
      for id,r in pairs(self.db.recipes[key] or {}) do if r.learned then learned[id]=true end end
      if next(learned) then entry.learned[key]=learned end
    end
  end
  -- on the way out the client may name none any more
  if next(profs) or not entry.professions then entry.professions=profs end
end

function CP:SnapshotCharacterBank()
  if not self.bankIsOpen then return end
  local entry=self:CurrentCharacter();if not entry then return end
  local counts,readable=self:ScanContainers(bankList())
  if readable==0 then return end
  entry.bank=counts
  entry.bankScanned=now()
  self.availabilityCache=nil
end

-- Letters are sent back or deleted after a month; older mailbox stock is not there any more.
local function mailOf(c)
  if c.mailScanned and now()-c.mailScanned>30*86400 then return {} end
  return c.mail or {}
end
-- What waits in this character's own mailbox, and whether the mailbox was ever read.
function CP:OwnMail(itemID)
  local me=self:CurrentCharacter()
  if not me then return 0,false end
  return mailOf(me)[itemID] or 0,me.mailScanned~=nil
end
-- Something is on its way to a character: a letter from you or an auction you won.
function CP:AddMail(c,itemID,count)
  if not c or type(itemID)~="number" or type(count)~="number" or count<=0 then return end
  local mail={}
  for id,n in pairs(mailOf(c)) do mail[id]=n end -- without what has gone back in the meantime
  mail[itemID]=(mail[itemID] or 0)+count
  c.mail,c.mailScanned=mail,now()
  self.altIndex=nil;self.availabilityCache=nil;self.tooltipCache=nil
end
-- One place for every view: where an item lies.
function CP:StockOf(itemID)
  local bags=self:RawItemCount(itemID,false)
  local bank,_,known=self:BankCount(itemID)
  local mail,mailKnown=self:OwnMail(itemID)
  local out={bags=bags,bank=bank,bankKnown=known==true,mail=mail,mailKnown=mailKnown,alts={},total=bags+bank+mail}
  for _,a in ipairs(self:AltStock(itemID)) do
    out.alts[#out.alts+1]=a
    if a.reachable then out.total=out.total+a.count end
  end
  return out
end

-- Other characters holding an item: {name, realm, faction, bags, bank, count, reachable}.
-- 1.3.0: how old a twink's stock is, and whether it still counts for planning (Settings: "Twink-Bestände
-- einplanen bis"; 0 = always, the default: a twink nobody plays does not use anything up). Older stock is still
-- shown, only no longer planned with.
local function ageDays(c)
  local t=type(time)=="function" and time() or 0
  return c.updated and math.max(0,math.floor((t-c.updated)/86400)) or nil
end
function CP:AltStockCounts(c)
  local limit=tonumber(self.db and self.db.ui.altMaxAge) or 0
  if limit<=0 then return true end
  local age=ageDays(c)
  return age==nil or age<=limit
end
function CP:AltStock(itemID)
  local out={}
  local me=self:CurrentCharacter()
  for key,c in pairs(self.account and self.account.characters or {}) do
    if key~=self.characterKey then
      local bags=(c.bags or {})[itemID] or 0
      local bank=(c.bank or {})[itemID] or 0
      local mail=mailOf(c)[itemID] or 0
      if bags+bank+mail>0 then
        local counts=self:AltStockCounts(c)
        out[#out+1]={name=c.name or key,realm=c.realm,faction=c.faction,bags=bags,bank=bank,mail=mail,count=bags+bank+mail,
          reachable=me~=nil and self:SameHome(c,me) and counts,tooOld=not counts,ageDays=ageDays(c)}
      end
    end
  end
  table.sort(out,function(a,b)
    if a.reachable~=b.reachable then return a.reachable end
    if a.count~=b.count then return a.count>b.count end
    return a.name<b.name
  end)
  return out
end

-- Stock on twinks that can be mailed to this character; 0 when planning with twinks is off.
-- Planning asks this very often, so the per-item totals are indexed once per data change.
function CP:AltReachable(itemID)
  if not self.db or self.db.ui.includeAlts==false or not self.account then return 0 end
  if not self.altIndex then
    local index={}
    local me=self:CurrentCharacter()
    for key,c in pairs(self.account.characters) do
      if key~=self.characterKey and me and self:SameHome(c,me) and self:AltStockCounts(c) then
        for _,store in ipairs({c.bags or {},c.bank or {},mailOf(c)}) do
          for id,n in pairs(store) do index[id]=(index[id] or 0)+n end
        end
      end
    end
    self.altIndex=index
  end
  return self.altIndex[itemID] or 0
end

-- "3 Jade (Name)" for the part of a need that comes from twinks, largest holders first.
function CP:AltPickupText(itemID,needed)
  local parts,left={},needed
  for _,alt in ipairs(self:AltStock(itemID)) do
    if left<=0 then break end
    if alt.reachable then
      local take=math.min(left,alt.count)
      -- 1.3.0: how old that stock is, from two days on.
      local age=(alt.ageDays or 0)>=2 and (", "..string.format(L("Stand vor %d Tagen"),alt.ageDays)) or ""
      parts[#parts+1]=take.." "..self:ItemName(itemID).." ("..alt.name..age..")"
      left=left-take
    end
  end
  return table.concat(parts,", ")
end

-- Who on the account can craft for this profession (for later use in the UI and tooltips).
function CP:AltProfessions(key)
  local out={}
  for charKey,c in pairs(self.account and self.account.characters or {}) do
    local p=c.professions and c.professions[key]
    if charKey~=self.characterKey and p then out[#out+1]={name=c.name or charKey,skill=p.skill,cap=p.cap,realm=c.realm,faction=c.faction} end
  end
  table.sort(out,function(a,b) return (a.skill or 0)>(b.skill or 0) end)
  return out
end

function CP:AltStatus()
  local n=0
  for key in pairs(self.account and self.account.characters or {}) do if key~=self.characterKey then n=n+1 end end
  if n==0 then return L("Noch keine Twinks erfasst · einmal mit jedem Twink einloggen und die Bank öffnen.") end
  return string.format(L("%d Twinks erfasst · Bestände vom letzten Login bzw. Bankbesuch."),n)
end

local frame=CreateFrame("Frame")
for _,event in ipairs({"PLAYER_LOGIN","BAG_UPDATE_DELAYED","BANKFRAME_OPENED","PLAYERBANKSLOTS_CHANGED","PLAYER_LOGOUT"}) do
  pcall(frame.RegisterEvent,frame,event)
end
local pending=false
frame:SetScript("OnEvent",function(_,event)
  if event=="PLAYER_LOGIN" then
    CP:InitializeAlts()
    CP:SnapshotCharacterBags(true)
  elseif not CP.account then
    return
  elseif event=="BAG_UPDATE_DELAYED" then
    -- at once while the bank is open: it may be closed a moment later
    if CP.bankIsOpen then CP:SnapshotCharacterBank() end
    if pending then return end
    pending=true
    -- the bank as well while it is open: moving things around in it changes containers too
    local function run() pending=false;CP:SnapshotCharacterBags();CP:SnapshotCharacterBank() end
    if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(.5,run) else run() end
  elseif event=="PLAYER_LOGOUT" then
    CP:SnapshotCharacterBags(true)
  else
    -- Bank events arrive before or after Core sets bankIsOpen; scan on the next frame.
    if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(0,function() CP:SnapshotCharacterBank() end)
    else CP:SnapshotCharacterBank() end
  end
end)
