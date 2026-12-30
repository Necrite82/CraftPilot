-- 2.1: the Endgame area. Epic recipes with the way to their materials, the long cooldowns of every character,
-- the key materials of the epics and which profession depends on which. All read from the recipe catalog;
-- nothing is crafted or bought.
local _,CP=...
local L=CP.L
local D=CP.Data

local CRAFTING={"blacksmithing","leatherworking","tailoring","engineering","enchanting","alchemy"}
CP.EndgameProfessions=CRAFTING
local LONG_COOLDOWN=20*3600

local function professionName(key)
  local p=D.professions[key]
  return p and p.name or key
end
CP.EndgameProfessionName=professionName

local function hours(seconds)
  return math.floor((seconds or 0)/3600+.5)
end

-- Who makes an item: { {key, id, recipe}, ... }, built once per session from every catalog.
function CP:EndgameMakers()
  if self.endgameMakers then return self.endgameMakers end
  local makers={}
  for _,key in ipairs(CRAFTING) do
    local catalog=self:RecipeVendorCatalog(key)
    for id,recipe in pairs(catalog and catalog.recipes or {}) do
      if recipe.makes and not recipe.unavailable then
        local list=makers[recipe.makes] or {}
        list[#list+1]={key=key,id=id,recipe=recipe}
        makers[recipe.makes]=list
      end
    end
  end
  for _,list in pairs(makers) do
    -- the cheapest way first: no cooldown before a cooldown, then the lower skill
    table.sort(list,function(a,b)
      local ca,cb=a.recipe.cooldown or 0,b.recipe.cooldown or 0
      if ca~=cb then return ca<cb end
      if (a.recipe.learn or 0)~=(b.recipe.learn or 0) then return (a.recipe.learn or 0)<(b.recipe.learn or 0) end
      return a.id<b.id
    end)
  end
  self.endgameMakers=makers
  return makers
end

-- Epic recipes (quality 4) that Forever offers, optionally of one profession.
function CP:EndgameEpics(only)
  local out={}
  for _,key in ipairs(CRAFTING) do
    if not only or only==key then
      local catalog=self:RecipeVendorCatalog(key)
      for id,recipe in pairs(catalog and catalog.recipes or {}) do
        -- recipes without a confirmed source stay in the list, marked, after the others
        if (recipe.quality or 0)>=4 and recipe.makes then
          out[#out+1]={key=key,id=id,recipe=recipe,unconfirmed=recipe.unavailable==true}
        end
      end
    end
  end
  -- your own professions first
  local mine=self.db and self.db.professions or {}
  table.sort(out,function(a,b)
    if a.key~=b.key then
      local ownA,ownB=mine[a.key]~=nil,mine[b.key]~=nil
      if ownA~=ownB then return ownA end
      return professionName(a.key)<professionName(b.key)
    end
    if a.unconfirmed~=b.unconfirmed then return b.unconfirmed end
    return (a.recipe.name or "")<(b.recipe.name or "")
  end)
  return out
end

-- Materials of a recipe with the profession that makes each one: { {item, count, maker, cooldown} }.
-- maker is the first (cheapest) way; cooldown is set when every way has one.
function CP:EndgamePath(recipe)
  local makers=self:EndgameMakers()
  local out={}
  for item,count in pairs(recipe and recipe.mats or {}) do
    local ways=makers[item]
    local first=ways and ways[1]
    out[#out+1]={item=item,count=count,maker=first,cooldown=first and first.recipe.cooldown or nil}
  end
  table.sort(out,function(a,b)
    if (a.maker~=nil)~=(b.maker~=nil) then return a.maker~=nil end
    if a.count~=b.count then return a.count>b.count end
    return a.item<b.item
  end)
  return out
end

-- Recipes with a long cooldown (transmutes, Mooncloth): one line per cooldown group the client shares.
function CP:EndgameCooldownRecipes()
  local out,seen={},{}
  for _,key in ipairs(CRAFTING) do
    local catalog=self:RecipeVendorCatalog(key)
    for id,recipe in pairs(catalog and catalog.recipes or {}) do
      if (recipe.cooldown or 0)>=LONG_COOLDOWN and not recipe.unavailable then
        out[#out+1]={key=key,id=id,recipe=recipe}
        seen[id]=true
      end
    end
  end
  table.sort(out,function(a,b)
    if a.recipe.cooldown~=b.recipe.cooldown then return a.recipe.cooldown>b.recipe.cooldown end
    return (a.recipe.name or "")<(b.recipe.name or "")
  end)
  return out
end

-- Materials the epics need that a profession makes: who makes them and how many epics use them.
function CP:EndgameKeyMaterials()
  local uses={}
  for _,row in ipairs(self:EndgameEpics()) do
    for _,mat in ipairs(self:EndgamePath(row.recipe)) do
      if mat.maker then
        local u=uses[mat.item] or {item=mat.item,maker=mat.maker,epics={},count=0}
        u.epics[#u.epics+1]={key=row.key,id=row.id,name=row.recipe.name,makes=row.recipe.makes,quality=row.recipe.quality,count=mat.count}
        u.count=u.count+mat.count
        uses[mat.item]=u
      end
    end
  end
  local out={}
  for _,u in pairs(uses) do out[#out+1]=u end
  table.sort(out,function(a,b)
    if #a.epics~=#b.epics then return #a.epics>#b.epics end
    return a.item<b.item
  end)
  return out
end

-- Which profession needs which other profession for its epics: network[need][from] = { items }.
function CP:EndgameNetwork()
  local network={}
  for _,row in ipairs(self:EndgameEpics()) do
    for _,mat in ipairs(self:EndgamePath(row.recipe)) do
      local from=mat.maker and mat.maker.key
      if from and from~=row.key then
        network[row.key]=network[row.key] or {}
        local items=network[row.key][from] or {}
        items[mat.item]=true
        network[row.key][from]=items
      end
    end
  end
  return network
end

-- Text helpers ------------------------------------------------------------------------------------------------
local function makerText(self,mat)
  if not mat.maker then return nil end
  local text=professionName(mat.maker.key)
  local cd=mat.maker.recipe.cooldown
  if cd and cd>0 then text=text..", "..string.format(L("%d Std. Abklingzeit"),hours(cd)) end
  return text
end

-- Days the cooldown materials of a recipe take with one character: 12 Arcanite at 48 hours are 12 days.
local function cooldownDays(mat)
  local cd=mat.maker and mat.maker.recipe.cooldown
  if not cd or cd<LONG_COOLDOWN then return nil end
  local made=math.max(1,mat.maker.recipe.yield or 1)
  return math.ceil(mat.count/made)*cd/86400
end

-- Who can make it: you, and guild members (CraftPilot users and the server's answer), online ones first.
local function knownBy(self,key,id)
  local native=(self.db.recipes[key] or {})[id]
  local names={}
  if native and native.learned then names[1]="|cff5fe08a"..L("du").."|r" end
  if not self.GuildCrafters then return #names>0 and table.concat(names,", ") or nil end
  if self.GuildAsk then self:GuildAsk(key,id) end
  local crafters,answered=self:GuildCrafters(key,id)
  table.sort(crafters,function(a,b)
    if (a.online==true)~=(b.online==true) then return a.online==true end
    return a.name<b.name
  end)
  local color=self.GuildNameColored or function(n) return n end
  for _,who in ipairs(crafters) do
    names[#names+1]=color(who.name,who.class)..(who.skill and (" ("..who.skill..")") or "")..(who.online==false and " |cff808080(offline)|r" or "")
  end
  if #names>0 then return table.concat(names,", ") end
  if IsInGuild and IsInGuild() then
    if self.GuildAskable and not self:GuildAskable(key,id) then return "|cff808080"..L("unbekannt, der Server meldet dieses Rezept nicht").."|r" end
    return answered and L("niemand in deiner Gilde") or L("frage die Gilde …")
  end
end

-- Cards -------------------------------------------------------------------------------------------------------
local QUALITY_COLORS={[2]="ff1eff00",[3]="ff0070dd",[4]="ffa335ee",[5]="ffff8000"}
local GLASS_COLORS={[2]="ff4bf03a",[3]="ff55a8ff",[4]="ffc77dff",[5]="ffff8000"}

-- Where a recipe comes from reads QuestieDB (drops, zones, quest chains); kept a few minutes per recipe.
local sourceCache={}
local function sourceText(self,key,id)
  local t=type(GetTime)=="function" and GetTime() or 0
  local hit=sourceCache[id]
  if hit and t-hit.at<300 then return hit.text end
  local text=self:RecipeSourceText(key,id)
  sourceCache[id]={at=t,text=text}
  return text
end

-- One crafted item: who can make it, its materials as tiles, where the recipe comes from, map and wishlist.
local function recipeCard(self,key,id,recipe,extra,infoRows,opts)
  local mats,longest={},0
  for _,mat in ipairs(self:EndgamePath(recipe)) do
    mats[#mats+1]={item=mat.item,count=mat.count,note=makerText(self,mat)}
    longest=math.max(longest,cooldownDays(mat) or 0)
  end
  local lines={}
  if extra then lines[#lines+1]=extra end
  local who=not (opts and opts.crafters==false) and knownBy(self,key,id) or nil
  if who then lines[#lines+1]="|cffd8c9a8"..L("Kann: ").."|r"..who end
  local place=self:StationText(id)
  if place then lines[#lines+1]=place end
  local source=sourceText(self,key,id)
  local foot=L("Rezept: ")..source
  if recipe.unavailable then
    foot=(source==L("Quelle unbekannt") and "" or (foot.."  ·  "))..("|cffffa54d"..L("Quelle in Forever noch nicht bestätigt").."|r")
  end
  if longest>0 then foot=foot.."  ·  "..string.format(L("Abklingzeiten: %d Tage mit einem Charakter"),math.ceil(longest)) end
  local buttons={}
  -- the places are looked up only on a click: working them out for every card costs a lot of memory
  local placed=false
  for _,source in ipairs(recipe.get or {}) do
    if source.kind=="vendor" or source.kind=="drop" or source.kind=="quest" or source.kind=="trainer" then placed=true end
  end
  if placed and self.RecipeMapPoints then
    buttons[#buttons+1]={label=L("Karte"),action=function()
      local points=CP:RecipeMapPoints(key,id)
      if #points==0 then CP:Say(L("Für dieses Rezept ist kein Ort hinterlegt."));return end
      CP:ShowMap(CP:RecipeName(key,id,recipe.name),points)
    end}
  end
  local learned=((self.db.recipes[key] or {})[id] or {}).learned
  if not learned then
    local wished=self:IsWished(key,id)
    buttons[#buttons+1]={label=wished and L("Von der Wunschliste") or L("Auf die Wunschliste"),action=function() CP:ToggleWish(key,id);CP:Render() end}
  end
  local color=(self.glass and GLASS_COLORS or QUALITY_COLORS)[recipe.quality or 0]
  local name=self:ItemName(recipe.makes)
  return {title=color and ("|c"..color..name.."|r") or name,detail=#lines>0 and table.concat(lines,"\n") or nil,
    infoRows=infoRows,reagents=mats,footer=foot,buttons=buttons,tooltipItem=recipe.makes,icon=D.professionIcons[key],showMarket=true}
end

CP.EndgameRecipeCard=recipeCard

function CP:EndgameEpicCards()
  local cards={}
  local only=self.db.ui.endgameProfession
  local list=self:EndgameEpics(only)
  -- the header places its buttons from the right, so the list runs backwards
  -- only professions that have epics to show, the four with most
  local counts,keys={},{}
  for _,row in ipairs(only and self:EndgameEpics() or list) do counts[row.key]=(counts[row.key] or 0)+1 end
  for key in pairs(counts) do keys[#keys+1]=key end
  table.sort(keys,function(a,b) if counts[a]~=counts[b] then return counts[a]>counts[b] end return a<b end)
  local filters={}
  for i=math.min(4,#keys),1,-1 do
    local key=keys[i]
    filters[#filters+1]={label=D.professions[key].short or professionName(key),key=key}
  end
  filters[#filters+1]={label=L("Alle"),key=false}
  local buttons={}
  for _,f in ipairs(filters) do
    local on=(only or false)==f.key
    buttons[#buttons+1]={label=(on and "> " or "")..f.label,action=function()
      CP.db.ui.endgameProfession=f.key or nil;CP:Render() end}
  end
  cards[#cards+1]={sectionHeader=true,title=string.format(L("%d epische Rezepte"),#list),buttons=buttons}
  local lastKey
  for _,row in ipairs(list) do
    if row.key~=lastKey and not only then
      cards[#cards+1]={sectionHeader=true,title=professionName(row.key)}
      lastKey=row.key
    end
    cards[#cards+1]=recipeCard(self,row.key,row.id,row.recipe)
  end
  if #list==0 then
    cards[#cards+1]={title=L("Keine epischen Rezepte"),detail=L("Für diesen Beruf kennt der Katalog kein Rezept, das ein episches Teil herstellt."),color="blue"}
  end
  return cards
end

function CP:EndgameCooldownCards()
  local cards={{sectionHeader=true,title=L("Lange Abklingzeiten")}}
  local timers={}
  for _,cd in ipairs(self.CooldownList and self:CooldownList() or {}) do
    timers[cd.id]=timers[cd.id] or {}
    table.insert(timers[cd.id],cd)
  end
  local guild=self.GuildCooldowns and self:GuildCooldowns() or {}
  for _,row in ipairs(self:EndgameCooldownRecipes()) do
    local recipe=row.recipe
    local states={}
    for _,cd in ipairs(timers[row.id] or {}) do
      states[#states+1]=cd.char..": "..(cd.ready and ("|cff5fe08a"..L("bereit").."|r") or (L("noch ")..self:FormatDuration(cd.left)))
    end
    for _,cd in ipairs(guild[row.id] or {}) do
      states[#states+1]=cd.char.." |cffa8a090("..L("Gilde")..")|r: "
        ..(cd.ready and ("|cff5fe08a"..L("bereit").."|r") or (L("noch ")..self:FormatDuration(cd.left)))
    end
    local detail=#states>0 and table.concat(states,"  ·  ") or L("Kein Charakter mit diesem Rezept erfasst")
    local makes=recipe.makes and self:ItemName(recipe.makes)
    cards[#cards+1]={title=recipe.name..(makes and (" – "..makes) or ""),detail=detail,
      footer=professionName(row.key).."  ·  "..string.format(L("%d Std. Abklingzeit"),hours(recipe.cooldown)),
      icon=D.professionIcons[row.key],tooltipItem=recipe.makes,showMarket=false}
  end
  cards[#cards+1]={title=L("Wie die Zeiten entstehen"),detail=L("Jeder Charakter speichert seine Abklingzeiten, wenn sein Berufsfenster offen war. Gildenmitglieder mit CraftPilot schicken ihre mit."),color="blue"}
  return cards
end

function CP:EndgameKeyMaterialCards()
  local cards={{sectionHeader=true,title=L("Schlüsselmaterialien der Epics")}}
  for _,u in ipairs(self:EndgameKeyMaterials()) do
    -- the epics that need it most, as a small table: profession, item, amount
    table.sort(u.epics,function(a,b) if a.count~=b.count then return a.count>b.count end return a.id<b.id end)
    local rows={}
    for i,e in ipairs(u.epics) do
      if i>5 then rows[#rows+1]={"",string.format(L("+%d weitere"),#u.epics-5),""};break end
      local color=(self.glass and GLASS_COLORS or QUALITY_COLORS)[e.quality or 0]
      local name=e.makes and self:ItemName(e.makes) or e.name
      rows[#rows+1]={"|cffa8a090"..professionName(e.key).."|r",color and ("|c"..color..name.."|r") or name,"|cffffd200"..e.count.."×|r"}
    end
    local maker=makerText(self,{maker=u.maker})
    local price=self:Price(u.item)
    cards[#cards+1]={title=self:ItemName(u.item).."  |cffa8a090"..string.format(L("in %d Epics"),#u.epics).."|r",
      infoRows=rows,
      footer=L("Hergestellt: ")..maker..(price and ("  ·  "..L("AH ")..self:FormatCostMoney(price)) or ""),
      tooltipItem=u.item,icon=D.professionIcons[u.maker.key],showMarket=false}
  end
  return cards
end

function CP:EndgameNetworkCards()
  local cards={{sectionHeader=true,title=L("Welcher Beruf wen braucht")}}
  local network=self:EndgameNetwork()
  for _,need in ipairs(CRAFTING) do
    local froms=network[need]
    if froms then
      local parts={}
      for _,from in ipairs(CRAFTING) do
        local items=froms[from]
        if items then
          local names={}
          for item in pairs(items) do names[#names+1]=self:ItemName(item) end
          table.sort(names)
          parts[#parts+1]={"|cffd8c9a8"..professionName(from).."|r",table.concat(names,", "),""}
        end
      end
      cards[#cards+1]={title=string.format(L("%s braucht für ihre Epics"),professionName(need)),infoRows=parts,
        icon=D.professionIcons[need],showMarket=false}
    end
  end
  return cards
end

-- Craftable best-in-slot items ------------------------------------------------------------------------------------
-- Ranks come from GearPilot (Data/BiSCrafts.lua): profile, slot, pre-raid rank, raid rank.
local SPEC_NAMES={["Balance"]="Gleichgewicht",["Feral Combat"]="Wilder Kampf",["Restoration"]="Wiederherstellung",
  ["Guardian"]="Wächter",["Beast Mastery"]="Tierherrschaft",["Marksmanship"]="Treffsicherheit",["Survival"]="Überleben",
  ["Arcane"]="Arkan",["Fire"]="Feuer",["Frost"]="Frost",["Holy"]="Heilig",["Protection"]="Schutz",["Retribution"]="Vergeltung",
  ["Discipline"]="Disziplin",["Shadow"]="Schatten",["Assassination"]="Meucheln",["Combat"]="Kampf",["Subtlety"]="Täuschung",
  ["Elemental"]="Elementar",["Enhancement"]="Verstärkung",["Affliction"]="Gebrechen",["Demonology"]="Dämonologie",
  ["Destruction"]="Zerstörung",["Arms"]="Waffen",["Fury"]="Furor"}
local SLOT_NAMES={[1]="Kopf",[2]="Hals",[3]="Schultern",[5]="Brust",[6]="Taille",[7]="Beine",[8]="Füße",[9]="Handgelenke",
  [10]="Hände",[11]="Ring",[12]="Ring",[13]="Schmuck",[14]="Schmuck",[15]="Rücken",[16]="Waffenhand",[17]="Schildhand",
  [18]="Distanz",[19]="Zweihand"}
local CLASS_NAMES={DRUID="Druide",HUNTER="Jäger",MAGE="Magier",PALADIN="Paladin",PRIEST="Priester",ROGUE="Schurke",
  SHAMAN="Schamane",WARLOCK="Hexenmeister",WARRIOR="Krieger"}

local function className(class)
  local localized=LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
  return localized or L(CLASS_NAMES[class] or class)
end

-- { {item, key, id, recipe, uses={ {class, spec, slot, pre, raid} }} }, only one class when class is given.
function CP:EndgameBiS(class)
  local data=D.bisCrafts
  if not data then return {} end
  local makers={}
  for _,key in ipairs(CRAFTING) do
    local catalog=self:RecipeVendorCatalog(key)
    for id,recipe in pairs(catalog and catalog.recipes or {}) do
      if recipe.makes and (not makers[recipe.makes] or makers[recipe.makes].recipe.unavailable) then
        makers[recipe.makes]={key=key,id=id,recipe=recipe}
      end
    end
  end
  local out={}
  for item,rows in pairs(data.items) do
    local maker=makers[item]
    if maker then
      local uses,best={},99
      for _,r in ipairs(rows) do
        local profile=data.profiles[r[1]]
        if profile and (not class or profile[1]==class) then
          uses[#uses+1]={class=profile[1],spec=profile[2],slot=r[2],pre=r[3],raid=r[4]}
          for _,rank in ipairs({r[3],r[4]}) do if rank>0 then best=math.min(best,rank) end end
        end
      end
      if #uses>0 then out[#out+1]={item=item,key=maker.key,id=maker.id,recipe=maker.recipe,uses=uses,best=best} end
    end
  end
  table.sort(out,function(a,b)
    local unsureA,unsureB=a.recipe.unavailable==true,b.recipe.unavailable==true
    if unsureA~=unsureB then return unsureB end
    if a.best~=b.best then return a.best<b.best end
    return self:ItemName(a.item)<self:ItemName(b.item)
  end)
  return out
end

-- One row per class and slot: class (in its colour), talent trees, slot with the ranks.
local RANK_COLORS={"ffffd100","ffd0d0d0","ffd08a4a"}
local function rankText(label,rank)
  if rank<=0 then return nil end
  return "|cffa8a090"..label.."|r |c"..RANK_COLORS[math.min(rank,3)].."#"..rank.."|r"
end
local function bisRows(uses,limit)
  local groups,order={},{}
  for _,u in ipairs(uses) do
    local id=u.class.."|"..u.slot.."|"..u.pre.."|"..u.raid
    if not groups[id] then groups[id]={u=u,specs={}};order[#order+1]=id end
    table.insert(groups[id].specs,L(SPEC_NAMES[u.spec] or u.spec))
  end
  local rows={}
  for i,id in ipairs(order) do
    if limit and i>limit then
      rows[#rows+1]={"",string.format(L("+%d weitere"),#order-limit),""}
      break
    end
    local g=groups[id]
    local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[g.u.class]
    local name=className(g.u.class)
    if c and c.colorStr then name="|c"..c.colorStr..name.."|r" end
    local ranks={}
    ranks[#ranks+1]=rankText(L("Pre-Raid"),g.u.pre)
    ranks[#ranks+1]=rankText(L("Raid"),g.u.raid)
    rows[#rows+1]={name,table.concat(g.specs,", "),L(SLOT_NAMES[g.u.slot] or "?").."   "..table.concat(ranks,"  ")}
  end
  return rows
end

function CP:EndgameBiSCards()
  local cards={}
  local myClass
  if UnitClass then myClass=select(2,UnitClass("player")) end
  local all=self.db.ui.endgameBiSAll==true or not myClass
  local list=self:EndgameBiS(not all and myClass or nil)
  local buttons={
    {label=(all and "> " or "")..L("Alle Klassen"),action=function() CP.db.ui.endgameBiSAll=true;CP:Render() end},
    {label=(not all and "> " or "")..L("Meine Klasse"),action=function() CP.db.ui.endgameBiSAll=nil;CP:Render() end}}
  cards[#cards+1]={sectionHeader=true,title=string.format(L("%d herstellbare BiS-Teile"),#list),buttons=buttons}
  for _,row in ipairs(list) do
    cards[#cards+1]=recipeCard(self,row.key,row.id,row.recipe,nil,bisRows(row.uses,all and 6 or nil))
  end
  if #list==0 then
    cards[#cards+1]={title=L("Keine herstellbaren BiS-Teile"),detail=L("Für diese Klasse steht kein herstellbares Teil unter den besten drei eines Platzes."),color="blue"}
  end
  cards[#cards+1]={title=L("Woher die Ränge kommen"),detail=L("Die besten drei Teile je Platz und Talentbaum aus GearPilot (Daten von WoWSims Forever), Pre-Raid und mit Raid-Beute. Hier stehen die, die ein Beruf herstellt."),color="blue"}
  return cards
end

-- The wishlist of every profession on one page.
function CP:EndgameWishlistCards()
  local cards={}
  local current=self.db.view
  local any=false
  local all={"cooking","firstaid"}
  for i,key in ipairs(CRAFTING) do table.insert(all,i,key) end
  for _,key in ipairs(all) do
    if key~=current and next(self:Wishlist(key)) then
      any=true
      cards[#cards+1]={sectionHeader=true,title=professionName(key)}
      local own=self:WishlistCards(key)
      for i=2,#own do
        if own[i].sectionHeader then break end
        cards[#cards+1]=own[i]
      end
    end
  end
  if current then
    if any then cards[#cards+1]={sectionHeader=true,title=professionName(current)} end
    for i,c in ipairs(self:WishlistCards(current)) do
      if not (any and i==1) then cards[#cards+1]=c end
    end
  end
  return cards
end
