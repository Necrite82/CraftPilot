-- Cheapest skill path from the current skill to the training cap, point by point.
-- For every skill point the expected cost of each usable recipe is (cost of one craft at AH or vendor
-- prices) / (chance of a point at that skill: orange 100 %, yellow ~70 %, green ~35 %). What you already
-- own comes first: it is used up point by point and only the rest is bought, so seventy wool in your bags
-- beat a recipe whose materials you would have to buy. A spice from the vendor for the meat in your bank does
-- not change that, and every craft beyond the first one per point costs a little too, so five coppers saved are
-- no reason for thirty green crafts. With "/cpp mode value" own stock counts at its price instead.
-- A recipe still to learn adds its fee once, and is only taken when it saves more than it costs.
local _,CP=...
local L=CP.L
local CACHE_SECONDS=30
-- A recipe that is mostly yours may cost a quarter more than the purchase it replaces, and some copper on top.
local MOSTLY_OWN=1.25

local function now() return type(GetTime)=="function" and GetTime() or 0 end

-- Who on the account can make an item: this character (recipe learned) or a twink on the same realm and
-- faction whose profession skill reaches the recipe. Twinks' learned recipes are known from their last
-- visit to the profession window; without that, the skill is the best available hint.
function CP:ItemMakers(item)
  local out={}
  local index=self.BuildOutputIndex and self:BuildOutputIndex()[item]
  if not index then return out end
  local me=self.CurrentCharacter and self:CurrentCharacter()
  for _,entry in ipairs(index) do if not self:LongCooldown(entry.recipe) then
    local recipe=entry.recipe
    local need=recipe.learn or (recipe.colors and recipe.colors[1]) or 1
    local native=(self.db.recipes[entry.key] or {})[entry.id]
    if native and native.learned and not native.disabled then
      out[#out+1]={key=entry.key,id=entry.id,recipe=recipe}
    elseif me and self.db.ui.includeAlts~=false then
      for charKey,c in pairs(self.account and self.account.characters or {}) do
        local p=c.professions and c.professions[entry.key]
        local learned=c.learned and c.learned[entry.key]
        if charKey~=self.characterKey and p and self:SameHome(c,me) and (p.skill or 0)>=need
          and (not learned or learned[entry.id]) then
          out[#out+1]={key=entry.key,id=entry.id,recipe=recipe,alt=c.name or charKey,altSure=learned~=nil}
          break
        end
      end
    end
  end end
  return out
end

-- Price of one item: AH or vendor, or making it (two levels deep) when that is cheaper by at least 5 %.
-- Making it on a twink is noted in memo.notes, so the UI can say who should craft what.
-- 1.3.0: results are cached per depth (memo.byDepth[depth][item]); a price found near the depth limit (where
-- making it is not looked at any more) no longer replaces the full price of a later, shallower lookup.
-- memo[item] keeps the price at depth 0 for the price limits below. Cycles are cut with memo.visiting.
local function unitPrice(self,memo,item,depth)
  memo.byDepth=memo.byDepth or {}
  local cache=memo.byDepth[depth] or {};memo.byDepth[depth]=cache
  if cache[item]~=nil then return cache[item] or nil end
  memo.visiting=memo.visiting or {}
  if memo.visiting[item] then return nil end
  memo.visiting[item]=true
  local price=self:PlanPrice(item).price
  memo.items[item]=true
  if depth<2 then
    for _,maker in ipairs(self:ItemMakers(item)) do
      -- Only makers that are sure (own recipe, or a twink whose recipe list confirms it) count for the price.
      if not maker.alt or maker.altSure then
        local sum,known=0,true
        for mat,n in pairs(maker.recipe.mats or {}) do
          local p=type(n)=="number" and unitPrice(self,memo,mat,depth+1)
          if not p then known=false;break end
          sum=sum+p*n
        end
        local made=maker.recipe.count or maker.recipe.yield or 1
        if known and sum>0 and (not price or sum/made<price*0.95) then
          if maker.alt and price then memo.notes[item]={alt=maker.alt,sure=true,id=maker.id,key=maker.key,saving=price-sum/made} end
          price=sum/made
        end
      end
      if maker.alt and not maker.altSure and price then
        -- Unconfirmed twink recipe: only a hint ("open the profession once on X"), never in the price.
        memo.maybe=memo.maybe or {}
        memo.maybe[item]=memo.maybe[item] or {alt=maker.alt,id=maker.id,key=maker.key}
      end
    end
  end
  -- Nobody sells it and nobody of yours can make it yet, but you can learn to (bolts of cloth, bars).
  if not price and depth<2 and memo.key then
    for _,entry in ipairs(self:BuildOutputIndex()[item] or {}) do
      local native=(self.db.recipes[entry.key] or {})[entry.id]
      if entry.key==memo.key and not (native and native.learned) and not self:LongCooldown(entry.recipe) and self:CatalogSource(entry.key,entry.id,memo.target) then
        local sum,known=0,true
        for mat,n in pairs(entry.recipe.mats or {}) do
          local p=type(n)=="number" and unitPrice(self,memo,mat,depth+1)
          if not p then known=false;break end
          sum=sum+p*n
        end
        local made=sum/math.max(1,entry.recipe.count or entry.recipe.yield or 1)
        if known and sum>0 and (not price or made<price) then price=made;memo.learn[item]=entry end
      end
    end
  end
  memo.visiting[item]=nil
  cache[item]=price or false
  if depth==0 then memo[item]=price or false end
  return price
end
CP.UnitPriceForTest=unitPrice

-- What a vendor always pays for an item (0 when unknown). The only sale the skill path may count on:
-- whether the auction house buys 18 blunderbusses is anyone's guess.
function CP:ItemVendorValue(item)
  if type(item)~="number" then return 0 end
  local vendor=0
  if C_Item and type(C_Item.GetItemInfo)=="function" then
    local ok,sell=pcall(function() return select(11,C_Item.GetItemInfo(item)) end)
    if ok and type(sell)=="number" then vendor=sell end
  elseif type(GetItemInfo)=="function" then
    local ok,sell=pcall(function() return select(11,GetItemInfo(item)) end)
    if ok and type(sell)=="number" then vendor=sell end
  end
  return vendor
end

-- What one craft brings back when sold: AH minus the cut, or the vendor price, whichever is higher.
function CP:ItemSaleValue(item)
  if type(item)~="number" then return 0 end
  local d=self:PriceDetails(item)
  local cut=1-math.max(0,math.min(30,tonumber(self.db.ui.economyCut) or 5))/100
  local ah=d.auction and d.freshness~="stale" and d.auction*cut or 0
  return math.max(ah,self:ItemVendorValue(item))
end

-- Seconds of cooldown that make a craft useless for a series.
function CP:LongCooldown(recipe)
  return type(recipe)=="table" and (recipe.cooldown==true or (tonumber(recipe.cooldown) or 0)>60)
end

local NOTHING={}
local function materials(self,key,id,recipe)
  local native=(self.db.recipes[key] or {})[id]
  local out={}
  if native and type(native.mats)=="table" and #native.mats>0 then
    for _,mat in ipairs(native.mats) do if type(mat[1])=="number" then out[mat[1]]=(out[mat[1]] or 0)+mat[2] end end
  else
    for item,n in pairs(recipe and recipe.mats or {}) do if type(n)=="number" then out[item]=n end end
  end
  return out
end

function CP:AnyLearned(key)
  for _,r in pairs(self.db.recipes[key] or {}) do if r.learned then return true end end
  return false
end

-- How the recipe is obtained: learned already, or a trainer/vendor with fee and the skill to learn it at.
local function acquisition(self,key,id,recipe,target)
  local native=(self.db.recipes[key] or {})[id]
  -- A craft with a long cooldown (transmutes, Mooncloth) cannot be made in a row, learned or not.
  if self:LongCooldown(recipe) then return nil end
  if native and native.learned and not native.disabled then return {learned=true,fee=0,at=0} end
  if native and native.disabled then return nil end
  if not recipe or recipe.unavailable or recipe.twin or recipe.spec or recipe.rep then return nil end
  if recipe.item and (recipe.charLevel or recipe.reqLevel or 0)<=(type(UnitLevel)=="function" and UnitLevel("player") or 60)
    and ((self:ItemAvailability(recipe.item)) or 0)>0 then
    return {learned=false,fee=0,at=recipe.learn or 1,source="book",item=recipe.item}
  end
  -- Known from the start. Only asked for while the profession window has never been read; afterwards the list says it.
  for _,source in ipairs(not self:AnyLearned(key) and recipe.get or {}) do
    if source.kind=="start" then return {learned=false,fee=0,at=recipe.learn or 1,source="start"} end
  end
  local fee,_,eligible,at=self:TrainerRecipeFee(key,id,target)
  if eligible then
    return {learned=false,fee=fee,feeUnknown=fee==nil,at=at or recipe.learn or 1,source="trainer"}
  end
  local cheapest
  for _,vendor in ipairs(self:RecipeVendors(key,id)) do
    if not vendor.restricted and vendor.cost and (not cheapest or vendor.cost<cheapest.cost) then cheapest=vendor end
  end
  -- A world-drop recipe that is on the auction house right now (Auctionator price) is a buyable option too.
  local ah
  if recipe.item then
    local drop=false
    for _,source in ipairs(recipe.get or {}) do if source.kind=="drop" then drop=true end end
    local d=drop and not self:BuyingOff() and self:PriceDetails(recipe.item)
    if d and d.auction and d.freshness~="stale" then ah=d.auction end
  end
  if cheapest and (not ah or cheapest.cost<=ah) then return {learned=false,fee=cheapest.cost,at=recipe.learn or 1,source="vendor",vendor=cheapest} end
  if ah then return {learned=false,fee=ah,at=recipe.learn or 1,source="ah",item=recipe.item} end
  return nil
end

-- from/to default to the current skill and the training cap; "Plan erstellen" passes its own range.
function CP:CheapestPath(key,from,to)
  local record=self.db and self.db.professions[key]
  local prof=self.Data.professions[key]
  if not record or not prof or (prof.gathering and not prof.crafting) then return nil end
  local skill,target=from or record.skill or 0,to or record.cap or 0
  if target<=skill then return nil end
  local ui=self.db.ui
  local token=table.concat({key,skill,target,tostring(self.SkillPolicyToken and self:SkillPolicyToken()),tostring(ui.knownRecipesOnly),tostring(ui.noBuy),
    tostring(ui.preferReliableSkill),tostring(ui.countSales),tostring(ui.economyCut),tostring(ui.includeAlts),
    tostring(self.pathModeOverride or ""),tostring(ui.fewestTrips),
    tostring(ui.fastestSkill),tostring(ui.favorRate),tostring(ui.planAhead),tostring(self.db.mode),tostring(self.stockStamp or 0),
    tostring(self.db.includeBank),self.pathStockBusy and "plain" or tostring(self:ReservedByOthers(key))},":")
  self.pathCaches=self.pathCaches or {}
  local cache=self.pathCaches[token]
  if self.pathCache==nil then self.pathCaches={} ;cache=nil end
  if cache and now()-cache.at<CACHE_SECONDS then return cache.path end
  -- 1.3.0: three ways to compare – "cheap", "crafts" (fewest crafts), "trips" (learn only what is needed to go on).
  -- pathModeOverride is set by CompareRoutes for one calculation; otherwise the settings decide.
  local mode=self.pathModeOverride
  local reliable=ui.preferReliableSkill==true and mode==nil
  local fastest=(mode=="crafts") or (mode==nil and ui.fastestSkill==true)
  local fewTrips=(mode=="trips") or (mode==nil and ui.fewestTrips==true)

  local catalog=self:RecipeVendorCatalog(key)
  local recipes={}
  for id,r in pairs(catalog and catalog.recipes or {}) do recipes[id]=r end
  local ranges=self.SecondarySkillRanges and self.SecondarySkillRanges[key] or {}
  for id,native in pairs(self.db.recipes[key] or {}) do
    if not recipes[id] and native.learned and ranges[id] then recipes[id]={colors=ranges[id],name=native.name} end
  end

  local memo,candidates,unpriced={items={},notes={},learn={},key=not ui.knownRecipesOnly and key or nil,target=target},{},0
  -- Own stock of an item for this path. Projects ask for paths while the reservations are being added up; then the
  -- plain stock has to do.
  local stock,useStock={},self.db.mode~="value"
  local function owned(item)
    if not useStock then return 0 end
    if stock[item]==nil then
      if self.pathStockBusy then stock[item]=(self:ItemAvailability(item)) or 0
      else
        self.pathStockBusy=true
        local ok,n=pcall(self.AvailableForPlan,self,item,key)
        self.pathStockBusy=nil
        stock[item]=ok and n or (self:ItemAvailability(item)) or 0
      end
    end
    return stock[item]
  end
  -- What an own recipe makes from own raw materials (bolts from cloth, bars from ore).
  local ownMakers={}
  local function makers(item)
    if not ownMakers[item] then
      local list={}
      for _,maker in ipairs(useStock and self:ItemMakers(item) or {}) do if not maker.alt then list[#list+1]=maker end end
      ownMakers[item]=list
    end
    return ownMakers[item]
  end
  -- Take n of an item: from what is left, made from what is left, the rest bought. used collects what is taken;
  -- returns the money spent and the value of the own things used, or nil when the rest has no price. Own things
  -- nobody has a price for count as a silver each.
  local function take(used,item,n,price,depth)
    local value=0
    local worth=price or 100
    local have=math.min(n,math.max(0,owned(item)-(used[item] or 0)))
    if have>0 then used[item]=(used[item] or 0)+have;n=n-have;value=have*worth end
    if n>1e-9 and depth<2 then
      for _,maker in ipairs(makers(item)) do
        local yield=math.max(1,maker.recipe.count or maker.recipe.yield or 1)
        local runs=n/yield
        for mat,q in pairs(maker.recipe.mats or {}) do
          runs=type(q)=="number" and q>0 and math.min(runs,math.max(0,owned(mat)-(used[mat] or 0))/q) or 0
        end
        if runs>1e-9 then
          for mat,q in pairs(maker.recipe.mats) do used[mat]=(used[mat] or 0)+q*runs end
          n=n-runs*yield;value=value+runs*yield*worth
          if n<=1e-9 then break end
        end
      end
    end
    if n<=1e-9 then return 0,value end
    if not price then return nil end
    return n*price,value
  end
  -- Does any of it lie around here, as it is or as raw material?
  local function inStock(item)
    if owned(item)>0 then return true end
    for _,maker in ipairs(makers(item)) do
      local all=next(maker.recipe.mats or {})~=nil
      for mat in pairs(maker.recipe.mats or {}) do if owned(mat)<=0 then all=false;break end end
      if all then return true end
    end
    return false
  end
  -- The work of the crafts beyond one per point, in copper: next to nothing at skill 1, 35 per craft at 300, three
  -- times that when safe colours are preferred.
  local function work(crafts,k)
    return (crafts-1)*(5+k/10)*(reliable and 3 or 1)
  end
  -- One point with a recipe at skill k when `taken` is gone already: rank to compare, money spent, what it takes.
  -- Own things are not quite free (2 % of their value): they are spared when they are worth about 50 times the
  -- purchase, and of two recipes from stock the cheaper one goes first.
  local function point(c,k,taken)
    if not c.perPoint[k] then return nil end
    local crafts=1/c.chances[k]
    local weight=c.rank[k]/c.perPoint[k]
    if not c.fromStock then return c.rank[k]+work(crafts,k)*weight,c.perPoint[k],NOTHING end
    local used=setmetatable({},{__index=taken})
    local spent,value=0,0
    for item,n in pairs(c.mats) do
      local buy,own=take(used,item,n*crafts,c.unit[item] or nil,0)
      if not buy then return nil end
      spent=spent+buy;value=value+own
    end
    spent=math.max(0,spent-(c.sale or 0)*crafts)
    -- With everything at hand only "safe colours" minds the extra crafts.
    local effort=(spent>=1 or reliable) and work(crafts,k) or 0
    return (math.max(crafts,spent+value*.02)+effort)*weight,spent,used,value
  end
  for id,recipe in pairs(recipes) do
    local how=acquisition(self,key,id,recipe,target)
    if how and (how.learned or not self.db.ui.knownRecipesOnly) then
      local cost,known=0,true
      local mats,unit=materials(self,key,id,recipe),{}
      for item,n in pairs(mats) do
        local p=unitPrice(self,memo,item,0)
        unit[item]=p or false
        -- without a price it still works as long as your own stock lasts
        if not p then if owned(item)<=0 then known=false;break end
        else cost=cost+p*n end
      end
      if known and cost<=0 and next(mats) then cost=1 end
      local sale=0
      if known and cost>0 and ui.countSales then
        local native=(self.db.recipes[key] or {})[id]
        local out=recipe.makes or (native and native.outputItemID)
        sale=math.min(cost,self:ItemVendorValue(out)*(recipe.count or recipe.yield or 1))
      end
      if not known or cost<=0 then unpriced=unpriced+1
      else
        -- Never free: a craft that sells for more than it costs still counts one copper per point.
        local net=math.max(1,cost-sale)
        local perPoint,chances,rank={},{},{}
        for k=math.max(skill,how.at or 0),target-1 do
          local chance=self:RecipeChanceAt(key,id,recipe,k)
          if chance>0 and self:SkillPolicyAllows(key,id,recipe,k,chance) then
            perPoint[k]=net/chance;chances[k]=chance
            -- "Sichere Farben bevorzugen": green has to be over 25 % cheaper per point to win.
            rank[k]=(reliable and chance<.5) and perPoint[k]*1.25 or perPoint[k]
            -- "Schnellster Weg": fewer crafts first; a lower chance only wins when it is many times cheaper
            -- (orange 1×, yellow ~0.7 → ~8×, green ~0.35 → ~540×).
            if fastest then rank[k]=perPoint[k]*(1/chance)^6 end
          end
        end
        if next(perPoint) then
          local fromStock=false
          for item in pairs(mats) do if inStock(item) then fromStock=true;break end end
          candidates[#candidates+1]={id=id,name=self:RecipeName(key,id,recipe.name),cost=net,sale=sale,mats=mats,unit=unit,fromStock=fromStock,
            makes=type(recipe.makes)=="number" and recipe.makes or nil,units=math.max(1,recipe.count or recipe.yield or 1),perPoint=perPoint,chances=chances,rank=rank,
            guess=(recipe.guess and not how.learned or self:StationMissing(id)) or nil,
            learned=how.learned,fee=how.fee or 0,feeUnknown=how.feeUnknown,source=how.source,vendor=how.vendor,item=how.item,at=how.at}
        end
      end
    end
  end

  local outputs={}
  for _,c in ipairs(candidates) do if c.makes then outputs[c.makes]=true end end
  for _,c in ipairs(candidates) do for item in pairs(c.mats) do if outputs[item] then c.fromStock=true end end end

  -- Best recipe per point among an allowed set, stock used up on the way; ties go to the higher chance (fewer crafts).
  local ranks,spends={},{}
  -- later: item -> {[skill]=amount the steps from there on still need}; what a point makes for them is worth its price.
  local function solve(allowed,later)
    local pick,total,taken={},0,{}
    local given={}
    ranks,spends={},{}
    for k=skill,target-1 do
      local best,bestCost,bestSpent,bestUsed,bestValue
      local own,ownCost,ownSpent,ownUsed,ownValue
      for _,c in ipairs(allowed) do
        local v,spent,used,value
        if not c.guess then v,spent,used,value=point(c,k,taken) end
        value=value or 0
        local demand=v and later and c.makes and later[c.makes]
        if demand then
          local wanted=math.max(0,(demand[k+1] or 0)-(given[c.makes] or 0))
          local worth=math.min(wanted,c.units/c.chances[k])*(unitPrice(self,memo,c.makes,0) or 0)
          if worth>0 then v=math.max(1/c.chances[k]*.01,v-worth*c.rank[k]/c.perPoint[k]) end
        end
        if v and (not bestCost or v<bestCost*0.995 or (v<=bestCost*1.005 and c.chances[k]>best.chances[k])) then best,bestCost,bestSpent,bestUsed,bestValue=c,v,spent,used,value end
        if v and value>0 and value>=spent and (not ownCost or v<ownCost) then own,ownCost,ownSpent,ownUsed,ownValue=c,v,spent,used,value end
      end
      -- The meat is in the bank and only the spice is missing: that goes before a purchase from scratch.
      if own and best~=own and bestSpent>bestValue and ownCost<=bestCost*MOSTLY_OWN+25+k/2 and ownValue<=bestSpent*50 then
        best,bestCost,bestSpent,bestUsed=own,ownCost,ownSpent,ownUsed
      end
      -- No going back and forth between two recipes when it saves no money.
      local before=pick[k-1]
      if before and best and best~=before and not before.guess and not later then
        local v,spent,used=point(before,k,taken)
        if v and v<=bestCost*1.15 and spent<=bestSpent and before.chances[k]>=best.chances[k] then best,bestCost,bestSpent,bestUsed=before,v,spent,used end
      end
      -- a trainer nobody has confirmed, a tanning rack you do not have: only where nothing else goes on
      for _,c in ipairs(best and NOTHING or allowed) do
        local v,spent,used
        if c.guess then v,spent,used=point(c,k,taken) end
        if v and (not best or v<bestCost) then best,bestCost,bestSpent,bestUsed=c,v,spent,used end
      end
      if not best then return pick,total,k end
      pick[k]=best;ranks[k]=bestCost;spends[k]=bestSpent;total=total+bestSpent
      for item,n in pairs(bestUsed) do taken[item]=n end
      -- what this point makes is there for the next ones
      if best.makes then
        taken[best.makes]=(taken[best.makes] or 0)-best.units/best.chances[k]
        given[best.makes]=(given[best.makes] or 0)+best.units/best.chances[k]
      end
    end
    return pick,total,target
  end
  -- A recipe on its own from here on, with the whole stock for itself: how good it can be at best.
  local function alone(c)
    if c.solo then return c.solo,c.soloSpent end
    local solo,spentAt,taken={},{},{}
    for k=skill,target-1 do
      local v,spent,used=point(c,k,taken)
      if v then solo[k]=v;spentAt[k]=spent;for item,n in pairs(used) do taken[item]=n end end
    end
    c.solo,c.soloSpent=solo,spentAt
    return solo,spentAt
  end
  -- What a recipe can save on the way chosen so far. Your own things go to the points where they save the most, not
  -- to the first ones: another recipe may have used up its share by then.
  local function savings(c,upTo)
    local solo=alone(c)
    if not c.fresh then
      c.fresh,c.covers=solo,0
      if c.fromStock then
        c.fresh={}
        for k in pairs(solo) do c.fresh[k]=point(c,k,NOTHING) end
        for k,v in pairs(solo) do if v<=c.fresh[k]*1.005 then c.covers=c.covers+1 end end
      end
    end
    local gain,better=0,{}
    for k=skill,upTo-1 do
      local now=ranks[k]
      if solo[k] and now then
        local bought=c.fromStock and c.rank[k] or solo[k]
        local plain=bought<now*.995 and now-bought or 0
        gain=gain+plain
        if c.fromStock and c.fresh[k]<now*.995 and now-c.fresh[k]>plain then better[#better+1]=now-c.fresh[k]-plain end
      end
    end
    table.sort(better,function(a,b) return a>b end)
    for i=1,math.min(c.covers,#better) do gain=gain+better[i] end
    return gain-c.fee
  end
  local allowed={}
  local pending={}
  for _,c in ipairs(candidates) do if c.learned and not c.guess then allowed[#allowed+1]=c elseif not c.feeUnknown then pending[#pending+1]=c end end
  table.sort(pending,function(a,b) return a.id<b.id end)
  local pick,total,reached=solve(allowed)
  local fees=0
  -- First get as far as possible: where no known recipe goes on, learn the one that is cheapest per point it opens up,
  -- its fee included. Then learn what pays for its own fee.
  local rejected={}
  for _=1,90 do
    local bestScore,bestIndex,extends
    local least=0
    for k=skill,reached-1 do least=math.min(100,least+ranks[k]*.001) end
    for i,c in ipairs(pending) do
      local solo=alone(c)
      if reached<target and solo[reached] then
        local span,cost=0,c.fee
        for k=reached,target-1 do if not solo[k] then break end;span=span+1;cost=cost+solo[k] end
        -- few trips: the longest stretch, and of equally long ones the cheapest
        local score=fewTrips and -span+math.min(.999,cost/span/1e8) or cost/span
        -- only assumed to be taught somewhere: the last way out, not a reason to travel
        if c.guess then score=score+1e12 end
        if not extends or score<bestScore then bestScore,bestIndex,extends=score,i,true end
      elseif reached>=target and not fewTrips and not c.guess then
        local gain=savings(c,reached)
        if gain>least and (not bestScore or gain>bestScore) then bestScore,bestIndex=gain,i end
      end
    end
    if not bestIndex then break end
    local c=table.remove(pending,bestIndex)
    local before,beforeTotal,beforeRanks,beforeSpends=pick,0,ranks,spends
    for k=skill,reached-1 do beforeTotal=beforeTotal+(ranks[k] or 0) end
    allowed[#allowed+1]=c
    local was=reached
    pick,total,reached=solve(allowed)
    if not extends then
      -- The stock can only be used once: keep the recipe only when the whole way really gets cheaper.
      local after=c.fee
      for k=skill,reached-1 do after=after+(ranks[k] or 0) end
      if reached<was or after>=beforeTotal then
        allowed[#allowed]=nil;rejected[#rejected+1]=c
        pick,reached,ranks,spends=before,was,beforeRanks,beforeSpends
        total=0;for k=skill,reached-1 do total=total+(spends[k] or 0) end
      elseif #rejected>0 then
        -- the way looks different now: what did not pay off before may do so next to this one
        for _,r in ipairs(rejected) do pending[#pending+1]=r end
        rejected={}
      end
    elseif #rejected>0 then
      for _,r in ipairs(rejected) do pending[#pending+1]=r end
      rejected={}
    end
  end
  -- The way on may have been cut off at a point nothing reaches; what pays for itself before that still counts.
  if reached<target and not fewTrips then
    for _=1,12 do
      local bestGain,bestIndex
      for i,c in ipairs(pending) do
        local gain=savings(c,reached)
        if gain>0 and not c.guess and (not bestGain or gain>bestGain) then bestGain,bestIndex=gain,i end
      end
      if not bestIndex then break end
      allowed[#allowed+1]=table.remove(pending,bestIndex)
      pick,total,reached=solve(allowed)
    end
  end

  -- Looking ahead: a step whose product later steps need is worth more than its point. Tried on the finished way, also
  -- with recipes that did not pay off by themselves, and only kept when the whole way gets cheaper.
  if self.db.ui.planAhead~=false and not fastest and not fewTrips then
    local function whole(way,sum)
      local seen={}
      for k=skill,reached-1 do local c=way[k];if not c.learned and not seen[c.id] then seen[c.id]=true;sum=sum+c.fee end end
      return sum
    end
    local function demands()
      local out={}
      for k=reached-1,skill,-1 do
        for item,q in pairs(pick[k].mats) do
          if outputs[item] then out[item]=out[item] or {};out[item].at=out[item].at or {};out[item].at[k]=(out[item].at[k] or 0)+q/pick[k].chances[k] end
        end
      end
      for _,d in pairs(out) do local sum=0;for k=reached-1,skill,-1 do sum=sum+(d.at[k] or 0);d[k]=sum end end
      return out
    end
    for _=1,2 do
      local later=demands()
      if not next(later) then break end
      local extra={}
      for _,list in ipairs({pending,rejected}) do for _,c in ipairs(list) do if c.makes and later[c.makes] and not c.guess then extra[#extra+1]=c end end end
      table.sort(extra,function(a,b) if a.fee~=b.fee then return a.fee<b.fee end return a.id<b.id end)
      local best,better=whole(pick,total),false
      for i=0,math.min(6,#extra) do
        if i>0 then allowed[#allowed+1]=extra[i] end
        local keepRanks,keepSpends=ranks,spends
        local way,sum,far=solve(allowed,later)
        local cost=far==reached and whole(way,sum)
        if cost and cost<best*.995-1e-9 then pick,total,best,better=way,sum,cost,true
        else ranks,spends=keepRanks,keepSpends;if i>0 then allowed[#allowed]=nil end end
      end
      if not better then break end
    end
  end

  -- One bolt, one pair of trousers, one bolt again: craft them in two blocks where that costs no more.
  local function replay(way)
    local taken,sum,money,seen={},0,{},{}
    for k=skill,reached-1 do
      local c=way[k]
      local v,spent,used=point(c,k,taken)
      if not v then return nil end
      money[k]=spent;sum=sum+spent
      if not c.learned and not seen[c.id] then seen[c.id]=true;sum=sum+c.fee end
      for item,n in pairs(used) do taken[item]=n end
      if c.makes then taken[c.makes]=(taken[c.makes] or 0)-c.units/c.chances[k] end
    end
    return sum,money
  end
  local function blocks()
    local tries,from=0,skill
    local best,money
    while from<reached and tries<40 do
      -- the longest stretch from here with two recipes
      local a,b,to,switches=pick[from],nil,from+1,0
      while to<reached do
        local c=pick[to]
        if c~=a then if not b then b=c elseif c~=b then break end end
        if c~=pick[to-1] then switches=switches+1 end
        to=to+1
      end
      if switches<3 or a.guess or b.guess then
        from=from+1
        while from<to and pick[from]==a do from=from+1 end
      else
        if not best then best,money=replay(pick);if not best then return end end
        local count=0;for k=from,to-1 do if pick[k]==a then count=count+1 end end
        local len=to-from
        local better
        for _,pair in ipairs({{a,b,count},{b,a,len-count}}) do
          local tried={}
          for _,n in ipairs({pair[3],math.floor(len*.25),math.floor(len*.5),math.floor(len*.75),len}) do
            if n>0 and not tried[n] then
              tried[n]=true
              local way,fits={},true
              for k=skill,reached-1 do way[k]=pick[k] end
              for k=from,to-1 do way[k]=k<from+n and pair[1] or pair[2];if not way[k].chances[k] then fits=false;break end end
              if fits then
                tries=tries+1
                local sum,spent=replay(way)
                if sum and sum<=(better and better.sum or best*1.01+switches*5) then better={sum=sum,money=spent,way=way} end
              end
            end
          end
        end
        if better then pick,best,money=better.way,better.sum,better.money end
        from=to
      end
    end
    if best then spends=money;total=0;for k=skill,reached-1 do total=total+(money[k] or 0) end end
  end
  blocks()

  local segments={}
  for k=skill,reached-1 do
    local c=pick[k]
    local last=segments[#segments]
    if last and last.id==c.id then
      last.last=k+1;last.expected=last.expected+1/c.chances[k];last.cost=last.cost+spends[k]
    else
      segments[#segments+1]={id=c.id,name=c.name,first=k,last=k+1,expected=1/c.chances[k],cost=spends[k],
        learned=c.learned,fee=c.learned and 0 or c.fee,source=c.source,vendor=c.vendor,item=c.item,at=c.at,sale=c.sale,color=self:ReferenceDifficulty(
          (self:RecipeRangeData(key,c.id)),k)}
    end
  end
  -- Count each learned-on-the-way fee once, only for recipes the final path really uses.
  fees=0
  local charged={}
  for _,s in ipairs(segments) do
    s.crafts=math.max(1,math.ceil(s.expected-1e-9))
    if not s.learned and not charged[s.id] then charged[s.id]=true;fees=fees+(s.fee or 0) else s.again=not s.learned end
  end
  -- What the way really takes, step after step: products of earlier steps first, then your own things (also as raw
  -- material), the rest bought. Projects reserve and buy exactly this.
  local needs={}
  local farmOnly,cash,learned=self:BuyingOff(),0,{}
  do
    local use,made,buy={},{},{}
    local kinds={}
    local function kindOf(item)
      if not kinds[item] then kinds[item]={self:SupplyKind(item,key)} end
      return kinds[item][1],kinds[item][2]
    end
    local function left(item) return math.max(0,owned(item)+(made[item] or 0)-(use[item] or 0)) end
    local function draw(item,n,depth)
      local have=math.min(n,left(item))
      use[item]=(use[item] or 0)+have;n=n-have
      for _,maker in ipairs(n>1e-9 and makers(item) or {}) do
        local yield=math.max(1,maker.recipe.count or maker.recipe.yield or 1)
        local runs=n/yield
        for mat,q in pairs(maker.recipe.mats or {}) do runs=type(q)=="number" and q>0 and math.min(runs,left(mat)/q) or 0 end
        if runs>1e-9 then
          for mat,q in pairs(maker.recipe.mats) do use[mat]=(use[mat] or 0)+q*runs end
          n=n-runs*yield
        end
        if n<=1e-9 then break end
      end
      -- Bought nowhere: down to the cloth, ore or hide it is made from.
      if n>1e-9 and farmOnly and (depth or 0)<4 then
        local kind,maker=kindOf(item)
        if kind=="make" then
          if not maker.alt and not ((self.db.recipes[maker.key] or {})[maker.id] or {}).learned then learned[maker.id]=maker end
          for mat,q in pairs(maker.mats) do draw(mat,q*n/math.max(1,maker.yield),(depth or 0)+1) end
          return
        end
        if kind=="vendor" then cash=cash+n*self:PlanPrice(item).price end
      end
      if n>1e-9 then buy[item]=(buy[item] or 0)+n end
    end
    for k=skill,reached-1 do
      local c=pick[k]
      local crafts=1/c.chances[k]
      for item,q in pairs(c.mats) do draw(item,q*crafts) end
      local recipe=recipes[c.id]
      if type(recipe.makes)=="number" then made[recipe.makes]=(made[recipe.makes] or 0)+crafts*math.max(1,recipe.count or recipe.yield or 1) end
    end
    for item,n in pairs(use) do local own=n-(made[item] or 0);if own>1e-9 then needs[item]=own end end
    for item,n in pairs(buy) do
      needs[item]=(needs[item] or 0)+n
      local entry=memo.learn[item]
      if entry and not charged[entry.id] then
        charged[entry.id]=true
        fees=fees+((self:TrainerRecipeFee(entry.key,entry.id,target)) or 0)
      end
    end
  end
  for id,maker in pairs(learned) do
    if not charged[id] then charged[id]=true;fees=fees+((self:TrainerRecipeFee(maker.key,id,target)) or 0) end
  end
  -- What farming is worth decides between recipes, but nobody pays it.
  if farmOnly then total=cash end
  local perPointNow,optionsNow,ownNow={},{},{}
  for _,c in ipairs(candidates) do
    local _,spentNow=alone(c)
    local now=spentNow[skill]
    perPointNow[c.id]=now
    local _,buy,_,value=point(c,skill,NOTHING)
    local own=now~=nil and (value or 0)>0 and value>=buy
    if now then
      -- a fee to learn it, spread over the points the recipe can give from here
      local span=0;for _ in pairs(c.perPoint) do span=span+1 end
      optionsNow[#optionsNow+1]={id=c.id,name=c.name,perPoint=now+(c.learned and 0 or (c.fee or 0)/math.max(1,span)),
        chance=c.chances[skill],learned=c.learned,fee=c.fee,source=c.source,own=own}
      if own then ownNow[c.id]=true end
    end
  end
  table.sort(optionsNow,function(a,b) return a.perPoint<b.perPoint end)
  -- Materials the chosen path really uses, for the price age check and a targeted AH scan.
  local used={}
  local function addItem(item,depth)
    if used[item] or depth>2 then return end
    used[item]=true
    local note=memo.notes[item]
    for _,maker in ipairs(note and self:ItemMakers(item) or {}) do
      if maker.id==note.id then for mat in pairs(maker.recipe.mats or {}) do addItem(mat,depth+1) end end
    end
  end
  local altCrafts={}
  local quantities={}
  for _,s in ipairs(segments) do
    local recipe=recipes[s.id]
    for item,q in pairs(materials(self,key,s.id,recipe)) do
      addItem(item,0)
      if type(q)=="number" then quantities[item]=(quantities[item] or 0)+q*(s.expected or 0) end
    end
  end
  for item in pairs(used) do
    local note=memo.notes[item]
    if note then altCrafts[#altCrafts+1]={item=item,alt=note.alt,sure=note.sure,id=note.id,key=note.key,saving=note.saving} end
  end
  table.sort(altCrafts,function(a,b) return a.saving>b.saving end)
  local priceItems={}
  for item in pairs(used) do priceItems[#priceItems+1]=item end
  table.sort(priceItems)
  -- Price limits: how much more a material may cost before the next best recipe wins at some point.
  -- perPoint = (cost - sale) / chance, so one copper more per item adds quantity / chance per point.
  local priceLimits={}
  for k=skill,reached-1 do
    local c=pick[k]
    local alt,altC
    for _,o in ipairs(allowed) do
      local v=o.rank[k]
      if o~=c and v and (not alt or v<alt) then alt,altC=v,o end
    end
    if alt then
      local gap=math.max(0,alt-c.rank[k])
      local factor=(reliable and c.chances[k]<.5) and 1.25 or 1
      for item,q in pairs(materials(self,key,c.id,recipes[c.id])) do
        local p=memo[item]
        if type(p)=="number" and type(q)=="number" and q>0 then
          local limit=p+gap*c.chances[k]/(q*factor)
          local current=priceLimits[item]
          if not current or limit<current.price then priceLimits[item]={price=limit,alt=altC.name,recipe=c.name,at=k} end
        end
      end
    end
  end
  local path={key=key,from=skill,target=target,reached=reached,segments=segments,total=total+fees,fees=fees,farmOnly=farmOnly or nil,
    unpriced=unpriced,perPointNow=perPointNow,optionsNow=optionsNow,ownNow=ownNow,priceItems=priceItems,altCrafts=altCrafts,priceLimits=priceLimits,quantities=quantities,needs=needs,maybeAlts=memo.maybe}
  self.pathCache=true
  for old,entry in pairs(self.pathCaches) do if now()-entry.at>=CACHE_SECONDS then self.pathCaches[old]=nil end end
  self.pathCaches[token]={at=now(),path=path}
  if not self.pathStockBusy then self.lastPathByKey=self.lastPathByKey or {};self.lastPathByKey[key]=path end
  return path
end

-- Market cost per expected point at the current skill, as used by the path (nil when not priced).
function CP:PathPointCost(key,id)
  local path=self:CheapestPath(key)
  return path and path.perPointNow[id]
end

function CP:PathSummaryLines(path)
  local lines={}
  for _,s in ipairs(path.segments) do
    lines[#lines+1]=string.format(L("Skill %d–%d: ca. %d× %s"),s.first,s.last,s.crafts,s.name)
      ..((s.learned or s.again) and "" or (" · "..L("lernen")..(s.fee>0 and (" "..self:FormatCostMoney(s.fee)) or "")))
      ..(s.source=="ah" and (" · "..L("Rezept im AH")) or "")
      ..(path.farmOnly and "" or "  ·  "..self:FormatCostMoney(s.cost+(s.again and 0 or s.fee or 0)))
  end
  lines[#lines+1]=string.format(L("Gesamt bis %d: ca. %s"),path.reached,self:FormatCostMoney(path.total))
  for i,c in ipairs(path.altCrafts or {}) do
    if i<=3 then lines[#lines+1]=string.format(L("%s: %s kann es herstellen · spart ca. %s je Stück"),self:ItemName(c.item),c.alt,self:FormatCostMoney(c.saving)) end
  end
  if self.db.ui.countSales then lines[#lines+1]=L("Händlererlös der hergestellten Dinge ist abgezogen.") end
  local p=path.priceItems and self:PriceSummary(path.priceItems)
  if p and p.stale>0 then lines[#lines+1]=string.format(L("%d Preise älter als 3 Tage · am AH neu scannen."),p.stale) end
  if path.reached<path.target then lines[#lines+1]=string.format(L("Ab %d fehlen Preise oder Rezepte für einen sicheren Weg."),path.reached) end
  if path.unpriced>0 then lines[#lines+1]=string.format(L("%d Rezepte ohne vollständige Preise nicht verglichen · AH scannen."),path.unpriced) end
  return lines
end

-- The path as a readable tooltip: one row per stretch (skill range and recipe left, cost right), learning
-- on its own indented row, the total, then notes. Rows: {left, right, color} or {left, color, wrap=true}.
local SOURCE_TEXT={start=L("Mit dem Beruf erlernt"),book=L("liegt bereit: Rezept lernen"),trainer=L("beim Lehrer lernen"),vendor=L("beim Händler kaufen"),ah=L("im AH kaufen")}
function CP:PathTooltip(path)
  local rows={}
  local farm=path.farmOnly
  local white,grey,gold,learn={1,1,1},{.65,.68,.72},{1,.82,.30},{.55,.80,1}
  local nextLearn=self:NextLearnStep(path)
  if nextLearn then
    rows[#rows+1]={left=string.format(L("Als Nächstes lernen: %s ab Skill %d"),nextLearn.name,nextLearn.first),color=learn,wrap=true}
    rows[#rows+1]={left=" "}
  end
  for _,s in ipairs(path.segments) do
    rows[#rows+1]={left=string.format("%d–%d   %d× %s",s.first,s.last,s.crafts,s.name),right=farm and "" or self:FormatCostMoney(s.cost),color=white}
    if not s.learned and not s.again then
      rows[#rows+1]={left="      "..(SOURCE_TEXT[s.source] or L("lernen")),right=(s.fee or 0)>0 and self:FormatCostMoney(s.fee) or "",color=learn}
    end
  end
  rows[#rows+1]={left=" "}
  rows[#rows+1]={left=string.format(farm and L("Händler und Lehrer bis Skill %d") or L("Gesamt bis Skill %d"),path.reached),right=self:FormatCostMoney(path.total),color=gold}
  local notes={}
  if farm and path.reached<path.target then notes[#notes+1]=string.format(L("Ab %d geht es ohne Zukauf nicht weiter."),path.reached)
  elseif path.reached<path.target then notes[#notes+1]=string.format(L("Ab %d fehlen Preise oder Rezepte für einen sicheren Weg."),path.reached) end
  for i,c in ipairs(path.altCrafts or {}) do
    if i<=3 then notes[#notes+1]=string.format(L("%s: %s kann es herstellen · spart ca. %s je Stück"),self:ItemName(c.item),c.alt,self:FormatCostMoney(c.saving)) end
  end
  if self.db.ui.countSales then notes[#notes+1]=L("Händlererlös der hergestellten Dinge ist abgezogen.") end
  local p=not farm and path.priceItems and self:PriceSummary(path.priceItems)
  if p and p.stale>0 then notes[#notes+1]=string.format(L("%d Preise älter als 3 Tage · am AH neu scannen."),p.stale) end
  if path.unpriced>0 and not farm then notes[#notes+1]=string.format(L("%d Rezepte ohne vollständige Preise nicht verglichen · AH scannen."),path.unpriced) end
  if #notes>0 then rows[#rows+1]={left=" "} end
  for _,n in ipairs(notes) do rows[#rows+1]={left=n,color=grey,wrap=true} end
  return rows
end

-- The next recipe the path learns: shown ahead, so the trainer or vendor visit can be planned in time.
function CP:NextLearnStep(path)
  for _,s in ipairs(path and path.segments or {}) do
    if not s.learned then return s end
  end
end

-- 1.3.0: "Why this recipe?" – the chosen one next to the two best alternatives at the current skill:
-- cost per point (learning fee spread in), skill chance, learning fee, and whether the result is used later.
function CP:WhyRecipe(key,id)
  local path=self:CheapestPath(key)
  if not path or not path.optionsNow then return nil end
  local list={}
  for _,o in ipairs(path.optionsNow) do list[#list+1]=o end
  table.sort(list,function(a,b) return a.perPoint<b.perPoint end)
  local chosen,others=nil,{}
  for _,o in ipairs(list) do
    if o.id==id then chosen=o elseif #others<2 then others[#others+1]=o end
  end
  if not chosen then return nil end
  local function row(o)
    local recipe=(self:Catalog(key) or {recipes={}}).recipes[o.id]
    local makes=recipe and recipe.makes
    return {id=o.id,name=o.name,perPoint=o.perPoint,chance=o.chance or 0,fee=(not o.learned) and (o.fee or 0) or 0,
      learned=o.learned,own=o.own,usedLater=makes and path.quantities and (path.quantities[makes] or 0)>0 or false}
  end
  local out={chosen=row(chosen),others={}}
  for _,o in ipairs(others) do out.others[#out.others+1]=row(o) end
  return out
end

function CP:WhyRecipeLines(key,id)
  local why=self:WhyRecipe(key,id)
  if not why then return nil end
  local function line(r,mark)
    local parts={string.format(L("Chance %d%%"),math.floor(r.chance*100+.5))}
    if r.perPoint<1 then table.insert(parts,1,L("aus deinem Vorrat"))
    elseif not self:BuyingOff() then table.insert(parts,1,string.format(L("%s je Punkt"),self:FormatCostMoney(math.floor(r.perPoint)))) end
    if r.own and r.perPoint>=1 then parts[#parts+1]=L("das meiste hast du") end
    if r.fee>0 then parts[#parts+1]=L("lernen ")..self:FormatCostMoney(r.fee) end
    if r.usedLater then parts[#parts+1]=L("Ergebnis später gebraucht") end
    return {left=mark..r.name,right=table.concat(parts," · ")}
  end
  local rows={{left=L("Warum dieses Rezept?"),color={1,.82,.30}},line(why.chosen,"> ")}
  for _,r in ipairs(why.others) do rows[#rows+1]=line(r,"   ") end
  rows[#rows+1]={left=" "}
  return rows
end

-- 1.3.0: budget with a reserve. Yellow and green recipes need a varying number of crafts: per point the crafts
-- follow a geometric distribution (variance (1-p)/p²). The reserve covers about 9 of 10 runs (1.28 σ).
function CP:PathReserve(path)
  if not path or not path.segments or path.farmOnly then return 0 end
  local variance=0
  for _,s in ipairs(path.segments) do
    local points=math.max(0,(s.last or 0)-(s.first or 0))
    local expected=s.expected or s.crafts or 0
    if points>0 and expected>0 and (s.cost or 0)>0 then
      local p=math.min(1,points/expected)
      local perCraft=s.cost/expected
      variance=variance+perCraft*perCraft*points*(1-p)/(p*p)
    end
  end
  return math.floor(1.28*math.sqrt(variance)+.5)
end

-- 1.3.0: what a scan changed. Before the new prices are used, the current path is remembered; afterwards the new
-- one is compared: cost difference, recipes swapped, extra or fewer trainer/vendor visits.
local function snapshot(path)
  if not path then return nil end
  local ids,visits={},0
  for _,s in ipairs(path.segments or {}) do ids[s.id]=s.name;if not s.learned then visits=visits+1 end end
  return {total=path.total,reached=path.reached,ids=ids,visits=visits}
end
function CP:PathChange(before,after)
  if not before or not after then return nil end
  local added,removed={},{}
  for id,name in pairs(after.ids) do if not before.ids[id] then added[#added+1]=name end end
  for id,name in pairs(before.ids) do if not after.ids[id] then removed[#removed+1]=name end end
  table.sort(added);table.sort(removed)
  local diff=(after.total or 0)-(before.total or 0)
  if #added==0 and #removed==0 and math.abs(diff)<100 then return nil end
  return {diff=diff,added=added,removed=removed,visits=after.visits-before.visits}
end
function CP:PathChangeText(change)
  if not change then return nil end
  local parts={}
  if change.diff<=-100 then parts[#parts+1]=string.format(L("spart ca. %s"),self:FormatCostMoney(-change.diff))
  elseif change.diff>=100 then parts[#parts+1]=string.format(L("kostet ca. %s mehr"),self:FormatCostMoney(change.diff)) end
  if #change.added>0 then parts[#parts+1]=L("neu: ")..table.concat(change.added,", ") end
  if #change.removed>0 then parts[#parts+1]=L("entfällt: ")..table.concat(change.removed,", ") end
  if change.visits>0 then parts[#parts+1]=string.format(L("%d Lehrer-/Händlerbesuch(e) mehr"),change.visits)
  elseif change.visits<0 then parts[#parts+1]=string.format(L("%d Lehrer-/Händlerbesuch(e) weniger"),-change.visits) end
  return L("Nach dem Scan: neue Route ")..table.concat(parts," · ")
end
-- Called when the auction data changed (Auctionator scan): remember, recompute, compare, tell.
function CP:ComparePathAfterScan()
  local key=self.db and self.db.view
  if not key or not self.CheapestPath then return nil end
  -- The last path computed with the old prices (even if its cache has expired meanwhile).
  local before=snapshot((self.lastPathByKey or {})[key] or self:CheapestPath(key))
  self.pathCache=nil
  local after=snapshot(self:CheapestPath(key))
  local change=self:PathChange(before,after)
  local text=self:PathChangeText(change)
  self.lastPathChange=text and {key=key,text=text,at=type(time)=="function" and time() or 0} or nil
  if text then self:Say(text) end
  return change
end

-- 1.3.0: compare three ways side by side. Each: what you buy, learning fees, number of crafts and visits
-- (the trainer counts once, each vendor once, the AH once).
local MODES={{key="cheap",label="Wenig Gold"},{key="crafts",label="Wenig Herstellungen"},{key="trips",label="Wenig Wege"}}
function CP:RouteSummary(key,path)
  if not path then return nil end
  local crafts,stops,places=0,0,{}
  for _,s in ipairs(path.segments or {}) do
    crafts=crafts+(s.crafts or 0)
    if not s.learned then
      local t=self.LearnTarget and self:LearnTarget(key,s.id)
      local place=t and (t.kind=="trainer" and "trainer" or (t.kind=="ah" and "ah" or (t.name or "?"))) or ("?"..s.id)
      if not places[place] then places[place]=true;stops=stops+1 end
    end
  end
  return {total=path.total or 0,fees=path.fees or 0,buy=(path.total or 0)-(path.fees or 0),crafts=crafts,stops=stops,reached=path.reached,first=path.segments and path.segments[1]}
end
function CP:CompareRoutes(key,first,last)
  local out={}
  for _,m in ipairs(MODES) do
    self.pathModeOverride=m.key
    local ok,path=pcall(self.CheapestPath,self,key,first,last)
    self.pathModeOverride=nil
    local summary=ok and self:RouteSummary(key,path)
    if summary then summary.mode=m.key;summary.label=L(m.label);out[#out+1]=summary end
  end
  return out
end
function CP:CurrentRouteMode()
  local ui=self.db.ui
  if ui.fewestTrips then return "trips" elseif ui.fastestSkill then return "crafts" end
  return "cheap"
end
function CP:UseRouteMode(mode)
  local ui=self.db.ui
  ui.fastestSkill=mode=="crafts"
  ui.fewestTrips=mode=="trips"
  if self.RefreshPlans then self:RefreshPlans() end
  if self.Render then self:Render() end
end
function CP:RouteCompareCards(key,first,last)
  if self:BuyingOff() then return {} end
  local record=self.db.professions[key] or {}
  first,last=first or record.skill or 0,last or record.cap or 0
  local routes=self:CompareRoutes(key,first,last)
  if #routes<2 then return {} end
  local current=self:CurrentRouteMode()
  local baseline
  for _,r in ipairs(routes) do if r.mode==current and r.reached==last then baseline=r;break end end
  local cards={{sectionHeader=true,title=string.format(L("WEGE VERGLEICHEN · SKILL %d–%d"),first,last)}}
  for _,r in ipairs(routes) do
    local mode=r.mode
    local detail=string.format(self.db.mode~="value" and L("Zukauf %s · Lernen %s · %d Herstellungen · %d Lernwege") or L("Materialwert %s · Lernen %s · %d Herstellungen · %d Lernwege"),
      self:FormatCostMoney(math.max(0,r.buy)),self:FormatCostMoney(r.fees),r.crafts,r.stops)
    if (r.reached or 0)<last then
      detail=detail.."\n"..string.format(L("reicht bis %d"),r.reached or first)
    elseif baseline and baseline~=r then
      local cost=r.total-baseline.total
      detail=detail.."\n"..string.format(L("Gegenüber aktiv: %s · %+d Herstellungen · %+d Lernwege"),
        (cost<0 and "−" or "+")..self:FormatCostMoney(math.abs(cost)),r.crafts-baseline.crafts,r.stops-baseline.stops)
    end
    cards[#cards+1]={title=r.label..": "..self:FormatCostMoney(r.total),detail=detail,
      footer=mode==current and L("Aktiv") or L("Klick: diesen Weg nutzen"),color=mode==current and "gold" or "blue",grid=true,
      action=function() CP:UseRouteMode(mode) end}
  end
  return cards
end
