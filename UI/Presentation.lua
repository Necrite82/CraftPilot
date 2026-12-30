-- Shared original layout primitives. Display only; no crafting or market actions.
local _,CP=...
local L=CP.L
local bg={bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1}
-- 0.2.3: rounded corners. Media/Round.tga is a backdrop edge whose corner pieces are filled quarter circles;
-- fill and edge share one color, so a surface gets round corners without a visible outline. The square
-- highlight texture of a button would poke out at the corners, so hovering brightens the color instead.
local ROUND={bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\AddOns\\CraftPilotPro\\Media\\Round",edgeSize=6,
  insets={left=6,right=6,top=6,bottom=6}}
CP.ROUND_BACKDROP=ROUND
CP.roundFrames=CP.roundFrames or {}
function CP:Round(f,hover)
  if not f or type(f.SetBackdrop)~="function" then return f end
  f:SetBackdrop(ROUND)
  if not rawget(f,"craftRound") then
    f.craftRound=true
    CP.roundFrames[#CP.roundFrames+1]=f
    local setColor=f.SetBackdropColor
    local setBorder=f.SetBackdropBorderColor
    f.SetBackdropColor=function(self,r,g,b,a)
      self.craftBase={r,g,b,a or 1}
      -- A Blizzard red button draws its own textures; the round backdrop stays out of sight.
      if rawget(self,"craftWow") or rawget(self,"craftHollow") then setColor(self,0,0,0,0);setBorder(self,0,0,0,0);return end
      if rawget(self,"craftFace") then CP.Cockpit.PaintFace(self);return end
      if CP.glass then
        r,g,b=CP.Cockpit.Tone(r,g,b)
        if self.craftHover then r,g,b=r+.02,g+.06,b+.08 end
        setColor(self,r,g,b,a or 1);setBorder(self,r,g,b,a or 1)
        return
      end
      r,g,b=CP:Warm(r,g,b)
      if self.craftHover then r,g,b=math.min(1,r+.06),math.min(1,g+.06),math.min(1,b+.07) end
      setColor(self,r,g,b,a or 1);setBorder(self,r,g,b,a or 1)
    end
    f.SetBackdropBorderColor=function() end
    f.craftSetColor,f.craftSetBorder=setColor,setBorder
    if hover and type(f.HookScript)=="function" then
      f:HookScript("OnEnter",function(self) self.craftHover=true;local c=self.craftBase;if c then self:SetBackdropColor(c[1],c[2],c[3],c[4]) end end)
      f:HookScript("OnLeave",function(self) self.craftHover=nil;local c=self.craftBase;if c then self:SetBackdropColor(c[1],c[2],c[3],c[4]) end end)
    end
  end
  return f
end
-- 2.0: in the new window every action button is Blizzard's red panel button (UI-Panel-Button textures).
local RED_PARTS={{0,.09375},{.09375,.53125},{.53125,.625}}
CP.actionButtons=CP.actionButtons or {}
function CP:SetWowButton(b,on,pressed)
  if on and not rawget(b,"wowParts") then
    local parts={}
    for i=1,3 do parts[i]=b:CreateTexture(nil,"BACKGROUND",nil,1) end
    parts[1]:SetPoint("TOPLEFT",b,"TOPLEFT");parts[1]:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT");parts[1]:SetWidth(12)
    parts[3]:SetPoint("TOPRIGHT",b,"TOPRIGHT");parts[3]:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT");parts[3]:SetWidth(12)
    parts[2]:SetPoint("TOPLEFT",parts[1],"TOPRIGHT");parts[2]:SetPoint("BOTTOMRIGHT",parts[3],"BOTTOMLEFT")
    b.wowParts=parts
    local glow=b:CreateTexture(nil,"HIGHLIGHT")
    glow:SetAllPoints(b);glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight");glow:SetTexCoord(0,.625,0,.6875)
    if type(glow.SetBlendMode)=="function" then glow:SetBlendMode("ADD") end
    b.wowGlow=glow
  end
  local parts=rawget(b,"wowParts")
  if not parts then return end
  b.craftWow=on or nil
  local enabled=type(b.IsEnabled)~="function" or b:IsEnabled()~=false
  local file=not enabled and "Interface\\Buttons\\UI-Panel-Button-Disabled" or (pressed and "Interface\\Buttons\\UI-Panel-Button-Down" or "Interface\\Buttons\\UI-Panel-Button-Up")
  for i,t in ipairs(parts) do
    t:SetTexture(file);t:SetTexCoord(RED_PARTS[i][1],RED_PARTS[i][2],0,.6875);t:SetShown(on and true or false)
  end
  b.wowGlow:SetShown(on and true or false)
  if on then b:SetBackdropColor(0,0,0,0) end
end
function CP:SetWowButtons(on)
  self.wowButtons=on
  -- Surfaces painted before the switch take the new tone now.
  for _,f in ipairs(self.roundFrames) do
    local c=rawget(f,"craftBase")
    if c and not rawget(f,"craftWow") then f:SetBackdropColor(c[1],c[2],c[3],c[4]) end
  end
  for _,b in ipairs(self.actionButtons) do
    if on or rawget(b,"craftWow") then
      self:SetWowButton(b,on,rawget(b,"craftPressed"))
      if not on then b:SetBackdropColor(CP:Warm(.114,.133,.165,1)) end
    end
  end
end
function CP:StyleActionButton(b)
  self:Round(b,true);b:SetBackdropColor(CP:Warm(.114,.133,.165,1))
  local label=b:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormalSmall"));label:SetAllPoints(b);label:SetJustifyH("CENTER");label:SetWordWrap(false);b:SetFontString(label);b:SetNormalFontObject(CP:Font("GameFontNormalSmall"));b:SetHighlightFontObject(CP:Font("GameFontHighlightSmall"));b:SetDisabledFontObject(CP:Font("GameFontDisableSmall"))
  self.actionButtons[#self.actionButtons+1]=b
  if self.wowButtons then self:SetWowButton(b,true) elseif self.glass then self.Cockpit.Face(b,"plain") end
end
-- A button for the small windows beside bank, mailbox and merchant.
function CP:PanelButton(parent)
  local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
  self:StyleActionButton(b)
  return b
end
local primaryFont
-- Names of rare and epic pieces; the game's own blue and purple are too dark for the glass.
function CP:QualityCode(quality)
  if (quality or 0)>=4 then return self.glass and "|cffc77dff" or "|cffa335ee" end
  return quality==3 and (self.glass and "|cff55a8ff" or "|cff0070dd") or ""
end

function CP:StylePrimaryButton(b)
  if self.glass then b.craftPrimary=true;self.Cockpit.Face(b,"open");return end
  if rawget(b,"craftWow") then
    -- Red button: white label, as on Blizzard's own main actions.
    b.craftPressed=nil;self:SetWowButton(b,true,false)
    b:SetNormalFontObject(CP:Font("GameFontHighlightSmall"));b:SetHighlightFontObject(CP:Font("GameFontHighlightSmall"))
    local label=b:GetFontString();if label and type(label.SetTextColor)=="function" then label:SetTextColor(1,1,1) end
    if label and type(label.SetShadowOffset)=="function" then label:SetShadowOffset(1,-1) end
    if label and type(label.SetShadowColor)=="function" then label:SetShadowColor(0,0,0,1) end
    b.craftPrimary=true
    return
  end
  b:SetBackdropColor(.902,.741,.412,1);b:SetBackdropBorderColor(.902,.741,.412,1)
  -- A dedicated font object keeps the dark label when the button is enabled again.
  if not primaryFont and type(CreateFont)=="function" then
    primaryFont=CreateFont("CraftPilotProPrimaryButtonFont")
    if primaryFont and GameFontHighlightSmall then primaryFont:CopyFontObject(GameFontHighlightSmall) end
    if primaryFont then
      primaryFont:SetTextColor(.11,.08,.02)
      -- The inherited black drop shadow smears dark text on gold; a filled button needs none.
      if type(primaryFont.SetShadowOffset)=="function" then primaryFont:SetShadowOffset(0,0) end
      if type(primaryFont.SetShadowColor)=="function" then primaryFont:SetShadowColor(0,0,0,0) end
    end
  end
  if primaryFont then b:SetNormalFontObject(primaryFont);b:SetHighlightFontObject(primaryFont);b:SetDisabledFontObject(primaryFont) end
  local label=b:GetFontString();if label and type(label.SetTextColor)=="function" then label:SetTextColor(.11,.08,.02) end
  if label and type(label.SetShadowOffset)=="function" then label:SetShadowOffset(0,0) end
  if label and type(label.SetShadowColor)=="function" then label:SetShadowColor(0,0,0,0) end
  local enabled=type(b.IsEnabled)~="function" or b:IsEnabled()~=false
  if not enabled then b:SetBackdropColor(.40,.33,.18,1);b:SetBackdropBorderColor(.40,.33,.18,1) end
  local h=b:GetHighlightTexture();if h then h:SetVertexColor(1,1,1,.18) end
  b.craftPrimary=true
end
-- One option of a segmented control: gold when selected, otherwise a quiet label on the group surface.
function CP:StyleSegment(b,on)
  if self.glass then self.Cockpit.Face(b,rawget(b,"craftPage") and (on and "open" or "plain") or on and "on" or "quiet");return end
  if rawget(b,"craftWow") then
    -- Selected: the pressed red button with a white label; the others gold on the raised button.
    b.craftPressed=on or nil
    self:SetWowButton(b,true,on)
    b:SetNormalFontObject(CP:Font(on and "GameFontHighlightSmall" or "GameFontNormalSmall"));b:SetHighlightFontObject(CP:Font("GameFontHighlightSmall"))
    local label=b:GetFontString()
    if label and type(label.SetTextColor)=="function" then if on then label:SetTextColor(1,1,1) else label:SetTextColor(1,.82,0) end end
    if label and type(label.SetShadowOffset)=="function" then label:SetShadowOffset(1,-1) end
    if label and type(label.SetShadowColor)=="function" then label:SetShadowColor(0,0,0,1) end
    return
  end
  if on then
    self:StylePrimaryButton(b)
  else
    b:SetBackdropColor(0,0,0,0);b:SetBackdropBorderColor(0,0,0,0)
    b:SetNormalFontObject(CP:Font("GameFontHighlightSmall"));b:SetHighlightFontObject(CP:Font("GameFontHighlightSmall"))
    local label=b:GetFontString();if label and type(label.SetTextColor)=="function" then label:SetTextColor(.80,.79,.75) end
    -- Back from gold: light text gets its normal shadow again.
    if label and type(label.SetShadowOffset)=="function" then label:SetShadowOffset(1,-1) end
    if label and type(label.SetShadowColor)=="function" then label:SetShadowColor(0,0,0,1) end
  end
end
function CP:RenderCheckbox(b,spec,width)
  if not rawget(b,"settingCheck") then
    local check=CreateFrame("CheckButton",nil,b,"BackdropTemplate")
    check:SetSize(20,20);check:SetPoint("TOPRIGHT",b,"TOPRIGHT",-12,-9);check:SetBackdrop(bg)
    check:SetBackdropColor(CP:Warm(.03,.06,.08,1));check:SetBackdropBorderColor(CP:Warm(.4,.55,.65,1))
    check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    check:SetScript("OnClick",function(c) local current=c.craftCheckSpec;current.apply(not current.checked) end)
    b.settingCheck=check
  end
  b.settingCheck.craftCheckSpec=spec;b.settingCheck:SetChecked(spec.checked);b.settingCheck:Show()
  b.titleLabel:SetWidth(width-100)
end
function CP:CreateFlatAction(parent,width,height,action)
  local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
  b:SetSize(width,height);self:Round(b,true);b:SetBackdropColor(CP:Warm(.098,.114,.137,1))
  b:SetScript("OnClick",action);return b
end
function CP:DisplayLabel(parent,font,x,y,w,value,align)
  local t=parent:CreateFontString(nil,"OVERLAY",self:Font(font or "GameFontHighlightSmall"))
  t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y);t:SetWidth(w);t:SetJustifyH(align or "LEFT");t:SetText(value or "")
  return t
end
local function height(text,fallback)
  local n=text:GetStringHeight();return type(n)=="number" and n>0 and n or fallback
end
function CP:DisplayMoney(n) return (type(n)=="number" and n>0) and self:FormatCostMoney(n) or "—" end
function CP:PurchaseEstimate(amount,complete)
  if complete then return self:FormatCostMoney(amount) end
  if amount>0 then return L("Ab ")..self:FormatCostMoney(amount) end
  return L("Preis unvollständig")
end

function CP:DrawRecipeOverview(parent,cost,width,quantity)
  local bag,bank,mail,twink,missing=0,0,0,0,0
  local savedBank=false
  for _,mat in ipairs(cost.materials) do
    bag=bag+(mat.fromBags or 0)
    bank=bank+(mat.fromBank or 0)
    mail=mail+(mat.fromMail or 0)
    twink=twink+(mat.alts or 0)
    missing=missing+(mat.missing or 0)
    savedBank=savedBank or ((mat.fromBank or 0)>0 and not mat.bankLive)
  end
  local rows={
    {L("Geschätzter Zukauf"),self:PurchaseEstimate(cost.buy,cost.cashComplete)},
    {L("Tasche"),tostring(bag)},{L("Bank"),tostring(bank)},{L("Briefkasten"),tostring(mail)},{L("Twinks"),tostring(twink)},
    {L("Zu kaufen"),missing==1 and L("1 Einheit") or string.format(L("%d Einheiten"),missing)},
  }
  if not rawget(parent,"readouts") then
    parent.caption=self:DisplayLabel(parent,"GameFontDisableSmall",10,8,width-20,"")
    parent.note=self:DisplayLabel(parent,"GameFontDisableSmall",10,0,width-20,"")
    parent.readouts={}
    for i=1,#rows do
      local line=parent:CreateTexture(nil,"ARTWORK")
      line:SetHeight(1);line:SetColorTexture(CP:Warm(.188,.216,.255,1))
      parent.readouts[i]={line=line,
        label=self:DisplayLabel(parent,"GameFontHighlightSmall",0,0,100,""),
        value=self:DisplayLabel(parent,i==1 and "GameFontNormal" or "GameFontHighlightSmall",0,0,100,"","RIGHT")}
    end
  end
  parent.caption:SetWidth(width-20)
  parent.caption:SetText(string.format(L("Material für %d Herstellungen"),cost.quantity or quantity))
  local y=height(parent.caption,13)+14
  local labelWidth=math.floor((width-20)*.53)
  for i,row in ipairs(parent.readouts) do
    row.line:ClearAllPoints()
    row.line:SetPoint("TOPLEFT",parent,"TOPLEFT",10,-y)
    row.line:SetPoint("TOPRIGHT",parent,"TOPRIGHT",-10,-y)
    row.label:ClearAllPoints();row.label:SetPoint("TOPLEFT",parent,"TOPLEFT",10,-(y+5));row.label:SetWidth(labelWidth)
    row.value:ClearAllPoints();row.value:SetPoint("TOPRIGHT",parent,"TOPRIGHT",-10,-(y+5));row.value:SetWidth(width-26-labelWidth)
    row.label:SetText(rows[i][1]);row.value:SetText(rows[i][2])
    y=y+math.max(height(row.label,14),height(row.value,14))+11
  end
  local notes={}
  if savedBank then notes[#notes+1]=L("Bankstand gespeichert") end
  if twink>0 then notes[#notes+1]=L("Twink-Stand gespeichert") end
  if (cost.stale or 0)>0 or (cost.unknownAge or 0)>0 then notes[#notes+1]=L("AH prüfen") end
  parent.note:SetShown(#notes>0)
  if #notes>0 then
    parent.note:ClearAllPoints();parent.note:SetPoint("TOPLEFT",parent,"TOPLEFT",10,-y);parent.note:SetWidth(width-20)
    parent.note:SetText(table.concat(notes," · "))
    y=y+height(parent.note,13)+6
  end
  return y
end
function CP:MetricStrip(parent,values,x,y,width)
  parent.metricPanels=rawget(parent,"metricPanels") or {}
  local w=(width-16)/3
  for i=1,3 do
    local p=parent.metricPanels[i]
    if not p then
      p=CreateFrame("Frame",nil,parent,"BackdropTemplate");self:Round(p);p:SetBackdropColor(CP:Warm(.122,.141,.172,1))
      p.label=self:DisplayLabel(p,"GameFontDisableSmall",10,7,w-20,"")
      p.value=self:DisplayLabel(p,"GameFontNormal",10,24,w-20,"")
      parent.metricPanels[i]=p
    end
    p:ClearAllPoints();p:SetPoint("TOPLEFT",parent,"TOPLEFT",x+(i-1)*(w+8),-y);p:SetSize(w,48)
    p.label:SetWidth(w-20);p.value:SetWidth(w-20)
    p.label:SetText(values[i].label);p.value:SetText(values[i].value)
    p.value:SetFontObject(CP:Font(values[i].emphasis and "GameFontNormalLarge" or "GameFontNormal"))
    p.value:SetTextColor((unpack or table.unpack)(values[i].color or {1,.84,.46}));p:Show()
  end
end
function CP:ShowCraftTooltip(owner,key,id,item)
  local tip=GameTooltip;if not tip then return end
  tip:SetOwner(owner,"ANCHOR_RIGHT");tip:ClearLines()
  local shown=false
  self.tooltipMuted=true
  if id and C_TradeSkillUI and type(C_TradeSkillUI.GetRecipeOutputItemData)=="function" and type(tip.SetHyperlink)=="function" then
    local ok,data=pcall(C_TradeSkillUI.GetRecipeOutputItemData,id)
    if ok and type(data)=="table" and type(data.hyperlink)=="string" then shown=pcall(tip.SetHyperlink,tip,data.hyperlink) end
  end
  if not shown and id and type(tip.SetSpellByID)=="function" then shown=pcall(tip.SetSpellByID,tip,id) end
  item=item or (id and self:RecipeMarketOutput(key,id))
  if not shown and item and type(tip.SetItemByID)=="function" then shown=pcall(tip.SetItemByID,tip,item) end
  self.tooltipMuted=nil
  if not shown then tip:AddLine(id and self:RecipeName(key,id) or self:ItemName(item)) end
  tip:AddLine(" ");tip:AddLine("CraftPilot",1,.8,.35)
  local stock=item and self:TooltipLines(item)
  if stock then self:WriteLines(tip,stock) end
  if id then
    local c=self:CostCalculation("recipe",key,id,self:RequestedRecipeQuantity(key,id))
    tip:AddDoubleLine(L("Zukauf / Herstellung"),self:DisplayMoney(c.buy),.8,.85,.9,1,.8,.35)
    if c.fee>0 or c.feeUnknown then tip:AddDoubleLine(L("Lernen · einmalig"),c.feeUnknown and L("unbekannt") or self:DisplayMoney(c.fee)) end
    local place=self:StationText(id)
    if place then tip:AddLine(place,.88,.69,.31,true) end
    tip:AddLine(" ");tip:AddDoubleLine(L("Material"),L("vorhanden / nötig"),1,.8,.35,1,.8,.35)
    for _,mat in ipairs(c.materials) do
      local enough=mat.missing==0
      tip:AddDoubleLine(self:ItemName(mat.id),string.format("%d / %d",mat.quantity-mat.missing,mat.quantity),.8,.85,.9,
        enough and .55 or .96,enough and .85 or .50,enough and .67 or .42)
    end
  end
  if item then
    local m=self:ItemMarket(item)
    tip:AddLine(" ");tip:AddDoubleLine(L("AH / Stück"),self:DisplayMoney(m.auction))
    tip:AddDoubleLine(L("AH netto / Stück"),self:DisplayMoney(not m.bound and m.net or nil))
    tip:AddDoubleLine(L("Händler / Stück"),self:DisplayMoney(m.vendor));tip:AddLine(m.advice,.65,.85,.75,true)
    tip:AddLine(self:PriceFreshness(item),.65,.7,.75,true)
  end
  tip:Show()
end
function CP:DrawMaterialTable(parent,rows,width,outputs,planSummary)
  local ordered={};for _,row in ipairs(rows) do ordered[#ordered+1]=row end
  table.sort(ordered,function(a,b)
    if not outputs and ((a.missing or 0)>0)~=((b.missing or 0)>0) then return (a.missing or 0)>0 end
    local an,bn=a.name or CP:ItemName(a.id),b.name or CP:ItemName(b.id)
    if an~=bn then return an<bn end;return a.id<b.id
  end)
  rows=ordered;parent.displayRows=ordered
  parent.tableHeaders=rawget(parent,"tableHeaders") or {};parent.tableRows=rawget(parent,"tableRows") or {}
  local columns
  if outputs then columns={{L("Ergebnis"),.43},{L("AH / Stück"),.19},{L("AH netto / Stück"),.19},{L("Händler / Stück"),.19}}
  elseif planSummary then columns={{L("Material"),.34},{L("Bedarf"),.11},{L("Tasche"),.11},{L("Bank"),.11},{L("Post"),.11},{L("Twink"),.11},{L("Kaufen"),.11}}
  else columns={{L("Material"),.29},{L("Bedarf"),.08},{L("Tasche"),.08},{L("Bank"),.08},{L("Post"),.08},{L("Twink"),.08},{L("Kaufen"),.08},{L("AH/St."),.115},{L("Zukauf"),.115}} end
  local headerY=4
  if planSummary then
    parent.planTitle=rawget(parent,"planTitle") or self:DisplayLabel(parent,"GameFontNormal",10,8,width-20,"")
    parent.planTitle:SetWidth(width-20);parent.planTitle:SetText(planSummary.title);parent.planTitle:Show()
    headerY=height(parent.planTitle,16)+16
  elseif rawget(parent,"planTitle") then
    parent.planTitle:Hide()
    parent.planTotalLabel:Hide()
    parent.planTotal:Hide()
  end
  for _,h in ipairs(parent.tableHeaders) do h:Hide() end
  local x=8
  for i,c in ipairs(columns) do
    local h=parent.tableHeaders[i] or self:DisplayLabel(parent,"GameFontNormalSmall",0,0,50,"");parent.tableHeaders[i]=h
    h:ClearAllPoints();h:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-headerY);h:SetWidth(width*c[2]-8);h:SetJustifyH(i==1 and "LEFT" or "RIGHT");h:SetText(c[1]);h:Show();x=x+width*c[2]
  end
  for _,r in ipairs(parent.tableRows) do r:Hide() end
  local y=headerY+24
  for i,mat in ipairs(rows) do
    local r=parent.tableRows[i]
    if not r then
      r=CreateFrame("Button",nil,parent,"BackdropTemplate");r:SetBackdrop(bg);r:SetBackdropBorderColor(CP:Warm(.12,.18,.23,1))
      r.cells={};r.note=self:DisplayLabel(r,"GameFontDisableSmall",8,32,width-16,"")
      r:SetScript("OnEnter",function() CP:ShowCraftTooltip(r,r.recipeKey,r.recipeID,r.itemID) end)
      r:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
      parent.tableRows[i]=r
    end
    r.itemID=mat.id;r.recipeKey=mat.key;r.recipeID=mat.recipeID
    local m=self:ItemMarket(mat.id)
    local values=outputs and {mat.name or self:ItemName(mat.id),self:DisplayMoney(m.auction),self:DisplayMoney(not m.bound and m.net or nil),self:DisplayMoney(m.vendor)}
      or {mat.name or self:ItemName(mat.id),mat.quantity or mat.required or 0,mat.bag or 0,mat.bankKnown and mat.bank or "?",mat.mail or 0,mat.altStock or 0,mat.missing or 0,self:DisplayMoney(m.auction),mat.missing==0 and self:DisplayMoney(0) or self:DisplayMoney(mat.buy or mat.cost)}
    if planSummary then
      -- what is there, not only the share this plan takes: a full bag must not look empty
      values={values[1],mat.quantity or 0,mat.bag or 0,mat.bankKnown and mat.bank or "?",mat.mail or 0,mat.altStock or 0,mat.missing}
    end
    if C_Item and type(C_Item.GetItemIconByID)=="function" then
      local ok,icon=pcall(C_Item.GetItemIconByID,mat.id)
      if ok and icon then values[1]="|T"..icon..":18|t "..values[1] end
    end
    x=8
    for j,c in ipairs(columns) do
      local t=r.cells[j] or self:DisplayLabel(r,"GameFontHighlightSmall",0,0,50,"");r.cells[j]=t
      t:ClearAllPoints();t:SetPoint("TOPLEFT",r,"TOPLEFT",x,-9);t:SetWidth(width*c[2]-8);t:SetJustifyH(j==1 and "LEFT" or "RIGHT");t:SetText(tostring(values[j]))
      t:SetTextColor(1,1,1)
      if not outputs and j>=3 and j<=6 and (values[j]==0 or values[j]=="0") then t:SetTextColor(.45,.47,.5) end
      if not outputs and j==7 then
        if mat.missing>0 then t:SetTextColor(.937,.816,.541) else t:SetTextColor(.553,.847,.667) end
      end
      if ((not outputs and j==8) or (outputs and j==2)) and m.auction and not m.fresh then t:SetTextColor(1,.65,.3) end
      t:Show();x=x+width*c[2]
    end
    for j=#columns+1,#r.cells do r.cells[j]:Hide() end
    local titleHeight=height(r.cells[1],16)
    local noteY=math.floor(math.max(32,14+titleHeight)+.5)
    r.note:ClearAllPoints();r.note:SetPoint("TOPLEFT",r,"TOPLEFT",8,-noteY);r.note:SetWidth(width-16)
    local reserved=(mat.reserved or 0)>0 and (L("Reserviert für andere Pläne: ")..mat.reserved.." · ") or ""
    local pickup=""
    if planSummary then
      local notes={}
      if mat.fromBank>0 and not mat.bankLive then notes[#notes+1]=L("Bankstand gespeichert") end
      if mat.alts>0 then notes[#notes+1]=self:AltPickupText(mat.id,mat.alts) end
      if m.auction and not mat.kind then notes[#notes+1]=L("AH / Stück").." "..self:DisplayMoney(m.auction) end
      if mat.missing>0 and mat.kind=="farm" then notes[#notes+1]=L("selbst farmen")
      elseif mat.missing>0 and mat.kind=="make" then notes[#notes+1]=L("selbst herstellen")
      elseif mat.missing>0 then notes[#notes+1]=L("Zukauf").." "..self:PurchaseEstimate(mat.buy or 0,mat.buy~=nil) end
      if #notes>0 then pickup=table.concat(notes," · ").."\n" end
    elseif mat.showPickup then
      local bank=mat.fromBank>0 and not mat.bankLive and L(" · Bankstand gespeichert") or ""
      if mat.alts>0 then pickup=self:AltPickupText(mat.id,mat.alts) end
      pickup=pickup..bank
      if pickup~="" then pickup=pickup:gsub("^ · ","").."\n" end
    end
    r.note:SetText(pickup..reserved..m.advice)
    -- Whole pixels: fractional heights made some row borders look doubled.
    local h=math.floor(noteY+height(r.note,16)+10+.5)
    r:ClearAllPoints();r:SetPoint("TOPLEFT",parent,"TOPLEFT",0,-y);r:SetSize(width,h)
    if planSummary then
      r:SetBackdropColor(i%2==0 and .137 or .102,i%2==0 and .165 or .122,i%2==0 and .200 or .153,1)
      r:SetBackdropBorderColor(CP:Warm(.188,.216,.255,1))
    else
      r:SetBackdropColor(i%2==0 and .065 or .045,.085,.11,.9)
      r:SetBackdropBorderColor(CP:Warm(.12,.18,.23,1))
    end
    r:Show();y=y+h+4
  end
  if planSummary then
    parent.planTotalLabel=rawget(parent,"planTotalLabel") or self:DisplayLabel(parent,"GameFontDisableSmall",10,0,width*.47,"")
    parent.planTotal=rawget(parent,"planTotal") or self:DisplayLabel(parent,"GameFontNormalLarge",0,0,width*.48,"","RIGHT")
    parent.planTotalLabel:ClearAllPoints();parent.planTotalLabel:SetPoint("TOPLEFT",parent,"TOPLEFT",10,-(y+8))
    parent.planTotalLabel:SetWidth(width*.47);parent.planTotalLabel:SetText(planSummary.label);parent.planTotalLabel:Show()
    parent.planTotal:ClearAllPoints();parent.planTotal:SetPoint("TOPRIGHT",parent,"TOPRIGHT",-10,-(y+6))
    parent.planTotal:SetWidth(width*.48);parent.planTotal:SetText(planSummary.total);parent.planTotal:Show()
    y=y+math.max(height(parent.planTotalLabel,14),height(parent.planTotal,18))+16
  end
  parent:SetSize(width,math.max(30,y));return y
end
function CP:RecipeDisplayData(key,id)
  local c=self:CostCalculation("recipe",key,id,self:RequestedRecipeQuantity(key,id))
  local output=self:RecipeMarketOutput(key,id)
  local m=output and self:ItemMarket(output) or nil
  local bag,bank,buy=0,0,0
  local unknown=false
  for _,mat in ipairs(c.materials) do
    local fromBag=math.min(mat.used,mat.bag);bag=bag+fromBag;bank=bank+mat.used-fromBag;buy=buy+mat.missing
    unknown=unknown or not mat.bankKnown
  end
  return {cost=c,market=m,bag=bag,bank=bank,buy=buy,bankUnknown=unknown}
end
function CP:LayoutRecipeCard(b,key,entry,width)
  for _,name in ipairs({"merchantLocation","merchantRequirements","merchantWaypoint"}) do if rawget(b,name) then b[name]:Hide() end end
  b.rangeLabel:Show()
  local d=self:RecipeDisplayData(key,entry.id)
  if not entry.vendorRecipe and not entry.referenceOnly then
    b.infoLabel:SetText(CP:RecipeColorLabel(key,entry.id).." · "..string.format(L("Skillchance ca. %.0f%%"),(entry.chance or 0)*100))
  end
  b.stockLabel:Hide();b.marketLabel:Hide()
  b.nameLabel:SetWidth(width-182);b.infoLabel:SetWidth(width-60)
  local infoY=math.max(30,13+height(b.nameLabel,16))
  b.infoLabel:ClearAllPoints();b.infoLabel:SetPoint("TOPLEFT",b,"TOPLEFT",48,-infoY)
  local metricY=math.max(57,infoY+height(b.infoLabel,16)+10)
  b.rangeLabel:ClearAllPoints();b.rangeLabel:SetPoint("TOPLEFT",b,"TOPLEFT",48,-(metricY+81));b.rangeLabel:SetWidth(width-60)
  b.stockSummary=rawget(b,"stockSummary") or self:DisplayLabel(b,"GameFontHighlightSmall",48,116,width-60,"")
  b.stockSummary:Show();b.stockSummary:SetWidth(width-60)
  b.stockSummary:ClearAllPoints();b.stockSummary:SetPoint("TOPLEFT",b,"TOPLEFT",48,-(metricY+58))
  b.stockSummary:SetText(string.format(L("Vorrat genutzt (Einheiten)   Tasche %d    Bank %s    Zukauf %d"),d.bag,not self.db.includeBank and L("aus") or (d.bankUnknown and "?" or tostring(d.bank)),d.buy))
  local learning=entry.vendorRecipe and not entry.referenceOnly
  self:MetricStrip(b,{{label=string.format(L("Zukauf für %dx"),self:RequestedRecipeQuantity(key,entry.id))..(learning and L(" + Lernen") or ""),
      value=(learning and d.cost.cashComplete or (not learning and d.cost.missingBuy==0 and d.cost.unknownRecipes==0))
        and self:DisplayMoney(learning and d.cost.cash or d.cost.buy) or L("unvollständig")},
    {label=L("AH netto / Ergebnisstück"),value=self:DisplayMoney(d.market and not d.market.bound and d.market.net or nil),color={.55,.9,.7}},
    {label=L("Händler / Ergebnisstück"),value=self:DisplayMoney(d.market and d.market.vendor)}},48,metricY,width-60)
  b:SetScript("OnEnter",function() CP:ShowCraftTooltip(b,key,entry.id) end)
  local rh=height(b.rangeLabel,16);local h=math.max(164,metricY+86+rh)
  if not entry.referenceOnly then h=self:QuantityControl(b,key,entry.id,entry.active,h,width)
  elseif rawget(b,"quantityLabel") then b.quantityLabel:Hide();b.quantityInput:Hide();b.quantityReset:Hide();b.quantityCaption:Hide();b.followupNote:Hide() end
  b:SetHeight(h);if b.craftStripe then b.craftStripe:SetHeight(h-12) end
  return h
end
-- 2.1: the materials of a card as small tiles: icon, amount and name, where it comes from and how many you
-- have. Hovering a tile shows the item with your stock in bags, bank and on twinks.
local function itemIcon(id)
  if C_Item and type(C_Item.GetItemIconByID)=="function" then
    local ok,icon=pcall(C_Item.GetItemIconByID,id)
    if ok and icon then return icon end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function reagentTooltip(tile)
  local mat=tile.reagent
  if not (mat and GameTooltip) then return end
  GameTooltip:SetOwner(tile,"ANCHOR_RIGHT")
  if type(GameTooltip.SetItemByID)=="function" then pcall(GameTooltip.SetItemByID,GameTooltip,mat.item) else GameTooltip:SetText(CP:ItemName(mat.item)) end
  GameTooltip:AddLine(" ")
  local bags=CP:RawItemCount(mat.item,false)
  local bank,_,known=CP:BankCount(mat.item)
  local alts=CP.AltReachable and CP:AltReachable(mat.item) or 0
  local mail=CP:OwnMail(mat.item)
  local have=bags+bank+mail+alts
  GameTooltip:AddDoubleLine(L("Benötigt"),tostring(mat.count),.8,.8,.8,1,1,1)
  GameTooltip:AddDoubleLine(L("In den Taschen"),tostring(bags),.8,.8,.8,1,1,1)
  GameTooltip:AddDoubleLine(L("Auf der Bank"),known and tostring(bank) or "?",.8,.8,.8,1,1,1)
  if mail>0 then GameTooltip:AddDoubleLine(L("Im Briefkasten"),tostring(mail),.8,.8,.8,1,1,1) end
  if alts>0 then GameTooltip:AddDoubleLine(L("Bei Twinks"),tostring(alts),.8,.8,.8,1,1,1) end
  if have>=mat.count then GameTooltip:AddLine(L("Genug vorhanden"),.37,.88,.54)
  else GameTooltip:AddLine(string.format(L("Es fehlen %d"),mat.count-have),1,.65,.3) end
  if mat.note then GameTooltip:AddLine(L("Herstellung: ")..mat.note,.9,.75,.4,true) end
  GameTooltip:Show()
end

-- 2.1: a small aligned table inside a card: { {left, middle, right} }, e.g. class, talent trees, slot and rank.
function CP:InfoRows(b,rows,x,y,width)
  b.infoRows=rawget(b,"infoRows") or {}
  for _,r in ipairs(b.infoRows) do r.left:Hide();r.middle:Hide();r.right:Hide();r.line:Hide() end
  if not rows or #rows==0 then return 0 end
  -- narrow cards (the guild board's two columns) give the middle column more room
  local leftW=width<450 and 95 or 110
  local rightW=width<450 and 60 or math.min(230,math.floor(width*.36))
  local h=0
  for i,row in ipairs(rows) do
    local r=b.infoRows[i]
    if not r then
      r={left=self:DisplayLabel(b,"GameFontHighlightSmall",0,0,leftW,""),middle=self:DisplayLabel(b,"GameFontHighlightSmall",0,0,100,""),
        right=self:DisplayLabel(b,"GameFontHighlightSmall",0,0,rightW,"","RIGHT"),line=b:CreateTexture(nil,"ARTWORK")}
      r.line:SetHeight(1)
      b.infoRows[i]=r
    end
    r.line:SetColorTexture(CP:Warm(.20,.22,.26,1))
    r.line:ClearAllPoints();r.line:SetPoint("TOPLEFT",b,"TOPLEFT",x,-(y+h));r.line:SetWidth(width);r.line:SetShown(i>1)
    r.left:ClearAllPoints();r.left:SetPoint("TOPLEFT",b,"TOPLEFT",x+4,-(y+h+4));r.left:SetWidth(leftW-8);r.left:SetText(row[1] or "")
    r.middle:ClearAllPoints();r.middle:SetPoint("TOPLEFT",b,"TOPLEFT",x+leftW,-(y+h+4));r.middle:SetWidth(width-leftW-rightW-8);r.middle:SetText(row[2] or "")
    r.right:ClearAllPoints();r.right:SetPoint("TOPRIGHT",b,"TOPLEFT",x+width-4,-(y+h+4));r.right:SetWidth(rightW);r.right:SetText(row[3] or "")
    r.left:Show();r.middle:Show();r.right:Show()
    h=h+math.max(18,height(r.middle,12)+8)
  end
  return h
end

function CP:ReagentGrid(b,list,x,y,width)
  b.reagentTiles=rawget(b,"reagentTiles") or {}
  for _,t in ipairs(b.reagentTiles) do t:Hide() end
  if not list or #list==0 then return 0 end
  local cols=width>=640 and 3 or 2
  local gap=6
  local tileW=math.floor((width-(cols-1)*gap)/cols)
  local tileH=36
  for i,mat in ipairs(list) do
    local t=b.reagentTiles[i]
    if not t then
      t=CreateFrame("Button",nil,b,"BackdropTemplate")
      CP:Round(t,true)
      t.icon=t:CreateTexture(nil,"ARTWORK");t.icon:SetSize(26,26);t.icon:SetPoint("LEFT",t,"LEFT",5,0)
      t.name=self:DisplayLabel(t,"GameFontHighlightSmall",37,5,tileW-90,"");t.name:SetWordWrap(false)
      t.note=self:DisplayLabel(t,"GameFontDisableSmall",37,20,tileW-44,"");t.note:SetWordWrap(false)
      t.have=self:DisplayLabel(t,"GameFontHighlightSmall",0,5,50,"","RIGHT")
      t:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
      local h=t:GetHighlightTexture();if h then h:SetVertexColor(1,1,1,.06) end
      t:SetScript("OnEnter",reagentTooltip)
      t:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
      b.reagentTiles[i]=t
    end
    t.reagent=mat
    if type(t.SetBackdropColor)=="function" then t:SetBackdropColor(CP:Warm(.09,.10,.12,1));t:SetBackdropBorderColor(CP:Warm(.20,.22,.26,1)) end
    local col=(i-1)%cols
    local row=math.floor((i-1)/cols)
    t:ClearAllPoints();t:SetPoint("TOPLEFT",b,"TOPLEFT",x+col*(tileW+gap),-(y+row*(tileH+gap)))
    t:SetSize(tileW,tileH)
    t.icon:SetTexture(itemIcon(mat.item))
    t.name:SetWidth(tileW-92);t.note:SetWidth(tileW-44)
    t.name:SetText("|cffffd200"..mat.count.."×|r "..self:ItemName(mat.item))
    t.note:SetText(mat.note or L("Händler, Drop oder Sammeln"))
    local have=self:ItemCount(mat.item)
    t.have:ClearAllPoints();t.have:SetPoint("TOPRIGHT",t,"TOPRIGHT",-6,-5)
    t.have:SetText((have>=mat.count and "|cff5fe08a" or "|cffffa54d")..math.min(have,9999).."/"..mat.count.."|r")
    t:Show()
  end
  return math.ceil(#list/cols)*(tileH+gap)
end

function CP:LayoutVisualCard(b,entry,width)
  b:SetScript("OnEnter",nil)
  b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
  if rawget(b,"dataTable") then b.dataTable:Hide() end
  if entry.materialTable or entry.productionRows then
    for _,name in ipairs({"titleLabel","detailLabel","footLabel","marketLabel","craftIcon","craftStripe","craftDot"}) do if rawget(b,name) then b[name]:Hide() end end
    for _,p in ipairs(rawget(b,"metricPanels") or {}) do p:Hide() end
    b.dataTable=rawget(b,"dataTable") or CreateFrame("Frame",nil,b)
    b.dataTable:ClearAllPoints();b.dataTable:SetPoint("TOPLEFT",b,"TOPLEFT",0,-2);b.dataTable:Show()
    for _,name in ipairs({"tableHeaders","tableRows","productionHeaders","productionRows"}) do for _,part in ipairs(rawget(b.dataTable,name) or {}) do part:Hide() end end
    for _,name in ipairs({"planTitle","planTotalLabel","planTotal"}) do if rawget(b.dataTable,name) then b.dataTable[name]:Hide() end end
    if entry.productionRows then return self:DrawProductionTable(b.dataTable,entry.productionRows,entry.recipeKey,width),true end
    return self:DrawMaterialTable(b.dataTable,entry.materialTable,width,nil,entry.planSummary),true
  end
  for _,name in ipairs({"titleLabel","detailLabel","footLabel","craftIcon","craftStripe","craftDot"}) do if rawget(b,name) then b[name]:Show() end end
  if entry.grid and rawget(b,"craftStripe") then b.craftStripe:Hide() end
  for _,row in ipairs(rawget(b,"barRows") or {}) do for _,part in pairs(row) do part:Hide() end end
  if rawget(b,"titleLabel") and type(b.titleLabel.SetWidth)=="function" then b.titleLabel:SetWidth(width-70) end
  b.marketLabel:Hide()
  local y=math.max(30,10+height(b.titleLabel,16))
  b.detailLabel:ClearAllPoints();b.detailLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,-y);b.detailLabel:SetWidth(width-70)
  if (entry.reagents or entry.infoRows) and not entry.detail then b.detailLabel:Hide() else y=y+height(b.detailLabel,16)+10 end
  local info=self:InfoRows(b,entry.infoRows,55,y,width-70)
  if info>0 then y=y+info+8 end
  local tiles=self:ReagentGrid(b,entry.reagents,55,y,width-70)
  if tiles>0 then y=y+tiles+6 end
  if entry.bars then
    -- 0.2.3: value bars. A bar grows from the middle (zero) to the right for a gain and to the left for a
    -- loss; fromLeft bars grow from the left edge (a plain amount such as the sale price).
    for _,p in ipairs(rawget(b,"metricPanels") or {}) do p:Hide() end
    b.barRows=rawget(b,"barRows") or {}
    local barW=width-70
    for i,bar in ipairs(entry.bars) do
      local row=b.barRows[i]
      if not row then
        row={label=self:DisplayLabel(b,"GameFontDisableSmall",0,0,barW,""),value=self:DisplayLabel(b,"GameFontHighlightSmall",0,0,barW,""),
          track=b:CreateTexture(nil,"ARTWORK"),fill=b:CreateTexture(nil,"OVERLAY"),zero=b:CreateTexture(nil,"OVERLAY")}
        row.value:SetJustifyH("RIGHT")
        row.track:SetHeight(4);row.track:SetColorTexture(CP:Warm(.15,.17,.2,1))
        row.fill:SetHeight(4);row.zero:SetSize(1,8);row.zero:SetColorTexture(CP:Warm(.30,.34,.40,1))
        b.barRows[i]=row
      end
      row.label:ClearAllPoints();row.label:SetPoint("TOPLEFT",b,"TOPLEFT",55,-y);row.label:SetWidth(barW);row.label:SetText(bar.label or "")
      row.value:ClearAllPoints();row.value:SetPoint("TOPLEFT",b,"TOPLEFT",55,-y);row.value:SetWidth(barW);row.value:SetText(bar.value or "")
      local c=bar.color or {.86,.84,.80}
      if type(row.value.SetTextColor)=="function" then row.value:SetTextColor(c[1],c[2],c[3]) end
      row.track:ClearAllPoints();row.track:SetPoint("TOPLEFT",b,"TOPLEFT",55,-(y+16));row.track:SetWidth(barW)
      local frac=math.max(-1,math.min(1,tonumber(bar.frac) or 0))
      row.fill:ClearAllPoints()
      if bar.fromLeft then
        row.fill:SetPoint("TOPLEFT",row.track,"TOPLEFT",0,0);row.fill:SetWidth(math.max(1,barW*math.abs(frac)))
        row.zero:Hide()
      else
        local half=barW/2
        if frac>=0 then row.fill:SetPoint("TOPLEFT",row.track,"TOPLEFT",half,0) else row.fill:SetPoint("TOPRIGHT",row.track,"TOPLEFT",half,0) end
        row.fill:SetWidth(math.max(1,half*math.abs(frac)))
        row.zero:ClearAllPoints();row.zero:SetPoint("CENTER",row.track,"LEFT",half,0);row.zero:Show()
      end
      row.fill:SetColorTexture(c[1],c[2],c[3],1)
      row.label:Show();row.value:Show();row.track:Show();row.fill:SetShown(frac~=0)
      y=y+28
    end
    y=y+2
    if entry.tooltipItem then b:SetScript("OnEnter",function() CP:ShowCraftTooltip(b,entry.recipeKey or CP.db.view,entry.recipeID,entry.tooltipItem) end) end
  elseif entry.metrics then
    -- 0.2: a card with its own three figures (e.g. profit on the Endgame tab); the item tooltip stays on hover.
    self:MetricStrip(b,entry.metrics,55,y,width-70)
    y=y+58
    if entry.tooltipItem then b:SetScript("OnEnter",function() CP:ShowCraftTooltip(b,entry.recipeKey or CP.db.view,entry.recipeID,entry.tooltipItem) end) end
  elseif (entry.recipeID or entry.tooltipItem) and entry.showMarket==false then
    -- 0.2.1: tooltip on hover only, without the price strip (raid stock, wishlist).
    for _,p in ipairs(rawget(b,"metricPanels") or {}) do p:Hide() end
    local item=entry.tooltipItem or self:RecipeMarketOutput(entry.recipeKey or self.db.view,entry.recipeID)
    b:SetScript("OnEnter",function() CP:ShowCraftTooltip(b,entry.recipeKey or CP.db.view,entry.recipeID,item) end)
  elseif entry.recipeID or entry.tooltipItem then
    local item=entry.tooltipItem or self:RecipeMarketOutput(entry.recipeKey or self.db.view,entry.recipeID)
    local m=item and self:ItemMarket(item)
    self:MetricStrip(b,{{label=L("AH / Stück"),value=self:DisplayMoney(m and m.auction)},
      {label=L("AH netto / Stück"),value=self:DisplayMoney(m and not m.bound and m.net or nil),color={.55,.9,.7}},
      {label=L("Händler / Stück"),value=self:DisplayMoney(m and m.vendor)}},55,y,width-70)
    y=y+58
    b.marketLabel:ClearAllPoints();b.marketLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,-y);b.marketLabel:SetWidth(width-70)
    b.marketLabel:SetText(m and m.advice or L("Kein handelbares Ergebnis zugeordnet"));b.marketLabel:Show();y=y+height(b.marketLabel,16)+8
    b:SetScript("OnEnter",function() CP:ShowCraftTooltip(b,entry.recipeKey or CP.db.view,entry.recipeID,item) end)
  else
    for _,p in ipairs(rawget(b,"metricPanels") or {}) do p:Hide() end
    if entry.tooltipSpell then b:SetScript("OnEnter",function()
      if not GameTooltip then return end
      GameTooltip:SetOwner(b,"ANCHOR_RIGHT");if type(GameTooltip.SetSpellByID)=="function" then pcall(GameTooltip.SetSpellByID,GameTooltip,entry.tooltipSpell) end;GameTooltip:Show()
    end) end
  end
  b.footLabel:ClearAllPoints();b.footLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,-y);b.footLabel:SetWidth(width-70)
  return y+height(b.footLabel,14)+12
end
function CP:CostOutputRows(context)
  local rows,seen={},{}
  local function add(key,id)
    local output=self:RecipeMarketOutput(key,id)
    if output and not seen[output] then rows[#rows+1]={id=output,key=key,recipeID=id,name=self:RecipeName(key,id)};seen[output]=true end
  end
  if context.kind=="plan" then
    local p=self:PlanFor(context.key)
    if p.autoMode and p.autoRoute then for _,s in ipairs(p.autoRoute.intermediates or {}) do add(s.key or context.key,s.id) end
    else for id in pairs(p.crafts) do add(context.key,id) end end
  elseif context.kind=="camping" then for _,s in ipairs(self:CampingShopping().steps) do add(s.row.prof,s.row.id) end
  else add(context.key,context.id) end
  table.sort(rows,function(a,b) return a.name<b.name end);return rows
end
function CP:RenderCostDashboard(result,context)
  local f=self.costWindow
  f.caption:SetText(result.title)
  self:CostQuantityControls(f,context)
  local metricY=math.max(72,49+height(f.caption,16)+10)
  self:MetricStrip(f,{{label=L("Material-Zukauf"),value=self:DisplayMoney(result.buy)},
    {label=L("Lernen · einmalig"),value=self:DisplayMoney(result.fee)..(result.feeUnknown and " + ?" or "")},
    {label=L("JETZT BEZAHLEN"),value=(result.cashComplete and "" or L("Ab "))..self:DisplayMoney(result.cash),emphasis=true}},22,metricY,756)
  f.total=f.metricPanels[3].value
  f.notice:ClearAllPoints();f.notice:SetPoint("TOPLEFT",f,"TOPLEFT",22,-(metricY+58))
  f.notice:SetText(result.cashComplete and L("Zukauf und Lernkosten · Erlöse sind keine verfügbaren Einkaufsmittel") or L("Unvollständige Kalkulation · unbekannte Angaben sind keine Nullkosten"))
  if result.stale>0 or result.unknownAge>0 then
    f.notice:SetText((result.cashComplete and L("Zukauf und Lernkosten") or L("Unvollständige Kalkulation"))..L(" · AH-Preisstand prüfen"))
  end
  if result.unknownBank>0 then f.notice:SetText(L("Bankdaten unvollständig · nur erfasste Vorräte eingerechnet. AH-Werte sind Scanpreise.")) end
  f.scroll:ClearAllPoints();f.scroll:SetPoint("TOPLEFT",f,"TOPLEFT",22,-(metricY+68+height(f.notice,16)));f.scroll:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-44,74)
  local list=f.list;list.sections=rawget(list,"sections") or {};list.summary=rawget(list,"summary") or {}
  local y=0
  local function section(index,label)
    local t=list.sections[index] or CP:DisplayLabel(list,"GameFontNormal",0,0,730,"");list.sections[index]=t
    t:ClearAllPoints();t:SetPoint("TOPLEFT",list,"TOPLEFT",0,-y);t:SetText(label);y=y+30
  end
  section(1,L("Kosten einordnen"))
  local summaries={{L("Verbrauchte Vorräte · Netto-AH-Wert"),self:DisplayMoney(result.stockValue)..(result.missingStock>0 and " + ?" or "")},
    {L("Wirtschaftlicher Aufwand · kein zusätzlicher Zukauf"),self:DisplayMoney(result.economic)..(result.economicComplete and "" or " + ?")}}
  if result.sale>0 then
    summaries[#summaries+1]={L("Freigesetzte Vorräte · möglicher Nettoverkauf"),self:DisplayMoney(result.sale)}
    summaries[#summaries+1]={L("Saldo nach möglichem Verkauf"),self:DisplayMoney(result.balance)}
  end
  if result.points and result.points>0 then summaries[#summaries+1]={L("Aufwand / erwarteter Skillpunkt"),self:DisplayMoney(result.economic/result.points)..(result.economicComplete and "" or " + ?")} end
  for _,r in ipairs(list.summary) do r.label:Hide();r.value:Hide() end
  for i,entry in ipairs(summaries) do
    local r=list.summary[i] or {label=self:DisplayLabel(list,nil,0,0,490,""),value=self:DisplayLabel(list,"GameFontHighlight",510,0,220,"","RIGHT")};list.summary[i]=r
    r.label:ClearAllPoints();r.label:SetPoint("TOPLEFT",list,"TOPLEFT",0,-y);r.label:SetText(entry[1]);r.label:Show()
    r.value:ClearAllPoints();r.value:SetPoint("TOPLEFT",list,"TOPLEFT",510,-y);r.value:SetText(entry[2]);r.value:Show();y=y+math.max(24,height(r.label,16)+6)
  end
  y=y+16;section(2,L("Ergebnisse · Verkaufswerte pro Stück"))
  f.outputs=rawget(f,"outputs") or CreateFrame("Frame",nil,list);f.outputs:ClearAllPoints();f.outputs:SetPoint("TOPLEFT",list,"TOPLEFT",0,-y)
  local outputs=self:CostOutputRows(context)
  y=y+self:DrawMaterialTable(f.outputs,outputs,730,true)+16
  f.noOutput=rawget(f,"noOutput") or self:DisplayLabel(list,"GameFontDisableSmall",0,0,730,"")
  f.noOutput:SetShown(#outputs==0)
  if #outputs==0 then f.noOutput:ClearAllPoints();f.noOutput:SetPoint("TOPLEFT",list,"TOPLEFT",0,-y);f.noOutput:SetText(L("Kein handelbares Ergebnis zugeordnet"));y=y+30 end
  section(3,L("Materialien · Bedarf und Fehlmengen"))
  f.materialTable=rawget(f,"materialTable") or CreateFrame("Frame",nil,list);f.materialTable:ClearAllPoints();f.materialTable:SetPoint("TOPLEFT",list,"TOPLEFT",0,-y)
  local rows={};for _,m in ipairs(result.materials) do rows[#rows+1]=m end
  table.sort(rows,function(a,b) if (a.missing>0)~=(b.missing>0) then return a.missing>0 end;return CP:ItemName(a.id)<CP:ItemName(b.id) end)
  y=y+self:DrawMaterialTable(f.materialTable,rows,730)+18
  f.warnings=rawget(f,"warnings") or self:DisplayLabel(list,"GameFontDisableSmall",0,0,730,"")
  f.warnings:ClearAllPoints();f.warnings:SetPoint("TOPLEFT",list,"TOPLEFT",0,-y)
  f.warnings:SetText(string.format(L("Fehlende Preise: %d · alte Preise: %d · ohne Alter: %d"),result.missingBuy+result.missingStock,result.stale,result.unknownAge)
    .."\n"..L("Ungeklärte Rezept-/Materialangaben: ")..result.unknownRecipes.."\n"..self:BankStatus()
    ..(result.saleBlocked and ("\n"..L("Verkauf nicht angerechnet: Vergleich oder Preisstand unvollständig.")) or ""))
  list:SetHeight(y+height(f.warnings,48)+18)
end
function CP:CreateCostDashboard()
  local f=CreateFrame("Frame","CraftPilotProCostWindow",UIParent,"BackdropTemplate")
  f:SetSize(800,690);f:SetPoint("CENTER");f:SetFrameStrata("DIALOG");f:SetClampedToScreen(true);f:EnableMouse(true);f:SetMovable(true);f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart",f.StartMoving);f:SetScript("OnDragStop",f.StopMovingOrSizing)
  f:SetBackdrop(bg);f:SetBackdropColor(CP:Warm(.035,.055,.075,.99));CP:StyleWindow(f,CP:Warm(.4,.5,.57,1))
  self:DisplayLabel(f,"GameFontNormalLarge",22,18,440,L("Kostenkalkulation"))
  f.caption=self:DisplayLabel(f,"GameFontHighlight",22,46,735,"")
  f.notice=self:DisplayLabel(f,"GameFontDisableSmall",22,130,735,"")
  f.scroll=CreateFrame("ScrollFrame",nil,f,"UIPanelScrollFrameTemplate")
  f.list=CreateFrame("Frame",nil,f.scroll);f.list:SetSize(730,100);f.scroll:SetScrollChild(f.list)
  local hint=self:DisplayLabel(f,"GameFontDisableSmall",22,0,735,L("AH: letzter Scan · Bank: letzter Stand · Stückerlöse sind kein garantierter Gewinn. Bindung, Nachfrage und Reise prüfen."))
  hint:ClearAllPoints();hint:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",22,46)
  local refresh=CreateFrame("Button",nil,f,"BackdropTemplate");CP:StyleActionButton(refresh);refresh:SetSize(180,25);refresh:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",22,14);refresh:SetText(L("Neu berechnen"));refresh:SetScript("OnClick",function() CP:RefreshCostWindow() end)
  local add=CreateFrame("Button",nil,f,"BackdropTemplate");CP:StyleActionButton(add);add:SetSize(230,25);add:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",214,14);add:SetText(L("+ Fehlmengen zur Einkaufsliste"));add:SetScript("OnClick",function() CP:AddCostDeficits(CP.costContext) end)
  local shopping=CreateFrame("Button",nil,f,"BackdropTemplate");CP:StyleActionButton(shopping);shopping:SetSize(220,25);shopping:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",456,14);shopping:SetText(L("Manuelle Einkaufsliste"));shopping:SetScript("OnClick",function() CP:OpenPersonalShopping() end)
  local close=CP:StyleClose(CreateFrame("Button",nil,f,"UIPanelCloseButton"));close:SetPoint("TOPRIGHT",-5,-5);close:SetScript("OnClick",function() f:Hide() end)
  UISpecialFrames[#UISpecialFrames+1]="CraftPilotProCostWindow";return f
end
