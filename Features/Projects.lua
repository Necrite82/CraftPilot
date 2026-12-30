-- 1.3.0: production projects. One flow instead of separate lists, e.g. "Engineering to 225, then 20 bombs and two
-- scopes". Steps are skill goals or items to make; materials are planned together with intermediates one level
-- down (bars you can smelt yourself are made, not bought), stock is shared with the other plans through the
-- reservation (owner "project"). Progress and the next step survive logout. Existing plans stay as they are.
local _,CP=...
local L=CP.L
local D=CP.Data

local function profName(key) return (D.professions[key] or {}).name or key end

function CP:Projects()
  self.db.projects=type(self.db.projects)=="table" and self.db.projects or {}
  return self.db.projects
end
function CP:ActiveProject()
  local list=self:Projects()
  for _,p in ipairs(list) do if p.id==self.db.activeProject then return p end end
  return list[1]
end
function CP:CreateProject(name)
  local list=self:Projects()
  self.db.projectSeq=(self.db.projectSeq or 0)+1
  local p={id=self.db.projectSeq,name=name or string.format(L("Projekt %d"),self.db.projectSeq),steps={}}
  list[#list+1]=p
  self.db.activeProject=p.id
  self:InvalidateReservations()
  return p
end
function CP:DeleteProject(id)
  local list=self:Projects()
  for i,p in ipairs(list) do if p.id==id then table.remove(list,i);break end end
  if self.db.activeProject==id then self.db.activeProject=list[1] and list[1].id or nil end
  self:InvalidateReservations()
end
function CP:AddProjectSkill(project,key,target)
  self:InvalidateReservations()
  for _,s in ipairs(project.steps) do
    if s.type=="skill" and s.key==key then s.target=math.max(s.target,target);return end
  end
  project.steps[#project.steps+1]={type="skill",key=key,target=target}
end
-- Item step: which recipe makes it (own learned first, else any), how many.
function CP:AddProjectItem(project,item,count,key,id)
  if not key then
    for _,p in ipairs(self.ItemProducers and self:ItemProducers(item) or {}) do
      local native=(self.db.recipes[p.key] or {})[p.id]
      if native and native.learned then key,id=p.key,p.id;break end
      key,id=key or p.key,id or p.id
    end
  end
  for _,s in ipairs(project.steps) do
    if s.type=="item" and s.item==item then s.count=s.count+(count or 1);self:InvalidateReservations();return s end
  end
  local step={type="item",item=item,count=count or 1,key=key,id=id}
  project.steps[#project.steps+1]=step
  self:InvalidateReservations()
  return step
end
function CP:RemoveProjectStep(project,index)
  table.remove(project.steps,index)
  self:InvalidateReservations()
end

function CP:SetProjectItemQuantity(project,step,count)
  count=tonumber(count)
  if not count or count<1 or count>9999 or count~=math.floor(count) then return false end
  for _,p in ipairs(self:Projects()) do
    if p==project then
      for _,entry in ipairs(p.steps) do
        if entry==step and entry.type=="item" then
          step.count=count
          self:InvalidateReservations()
          return true
        end
      end
      break
    end
  end
  return false
end

local function showProjectDialog(self,title,detail,quantity,apply)
  local f=self.projectDialog
  if not f then
    f=CreateFrame("Frame","CraftPilotProProjectDialog",self.frame or UIParent,"BackdropTemplate")
    self:Round(f)
    f:SetBackdropColor(CP:Warm(.078,.090,.110,1));CP:StyleWindow(f,.17,.196,.227,1)
    f:SetSize(380,146);f:SetPoint("CENTER");f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true);f:EnableMouse(true)
    f.title=self:DisplayLabel(f,"GameFontNormal",14,12,352,"")
    f.detail=self:DisplayLabel(f,"GameFontHighlightSmall",14,36,352,"")
    f.detail:SetWordWrap(true)
    f.box=CP:StyleField(CreateFrame("EditBox",nil,f,"InputBoxTemplate"))
    f.box:SetSize(84,26);f.box:SetPoint("TOPLEFT",f,"TOPLEFT",18,-75)
    f.box:SetAutoFocus(false);f.box:SetNumeric(true)
    f.error=self:DisplayLabel(f,"GameFontHighlightSmall",116,82,250,L("Menge 1–9999 eingeben."))
    f.error:SetTextColor(1,.57,.45)
    local function confirm()
      if not f.apply(f.box:GetText()) then f.error:Show();return end
      f:Hide()
      self:Render()
    end
    f.box:SetScript("OnEnterPressed",confirm)
    f.box:SetScript("OnEscapePressed",function() f:Hide() end)
    f.button=self:CreateFlatAction(f,118,26,confirm)
    self:StyleActionButton(f.button);self:StylePrimaryButton(f.button)
    f.button:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",14,12)
    f.cancel=self:CreateFlatAction(f,102,26,function() f:Hide() end)
    self:StyleActionButton(f.cancel)
    f.cancel:SetText(L("Abbrechen"))
    f.cancel:SetPoint("LEFT",f.button,"RIGHT",8,0)
    f:SetScript("OnHide",function()
      -- closed with the main window: without this it would come back empty-handed
      f:Hide();f.box:ClearFocus();f.apply=nil
    end)
    if type(UISpecialFrames)=="table" then table.insert(UISpecialFrames,"CraftPilotProProjectDialog") end
    self.projectDialog=f
  end
  f.apply=apply
  f.title:SetText(title);f.detail:SetText(detail);f.error:Hide()
  f.box:SetShown(quantity~=nil)
  f.box:SetText(quantity and tostring(quantity) or "")
  f.button:SetText(quantity and L("Übernehmen") or L("Projekt löschen"))
  f:Show()
  if quantity then f.box:SetFocus();f.box:HighlightText() end
end

local externalSources={GearPilot=true,HunterPilot=true,CraftPilot=true}
local raidAmmo={[274387]=1293849,[274388]=1293850}
local raidUnlock=1796857200

function CP:CanPlanProduct(item,key,id)
  local catalog=type(key)=="string" and self:RecipeVendorCatalog(key)
  local recipe=catalog and catalog.recipes[id]
  return type(recipe)=="table" and recipe.makes==item and (not recipe.unavailable or raidAmmo[item]==id)
end

function CP:PlanExternalProduct(source,item,count,key,id)
  if not (self.db and externalSources[source] and type(item)=="number" and type(count)=="number"
      and count>=1 and count<=9999 and count==math.floor(count)) then return false end
  if not self:CanPlanProduct(item,key,id) then return false end
  local project
  for _,p in ipairs(self:Projects()) do
    if p.externalSource==source and p.externalItem==item then project=p;break end
  end
  if not project then
    project=self:CreateProject(source.." · "..self:ItemName(item))
    project.externalSource,project.externalItem=source,item
  end
  self.db.activeProject=project.id
  local step
  for _,s in ipairs(project.steps) do if s.type=="item" and s.item==item then step=s;break end end
  if step then step.count,step.key,step.id=count,key,id
  else self:AddProjectItem(project,item,count,key,id) end
  self:InvalidateReservations()
  self.db.ui.planPage="projects"
  if self.OpenTab then self:OpenTab("plan") end
  return true
end

local function recipeMats(self,key,id)
  local native=(self.db.recipes[key] or {})[id]
  local catalog=self:RecipeVendorCatalog(key)
  local recipe=catalog and catalog.recipes[id]
  local yield=math.max(1,(native and native.outputMin) or (recipe and (recipe.count or recipe.yield)) or 1)
  if native and native.mats then
    local m={};for _,mat in ipairs(native.mats) do m[mat[1]]=(m[mat[1]] or 0)+mat[2] end
    return m,yield
  end
  return recipe and recipe.mats or {},yield
end

function CP:RaidAmmoOptions(item,count)
  local id=raidAmmo[item]
  if not id then return end
  local mats,yield=recipeMats(self,"engineering",id)
  local amount=math.max(0,count)
  local batches=math.ceil(amount/yield)
  local needed={}
  for material,n in pairs(mats) do needed[material]=n*batches end
  local costs=self:CalculateMaterialCosts(needed,0,false,"project")
  local native=(self.db.recipes.engineering or {})[id]
  local selfKnown=native and native.learned and not native.disabled
  local altNames={}
  for character,entry in pairs(self.account and self.account.characters or {}) do
    if character~=self.characterKey and entry.learned and entry.learned.engineering and entry.learned.engineering[id] then
      altNames[#altNames+1]=entry.name or character
    end
  end
  table.sort(altNames)
  local price,age=self:AuctionPrice(item)
  local now=GetServerTime and GetServerTime() or time and time() or 0
  return {soon=now<raidUnlock and not selfKnown and #altNames==0, selfKnown=selfKnown,alters=altNames,
    learnUnknown=not selfKnown and #altNames==0,materials=next(mats) and costs.cashComplete and costs.cash or nil,
    auction=price and math.ceil(price*amount),age=age,batches=batches}
end
-- An own learned recipe that makes this item (for intermediates), or nil.
local function ownMaker(self,item)
  for _,p in ipairs(self.ItemProducers and self:ItemProducers(item) or {}) do
    local native=(self.db.recipes[p.key] or {})[p.id]
    if native and native.learned and not native.disabled then return p end
  end
  return nil
end

-- Projects share the stock left by higher-priority plans. Do not ask the reservation ledger here: it calls
-- ProjectRequirements itself. The earlier owners' gross requirements give the same remaining stock.
local function projectPool(self)
  local pool={blocked={}}
  for _,owner in ipairs(self:ReservationOrder()) do
    if owner=="project" then break end
    for id,n in pairs(self:PlanRequirements(owner)) do pool.blocked[id]=(pool.blocked[id] or 0)+n end
  end
  return pool
end
local function takeStock(self,pool,id,n)
  if pool[id]==nil then pool[id]=math.max(0,(self:ItemAvailability(id) or 0)-(pool.blocked[id] or 0)) end
  local used=math.min(n,pool[id]);pool[id]=pool[id]-used
  return used
end

-- Status of each step; one stock pool is consumed in project/step order, including intermediate ingredients.
local function projectStatus(self,project,pool)
  local out={steps={},required={},intermediates={}}
  local function need(id,n) if n>0 then out.required[id]=(out.required[id] or 0)+n end end
  for i,s in ipairs(project.steps) do
    local st={index=i,step=s}
    if s.type=="skill" then
      local p=self.db.professions[s.key]
      st.current=p and p.skill or 0
      st.done=st.current>=s.target
      st.text=string.format(L("%s auf %d (jetzt %d)"),profName(s.key),s.target,st.current)
      -- A plan of its own already counts these materials; an empty one (made by just looking at the page) does not.
      local plan=self.db.plans[s.key]
      -- One that ends before the goal leaves the rest of the way to it.
      local from
      local ending=plan and plan.autoRoute and plan.autoRoute.target
      if ending and ending<s.target then from=math.max(st.current,ending) end
      if not st.done and (from or not (plan and (plan.autoRoute or next(plan.crafts or {})))) then
        -- Counted with the plain stock: the reservations are only being added up here.
        local busy=self.pathStockBusy;self.pathStockBusy=true
        local ok,path=pcall(self.CheapestPath,self,s.key,from,s.target)
        self.pathStockBusy=busy
        local shares=pool.shares;local share=shares and (shares[s.key] or {}) or {}
        if shares then shares[s.key]=share end
        local function hold(id,n) need(id,n);if n>0 then share[id]=(share[id] or 0)+n end end
        for id,q in pairs(ok and path and (path.needs or path.quantities) or {}) do
          local n=math.ceil(q-1e-6)
          local stock=takeStock(self,pool,id,n)
          local maker=n>stock and ownMaker(self,id)
          if maker then
            -- not bought finished, you make it: bolts from cloth, bars from ore
            hold(id,stock)
            local subMats,subYield=recipeMats(self,maker.key,maker.id)
            local subCrafts=math.ceil((n-stock)/subYield)
            for sub,m in pairs(subMats) do takeStock(self,pool,sub,m*subCrafts);hold(sub,m*subCrafts) end
          else hold(id,n) end
        end
      end
    else
      st.have=takeStock(self,pool,s.item,s.count)
      st.done=st.have>=s.count
      st.text=string.format(L(s.method=="buy" and "%d× %s kaufen (%d/%d)" or "%d× %s herstellen (%d/%d)"),
        s.count,self:ItemName(s.item),st.have,s.count)
      -- The finished items you already own stay reserved, so they are not sold.
      need(s.item,st.have)
      local left=s.count-st.have
      if left>0 and s.method=="buy" then
        need(s.item,left)
      elseif left>0 and s.key and s.id then
        local mats,yield=recipeMats(self,s.key,s.id)
        local crafts=math.ceil(left/yield)
        for mat,n in pairs(mats) do
          local total=n*crafts
          local stock=takeStock(self,pool,mat,total)
          local maker=total>stock and ownMaker(self,mat)
          if maker then
            -- Intermediate: make the missing part yourself, plan its materials instead.
            local missing=total-stock
            need(mat,stock)
            local subMats,subYield=recipeMats(self,maker.key,maker.id)
            local subCrafts=math.ceil(missing/subYield)
            for sub,m in pairs(subMats) do
              local n=m*subCrafts;takeStock(self,pool,sub,n);need(sub,n)
            end
            out.intermediates[#out.intermediates+1]={item=mat,count=missing,key=maker.key,id=maker.id,for_=s.item}
          else
            need(mat,total)
          end
        end
      end
    end
    out.steps[#out.steps+1]=st
  end
  for _,st in ipairs(out.steps) do if not st.done then out.next=st;break end end
  out.done=out.next==nil and #out.steps>0
  return out
end

function CP:ProjectStatus(project)
  local pool=projectPool(self)
  for _,p in ipairs(self:Projects()) do
    local status=projectStatus(self,p,pool)
    if p==project then return status end
  end
  return projectStatus(self,project,projectPool(self))
end

-- Requirements for the shared reservation (Planning.lua, owner "project"): all projects together.
function CP:ProjectRequirements()
  local req,pool={},projectPool(self)
  pool.shares={} -- what the skill goals hold, per profession (Planning.lua gives it back to that profession)
  for _,p in ipairs(self:Projects()) do
    for id,n in pairs(projectStatus(self,p,pool).required) do req[id]=(req[id] or 0)+n end
  end
  self.projectSkillNeeds=pool.shares
  return req
end

-- "Projekt Bomben: erst 10× Bronzebarren, dann 20× Große Eisenbombe (3/20)"
function CP:ProjectNextText()
  local p=self:ActiveProject()
  if not p then return nil end
  local status=self:ProjectStatus(p)
  if status.done then return string.format(L("Projekt „%s“ abgeschlossen"),p.name) end
  local st=status.next
  if not st then return nil end
  local first
  if st.step.type=="item" then
    for _,im in ipairs(status.intermediates) do
      if im.for_==st.step.item then first=string.format(L("erst %d× %s, dann "),im.count,self:ItemName(im.item));break end
    end
  end
  return string.format(L("Projekt „%s“: "),p.name)..(first or "")..st.text
end

-- Cards for Plan & Einkauf > Projekte
function CP:ProjectCards(key)
  local cards={}
  local list=self:Projects()
  local active=self:ActiveProject()
  cards[#cards+1]={title=L("Neues Projekt"),detail=L("Ein gemeinsamer Ablauf aus Skillzielen und Gegenständen. Gegenstände fügst du unter Gegenstände › Hergestellt durch hinzu („Zum Projekt“)."),
    color="green",grid=true,action=function() CP:CreateProject();CP:Render() end,footer=L("Klick: anlegen")}
  local p=self.db.professions[key]
  if active and p and p.cap and (p.skill or 0)<p.cap then
    local target=math.min(p.cap,(p.skill or 0)+25)
    cards[#cards+1]={title=string.format(L("%s auf %d"),profName(key),target),detail=string.format(L("Als Skillziel zu „%s“ hinzufügen"),active.name),
      color="blue",grid=true,footer=L("Klick: hinzufügen"),action=function() CP:AddProjectSkill(active,key,target);CP:Render() end}
  end
  if #list>0 then
    cards[#cards+1]={title=L("Einkaufsliste der Projekte"),detail=L("Alles, was deine Projekte noch kaufen müssen, als Auctionator-Liste. Vorrat und andere Pläne sind schon verrechnet."),
      color="blue",grid=true,footer=L("Klick: an Auctionator"),action=function() CP:ExportToAuctionator("project");CP:Render() end}
  end
  if key=="engineering" then
    for _,item in ipairs({274387,274388}) do
      local seen=false
      for _,proj in ipairs(list) do if proj.externalItem==item then seen=true;break end end
      if not seen then
        local offer=self:RaidAmmoOptions(item,1200)
        cards[#cards+1]={title=self:ItemName(item),detail=L(offer.soon and "Vorschau bis zur Raidöffnung"
          or "Materialzukauf und Auktionshaus im Projekt vergleichen"),color="blue",grid=true,
          footer=L("1.200 Schuss einplanen"),tooltipItem=item,
          action=function() CP:PlanExternalProduct("CraftPilot",item,1200,"engineering",raidAmmo[item]) end}
      end
    end
  end
  for _,proj in ipairs(list) do
    local id=proj.id
    local status=self:ProjectStatus(proj)
    local isActive=active and active.id==id
    cards[#cards+1]={sectionHeader=true,title=(isActive and "> " or "")..string.upper(proj.name)}
    cards[#cards+1]={title=status.done and L("Abgeschlossen") or (status.next and status.next.text or L("Noch keine Schritte")),
      detail=isActive and L("Aktives Projekt · der nächste Schritt steht auch auf „Jetzt“") or L("Klick: als aktives Projekt wählen"),
      color=status.done and "green" or (isActive and "gold" or "blue"),
      action=not isActive and function() CP.db.activeProject=id;CP:Render() end or nil,
      buttons={{label=L("Projekt löschen"),action=function()
        showProjectDialog(CP,L("Projekt löschen"),string.format(L("Projekt „%s“ mit allen Schritten löschen?"),proj.name),nil,function()
          CP:DeleteProject(id)
          return true
        end)
      end}}}
    for i,st in ipairs(status.steps) do
      local index=i
      local buttons={{label=L("Entfernen"),action=function() CP:RemoveProjectStep(proj,index);CP:Render() end}}
      local detail
      if st.step.type=="item" then
        buttons[#buttons+1]={label=L("Menge")..": "..st.step.count,action=function()
          showProjectDialog(CP,L("Projektmenge ändern"),CP:ItemName(st.step.item),st.step.count,function(count)
            return CP:SetProjectItemQuantity(proj,st.step,count)
          end)
        end}
        local offer=not st.done and self:RaidAmmoOptions(st.step.item,st.step.count-st.have)
        if offer then
          local craft=offer.selfKnown and L("Selbst herstellen") or (#offer.alters>0 and table.concat(offer.alters,", ")
            or L("Rezeptquelle noch nicht bestätigt"))
          if offer.selfKnown and #offer.alters>0 then craft=craft.." / "..table.concat(offer.alters,", ") end
          local unknown=L("Preis offen")
          detail=string.format(L("%s · Materialzukauf %s · AH %s"),craft,
            offer.materials and self:FormatCostMoney(offer.materials) or unknown,
            offer.auction and self:FormatCostMoney(offer.auction) or unknown)
          if offer.soon then detail=detail.."\n"..L("Vorschau bis zur Raidöffnung") end
          buttons[#buttons+1]={label=L(st.step.method=="buy" and "Herstellen einplanen" or "AH-Kauf einplanen"),
            action=function()
              if st.step.method=="buy" then st.step.method=nil else st.step.method="buy" end
              CP:InvalidateReservations();CP:Render()
            end}
          detail=detail.."\n"..L(st.step.method=="buy" and "Geplant: AH-Kauf" or "Geplant: Herstellung")
        end
      end
      cards[#cards+1]={title=(st.done and "|cff8fd6a6[x]|r " or (i..". "))..st.text,detail=detail,color=st.done and "green" or "blue",buttons=buttons,
        tooltipItem=st.step.type=="item" and st.step.item or nil}
    end
    for _,im in ipairs(status.intermediates) do
      cards[#cards+1]={title=string.format(L("Zwischenprodukt: %d× %s (%s)"),im.count,self:ItemName(im.item),profName(im.key)),
        detail=string.format(L("für %s · wird selbst hergestellt statt gekauft"),self:ItemName(im.for_)),color="blue",tooltipItem=im.item}
    end
  end
  return cards
end
