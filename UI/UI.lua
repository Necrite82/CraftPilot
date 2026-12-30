-- CraftPilot main window (0.21 layout): one header row, four tabs, list + detail for recipes.
-- All widgets live in the table U so render functions stay within Lua 5.1's upvalue limit.
local _, CP = ...
local L=CP.L
local D = CP.Data

local W, H = 750, 676
local GOLD = "|cffffd878"
local MUTED = "|cff9dabb8"
local RESET = "|r"
local SKILL_COLORS = {orange={1,.5,.25},yellow={1,.82,0},green={.25,.75,.25},grey={.62,.62,.62}}
-- The game font has no arrow glyphs; use client textures instead.
local ARROW_DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-3|t"
local ARROW_UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:3|t"
-- the arrow of the spell book is a small stone button and does not suit the glass
local function arrowRight() return CP.glass and ">" or "|TInterface\\Buttons\\UI-SpellbookIcon-NextPage-Up:12:12:0:0|t" end
local EXPAND = "|TInterface\\Buttons\\UI-PlusButton-Up:12:12:0:0|t "
local COLLAPSE = "|TInterface\\Buttons\\UI-MinusButton-Up:12:12:0:0|t "
local DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local U = {buttons={}, rows={}, trainerRows={}, recipeRows={}, vendorRows={}, cards={}, listRows={},
  learnRows={}, stageButtons={}, profItems={}, filterItems={}, detail={}}

local flat = {bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=1}
local PALETTE = {
  window={.082,.094,.114}, sidebar={.071,.082,.102}, panel={.102,.122,.153}, raised={.137,.165,.200},
  border={.188,.216,.255}, gold={.937,.816,.541}, text={.922,.910,.882}, muted={.663,.678,.714},
}

local function text(parent, font, x, y, width, value)
  local node = parent:CreateFontString(nil, "OVERLAY", CP:Font(font))
  node:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  node:SetWidth(width)
  node:SetJustifyH("LEFT")
  node:SetText(value or "")
  return node
end

local function panel(parent, shade)
  local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  CP:Round(p)
  local c = PALETTE[shade or "panel"]
  p:SetBackdropColor(c[1], c[2], c[3], 1)
  p:SetBackdropBorderColor(PALETTE.border[1], PALETTE.border[2], PALETTE.border[3], 1)
  return p
end

local function button(parent, width, height, x, y, caption, callback)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  CP:StyleActionButton(b)
  b:SetSize(width, height)
  b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
  b:SetText(caption)
  b:SetScript("OnClick", callback)
  local stateFrame=CreateFrame("Frame",nil,b)
  stateFrame:SetAllPoints(b)
  local marker=stateFrame:CreateTexture(nil,"OVERLAY")
  marker:SetSize(3,height-8)
  marker:SetPoint("LEFT",stateFrame,"LEFT",2,0)
  marker:SetColorTexture(.91,.68,.31,1)
  marker:Hide()
  b.selectionMarker=marker
  U.buttons[#U.buttons+1] = b
  return b
end

-- Own-styled controls for tabs, segments and primary actions.
local function plain(parent,width,height,caption,callback)
  local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
  CP:StyleActionButton(b)
  b:SetSize(width,height)
  b:SetText(caption)
  b:SetScript("OnClick",callback)
  return b
end
local function segmentMarker(b)
  local m={on=false}
  function m:SetShown(v) self.on=v and true or false;CP:StyleSegment(b,self.on) end
  function m:Show() self:SetShown(true) end
  function m:Hide() self:SetShown(false) end
  function m:IsShown() return self.on end
  return m
end
local function segment(parent,width,height,caption,callback)
  local b=plain(parent,width,height,caption,callback)
  b.selectionMarker=segmentMarker(b)
  CP:StyleSegment(b,false)
  return b
end
local function primary(b)
  if CP.StylePrimaryButton then CP:StylePrimaryButton(b) end
  return b
end
local function primaryButton(parent,width,height,caption,callback)
  local b=plain(parent,width,height,caption,callback)
  b.selectionMarker={SetShown=function() end,Show=function() end,Hide=function() end,IsShown=function() return false end}
  return primary(b)
end
local function setPrimaryEnabled(b,on)
  b:SetEnabled(on)
  primary(b)
end
local function dot(texture,color)
  if type(texture.SetTexture)=="function" then texture:SetTexture(DOT) end
  if type(texture.SetVertexColor)=="function" then texture:SetVertexColor(color[1],color[2],color[3],1) end
end

local function place(c,x,y,w,h)
  c:ClearAllPoints();c:SetPoint("TOPLEFT",U.stage,"TOPLEFT",x,-y)
  if w then c:SetWidth(w) end
  if h then c:SetHeight(h) end
end

local function tooltip(owner,title,lines)
  owner:SetScript("OnEnter",function()
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner,"ANCHOR_BOTTOM")
    GameTooltip:SetText(type(title)=="function" and title() or title)
    for _,line in ipairs(type(lines)=="function" and lines() or lines or {}) do
      if type(line)=="table" then
        local c=line.color or {1,1,1}
        if line.right then GameTooltip:AddDoubleLine(line.left,line.right,c[1],c[2],c[3],1,1,1)
        else GameTooltip:AddLine(line.left,c[1],c[2],c[3],line.wrap==true) end
      else GameTooltip:AddLine(line,1,1,1,true) end
    end
    GameTooltip:Show()
  end)
  owner:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
end

local function colorOf(entry)
  local chance=type(entry.chance)=="number" and entry.chance or 0
  if entry.referenceOnly then return "grey" end
  if chance>=.99 then return "orange" elseif chance>=.6 then return "yellow" elseif chance>0 then return "green" end
  return "grey"
end

function CP:CompactMoney(value)
  if type(value)~="number" then return "?" end
  local amount=math.max(0,math.floor(value+.5))
  local g,s,c=math.floor(amount/10000),math.floor(amount%10000/100),amount%100
  local icon=function(n,kind) return n.."|TInterface\\MoneyFrame\\UI-"..kind.."Icon:11:11:0:0|t" end
  if g>0 then return icon(g,"Gold")..(s>0 and (" "..icon(s,"Silver")) or "") end
  if s>0 then return icon(s,"Silver")..(c>0 and (" "..icon(c,"Copper")) or "") end
  return icon(c,"Copper")
end

-- Window ----------------------------------------------------------------------------------------------------
local frame = CreateFrame("Frame", "CraftPilotProMainFrame", UIParent, "BackdropTemplate")
U.frame=frame
frame:SetSize(W, H)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
CP:Round(frame)
frame:SetMovable(true)
frame:EnableMouse(true)
if type(frame.SetResizable)=="function" then frame:SetResizable(true) end
if type(frame.SetResizeBounds)=="function" then
  frame:SetResizeBounds(750,570,1100,930)
elseif type(frame.SetMinResize)=="function" then
  frame:SetMinResize(750,570)
  if type(frame.SetMaxResize)=="function" then frame:SetMaxResize(1100,930) end
end
if type(frame.SetClampedToScreen)=="function" then frame:SetClampedToScreen(true) end
-- Above unit frames and action bars (MEDIUM/LOW), below dialogs and popups (DIALOG).
if type(frame.SetFrameStrata)=="function" then frame:SetFrameStrata("HIGH") end
if type(frame.SetToplevel)=="function" then frame:SetToplevel(true) end
frame:Hide()
CP.frame = frame
if type(UISpecialFrames)=="table" then
  table.insert(UISpecialFrames, "CraftPilotProMainFrame")
end

-- The pages lie on the stage: the whole window, in the cockpit only its screen.
local stage=CreateFrame("Frame",nil,frame)
stage:SetAllPoints(frame)
U.stage=stage;CP.stage=stage
local function startMove() if type(frame.StartMoving)=="function" then frame:StartMoving() end end
local function stopMove()
  if type(frame.StopMovingOrSizing)=="function" then frame:StopMovingOrSizing() end
  if CP.glass then CP.Cockpit.Settle(frame) end
  if CP.SaveWindowPosition then CP:SaveWindowPosition() end
end

-- Header: logo, name, profession menu, skill bar, price status, settings, close ---------------------------------
local header = CreateFrame("Frame", nil, stage, "BackdropTemplate")
U.header=header
header:SetHeight(54)
header:SetPoint("TOPLEFT", stage, "TOPLEFT", 1, -1)
header:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -1, -1)
header:EnableMouse(true)
header:RegisterForDrag("LeftButton")
header:SetScript("OnDragStart",startMove)
header:SetScript("OnDragStop",stopMove)
-- Keep artwork on its own child frame, apart from the header's regions.
local brandFrame=CreateFrame("Frame","CraftPilotProBrandFrame",header)
brandFrame:SetSize(30,30)
brandFrame:SetPoint("LEFT",header,"LEFT",12,0)
local brand=brandFrame:CreateTexture(nil,"ARTWORK")
brand:SetAllPoints(brandFrame)
brand:SetTexture("Interface\\AddOns\\CraftPilotPro\\Media\\CraftPilot")
U.title = text(header, "GameFontNormalLarge", 50, -17, 110, "CraftPilot")

U.profButton=button(header,180,30,160,-12,"",function()
  U.profMenu:SetShown(not U.profMenu:IsShown());U.filterMenu:Hide()
  if U.profMenu:IsShown() then CP:RenderProfessionMenu() end
end)
U.profMenu=panel(stage,"raised")
U.profMenu:SetFrameStrata("DIALOG")
U.profMenu:SetSize(230,40)
U.profMenu:Hide()
U.profMenu.ownLabel=text(U.profMenu,"GameFontDisableSmall",10,-8,200,L("Deine Berufe"))
U.profMenu.otherLabel=text(U.profMenu,"GameFontDisableSmall",10,-8,200,L("Weitere Berufe"))
for i,key in ipairs(D.order) do
  local item=button(U.profMenu,214,26,8,-8,"",function()
    U.profMenu:Hide()
    CP:ChangeView(key,false)
  end)
  item.professionKey=key
  U.profItems[i]=item
end

-- Opening the game's profession window is protected for addons. A secure spell button casts the
-- profession spell like a click in the spellbook would. These buttons hang on UIParent (never on
-- the CraftPilot window, which must stay closable in combat) and are hidden whenever combat starts.
local PROFESSION_SPELLS={alchemy=2259,blacksmithing=2018,enchanting=7411,engineering=4036,leatherworking=2108,
  tailoring=3908,cooking=2550,firstaid=3273,mining=2656}
function CP:ProfessionSpellName(key)
  local id=PROFESSION_SPELLS[key];if not id then return nil end
  local name
  if C_Spell and type(C_Spell.GetSpellName)=="function" then local ok,v=pcall(C_Spell.GetSpellName,id);if ok then name=v end end
  if not name and type(GetSpellInfo)=="function" then local ok,v=pcall(GetSpellInfo,id);if ok then name=v end end
  return type(name)=="string" and name~="" and name or nil
end
local function inCombat() return type(InCombatLockdown)=="function" and InCombatLockdown() end
U.secure={}
local function hideSecure()
  if inCombat() then return end
  -- Hide and unanchor: a secure button still anchored to the window makes the window itself protected in combat.
  for _,s in ipairs(U.secure) do s:Hide();if type(s.ClearAllPoints)=="function" then s:ClearAllPoints() end end
end
U.hideSecure=hideSecure
local function secureButton(i)
  local s=U.secure[i]
  if s then return s end
  s=CreateFrame("Button","CraftPilotProProfessionCast"..i,UIParent,"SecureActionButtonTemplate")
  if type(s.SetFrameStrata)=="function" then s:SetFrameStrata("DIALOG") end
  if type(s.SetFrameLevel)=="function" then s:SetFrameLevel(60) end
  if type(s.RegisterForClicks)=="function" then s:RegisterForClicks("AnyUp","AnyDown") end
  s:SetAttribute("type","spell")
  s:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
  local h=s:GetHighlightTexture();if h then h:SetVertexColor(CP:Warm(.35,.55,.75,.16)) end
  s:SetScript("PostClick",function(self,_,down)
    if down then return end
    U.profMenu:Hide()
    if self.professionKey then CP:ChangeView(self.professionKey,false) end
  end)
  s:Hide()
  U.secure[i]=s
  return s
end
U.profMenu:SetScript("OnHide",hideSecure)
local combatWatcher=CreateFrame("Frame")
pcall(combatWatcher.RegisterEvent,combatWatcher,"PLAYER_REGEN_DISABLED")
combatWatcher:SetScript("OnEvent",function()
  -- Still allowed while this event runs; afterwards secure frames are locked.
  for _,s in ipairs(U.secure) do s:Hide();if type(s.ClearAllPoints)=="function" then s:ClearAllPoints() end end
  if U.profMenu then U.profMenu:Hide() end
end)

U.skillBar=CreateFrame("StatusBar",nil,header)
U.skillBar:SetHeight(6)
if type(U.skillBar.SetStatusBarTexture)=="function" then U.skillBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8") end
if type(U.skillBar.SetMinMaxValues)=="function" then U.skillBar:SetMinMaxValues(0,300) end
if type(U.skillBar.SetStatusBarColor)=="function" then U.skillBar:SetStatusBarColor(.88,.69,.31,1) end
U.skillTrack=U.skillBar:CreateTexture(nil,"BACKGROUND")
U.skillTrack:SetAllPoints(U.skillBar)
U.skillTrack:SetColorTexture(CP:Warm(.15,.17,.2,1))
U.skillText=text(header,"GameFontHighlightSmall",0,0,90,"")
U.skillText:SetJustifyH("RIGHT")
U.skillHover=CreateFrame("Frame",nil,header)
U.skillHover:EnableMouse(true)
tooltip(U.skillHover,function() return U.skillTitle or "" end,function() return U.skillLines or {} end)

U.priceChip=CreateFrame("Frame",nil,header,"BackdropTemplate")
CP:Round(U.priceChip)
U.priceChip:SetSize(92,22)
U.priceChip:EnableMouse(true)
U.priceDot=U.priceChip:CreateTexture(nil,"OVERLAY")
U.priceDot:SetSize(7,7)
U.priceDot:SetPoint("LEFT",U.priceChip,"LEFT",8,0)
U.priceText=text(U.priceChip,"GameFontHighlightSmall",20,-5,68,"")
tooltip(U.priceChip,L("Auktionshauspreise"),function() return {U.priceDetail or "",U.bankDetail or ""} end)

U.gear=button(header,30,30,0,0,"|TInterface\\Icons\\INV_Misc_Gear_01:16:16|t",function() CP:ToggleSettings() end)
tooltip(U.gear,L("Einstellungen"))
U.help=button(header,30,30,0,0,"?",function() CP:ToggleHelp() end)
tooltip(U.help,L("Hilfe"))
U.close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
U.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -12)

local resizeGrip=CreateFrame("Button",nil,frame)
resizeGrip:SetSize(18,18)
resizeGrip:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-2,2)
if type(resizeGrip.SetNormalTexture)=="function" then
  resizeGrip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  resizeGrip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  resizeGrip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
end
resizeGrip:SetScript("OnMouseDown",function()
  if type(frame.StartSizing)=="function" then frame:StartSizing("BOTTOMRIGHT") end
end)
resizeGrip:SetScript("OnMouseUp",stopMove)

-- Tabs ------------------------------------------------------------------------------------------------------
U.tabs={
  {key="now", label=L("Jetzt skillen")},
  {key="plan", label=L("Plan & Einkauf")},
  {key="trainers", label=L("Lehrer & Händler")},
  {key="recipes", label=L("Rezepte")},
  {key="camping", label=L("Camping")},
  {key="twinks", label=L("Twinks")},
  {key="endgame", label=L("Endgame")},
  {key="items", label=L("Gegenstände")},
}
-- 0.2.2: navigation in a sidebar on the left of the window instead of tabs on top. The sidebar is a child of the
-- window, attached to its left edge: it moves, hides and scales with it, and the window keeps its own layout.
local SIDE=180
U.tabIcons={now="Interface\\Icons\\INV_Misc_PocketWatch_01",plan="Interface\\Icons\\INV_Misc_Note_01",
  trainers="Interface\\Icons\\INV_Misc_Map_01",camping="Interface\\Icons\\Spell_Fire_Fire",
  twinks="Interface\\Icons\\INV_Misc_Head_Human_01",endgame="Interface\\Icons\\INV_Misc_Coin_02",
  items="Interface\\Icons\\INV_Misc_Book_09",recipes="Interface\\Icons\\INV_Scroll_05",
  settings="Interface\\Icons\\INV_Misc_Gear_01",help="Interface\\Icons\\INV_Misc_QuestionMark"}
local side=CreateFrame("Frame","CraftPilotProSidebar",frame,"BackdropTemplate")
U.side=side
side:SetWidth(SIDE)
side:SetPoint("TOPRIGHT",frame,"TOPLEFT",1,0)
side:SetPoint("BOTTOMRIGHT",frame,"BOTTOMLEFT",1,0)
CP:Round(side)
-- Solid backing under the sidebar: it hangs outside the window, so a skin's see-through panel style (or a
-- translucent backdrop) would let unit frames and other addons show through. Inset keeps the round corners.
-- 1.2.1: its own frame below the sidebar, so no skin can hide or fade it.
U.sideBase=CreateFrame("Frame",nil,frame)
U.sideBase:SetPoint("TOPLEFT",side,"TOPLEFT",3,-3);U.sideBase:SetPoint("BOTTOMRIGHT",side,"BOTTOMRIGHT",-3,3)
if type(U.sideBase.SetFrameLevel)=="function" and type(side.GetFrameLevel)=="function" then U.sideBase:SetFrameLevel(math.max(0,(side:GetFrameLevel() or 1)-1)) end
U.sideBacking=U.sideBase:CreateTexture(nil,"BACKGROUND",nil,-8)
U.sideBacking:SetAllPoints(U.sideBase)
side:EnableMouse(true)
if type(side.RegisterForDrag)=="function" then side:RegisterForDrag("LeftButton") end
side:SetScript("OnDragStart",startMove)
side:SetScript("OnDragStop",stopMove)
-- The window stays on screen together with its sidebar.
if type(frame.SetClampRectInsets)=="function" then frame:SetClampRectInsets(-SIDE,0,0,0) end
U.sideBrand=CreateFrame("Frame",nil,side);U.sideBrand:SetSize(30,30);U.sideBrand:SetPoint("TOPLEFT",side,"TOPLEFT",14,-14)
local sideLogo=U.sideBrand:CreateTexture(nil,"ARTWORK");sideLogo:SetAllPoints(U.sideBrand)
sideLogo:SetTexture("Interface\\AddOns\\CraftPilotPro\\Media\\CraftPilot")
U.sideTitle=text(side,"GameFontNormalLarge",52,-14,SIDE-60,"CraftPilot")
U.sideTitle:SetTextColor(PALETTE.gold[1],PALETTE.gold[2],PALETTE.gold[3])
U.sideSub=text(side,"GameFontDisableSmall",52,-33,SIDE-60,L("Berufsbegleiter"))
local function navButton(key,caption,callback)
  local b=CreateFrame("Button",nil,side)
  b:SetSize(SIDE-16,34)
  b.bg=b:CreateTexture(nil,"BACKGROUND");b.bg:SetAllPoints(b);b.bg:SetColorTexture(1,1,1,0)
  b.hl=b:CreateTexture(nil,"HIGHLIGHT");b.hl:SetAllPoints(b);b.hl:SetColorTexture(1,1,1,.05)
  b.selectionMarker=b:CreateTexture(nil,"BORDER")
  b.selectionMarker:SetWidth(2)
  b.selectionMarker:SetPoint("TOPLEFT",b,"TOPLEFT",0,-3)
  b.selectionMarker:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",0,3)
  b.selectionMarker:SetColorTexture(.902,.741,.412,1)
  b.icon=b:CreateTexture(nil,"ARTWORK");b.icon:SetSize(20,20);b.icon:SetPoint("LEFT",b,"LEFT",9,0)
  b.icon:SetTexture(U.tabIcons[key]);if type(b.icon.SetTexCoord)=="function" then b.icon:SetTexCoord(.08,.92,.08,.92) end
  local label=b:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormal"))
  label:SetPoint("LEFT",b,"LEFT",36,0);label:SetPoint("RIGHT",b,"RIGHT",key=="endgame" and -25 or -5,0);label:SetJustifyH("LEFT")
  if type(b.SetFontString)=="function" then b:SetFontString(label) end
  b.label=label;b:SetText(caption)
  b.badge=b:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlightSmall"));b.badge:SetPoint("RIGHT",b,"RIGHT",-8,0)
  b.badge:SetTextColor(.94,.82,.54)
  b:SetScript("OnClick",callback)
  return b
end
U.tabButtons={}
for i,t in ipairs(U.tabs) do
  local b=navButton(t.key,t.label,function() CP:OpenTab(t.key) end)
  b:SetPoint("TOPLEFT",side,"TOPLEFT",8,-124-(i-1)*36)
  U.tabButtons[i]=b
end
U.sideSettings=navButton("settings",L("Einstellungen"),function() CP:ToggleSettings() end)
U.sideSettings.craftNav="settings"
U.sideSettings:SetPoint("BOTTOMLEFT",side,"BOTTOMLEFT",8,96)
U.sideHelp=navButton("help",L("Hilfe"),function() CP:ToggleHelp() end)
U.sideHelp.craftNav="help"
U.sideHelp:SetPoint("BOTTOMLEFT",side,"BOTTOMLEFT",8,60)
U.sideLine=side:CreateTexture(nil,"ARTWORK");U.sideLine:SetHeight(1)
U.sideLine:SetPoint("BOTTOMLEFT",side,"BOTTOMLEFT",1,54);U.sideLine:SetPoint("BOTTOMRIGHT",side,"BOTTOMRIGHT",-1,54)
U.sideLine:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
U.sideFoot=text(side,"GameFontDisableSmall",14,0,SIDE-24,"")
U.sideFoot:ClearAllPoints();U.sideFoot:SetPoint("BOTTOMLEFT",side,"BOTTOMLEFT",14,12)
-- Discord: a quiet link above the version; click shows it ready to copy.
U.sideDiscord=CreateFrame("Button",nil,side)
U.sideDiscord:SetSize(SIDE-24,16);U.sideDiscord:SetPoint("BOTTOMLEFT",side,"BOTTOMLEFT",14,32)
U.sideDiscord.label=text(U.sideDiscord,"GameFontHighlightSmall",0,0,SIDE-24,"|cff8fa8ff"..L("Discord-Community").."|r")
U.sideDiscord:SetScript("OnClick",function() CP:OpenDiscordLink() end)
tooltip(U.sideDiscord,L("Discord-Community"),function() return {CP.discordURL,L("Anklicken: Link zum Kopieren")} end)
-- Page title where the tabs used to be.
U.tabLine=stage:CreateTexture(nil,"ARTWORK")
U.tabLine:SetHeight(1)
U.tabLine:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
-- On the header itself: text on the main frame would sit beneath the header's own background.
U.pageTitle=text(header,"GameFontNormalLarge",19,-60,W-200,"")
U.pageTitle:SetTextColor(PALETTE.gold[1],PALETTE.gold[2],PALETTE.gold[3])
U.pageSub=text(header,"GameFontHighlightSmall",19,-80,W-200,"")
U.pageSub:SetTextColor(PALETTE.muted[1],PALETTE.muted[2],PALETTE.muted[3])
U.rangeChip=panel(header,"raised")
U.rangeChip:SetSize(140,22)
U.rangeChip:SetPoint("TOPRIGHT",header,"TOPRIGHT",-46,-12)
U.rangeChip.label=text(U.rangeChip,"GameFontHighlightSmall",8,-5,124,"")
U.rangeChip.label:SetJustifyH("CENTER")
U.rangeChip:Hide()
-- 0.2.3: how many items are reserved for plans, keep-for-later and the raid stock; a click opens the list.
U.reservedChip=CreateFrame("Button",nil,header,"BackdropTemplate")
CP:Round(U.reservedChip,true);U.reservedChip:SetSize(150,22)
U.reservedText=text(U.reservedChip,"GameFontHighlightSmall",10,-5,132,"")
U.reservedChip:SetScript("OnClick",function() CP:OpenTab("reservations") end)
tooltip(U.reservedChip,L("Reservierte Gegenstände"),function() return {L("Markiert in Taschen und Bank, mit Warnung beim Verkaufen, Zerstören, Entzaubern und Verschicken."),L("Anklicken: Vorratsreservierung öffnen")} end)
-- 2.0: four areas as tabs on the bottom edge (Blizzard's panel tabs), their pages in the second header row.
-- The classic sidebar layout stays available under Settings > Window layout.
function CP:NewDesign()
  return self.db~=nil and (self.db.ui.layout=="wow" or self:CockpitLayout())
end
-- The same areas and pages in the case of an instrument.
function CP:CockpitLayout()
  return self.db~=nil and self.db.ui.layout=="cockpit"
end
U.areas={
  {key="skill",label=L("Skillen"),pages={{"now",L("Jetzt")},{"crafts",L("Route")},{"details",L("Details")}}},
  {key="goals",label=L("Ziele"),pages={{"projects",L("Projekte")},{"raid",L("Raid-Vorrat")},{"camping",L("Camping")},{"order",L("Reihenfolge")}}},
  {key="basket",label=L("Korb"),pages={{"list",L("Einkaufen")},{"leftovers",L("Verwerten")}}},
  {key="book",label=L("Rezepte"),pages={{"collection",L("Sammlung")},{"trainers",L("Lehrer")},{"merchants",L("Händler")},
    {"tour",L("Lerntour")},{"spec",L("Spezialisierung")},{"gold",L("Gold")}}},
  -- 2.1: what the professions are for at level 60, and who in the guild makes what.
  {key="endgame",label=L("Endgame"),pages={{"epics",L("Epische Rezepte")},{"bis",L("BiS")},{"cooldowns",L("Cooldowns")},
    {"keymats",L("Materialien")},{"guild",L("Gilde")},{"wishlist",L("Wunschliste")}}},
}
U.areaByKey={}
for _,area in ipairs(U.areas) do U.areaByKey[area.key]=area end
U.areaTabs={}
for i,area in ipairs(U.areas) do
  local ok,b=pcall(CreateFrame,"Button","CraftPilotProAreaTab"..i,frame,"PanelTabButtonTemplate")
  local fallback=not ok or not b
  if fallback then b=segment(frame,110,28,area.label,function() end) end
  b.fallbackTab=fallback
  if type(b.SetID)=="function" then b:SetID(i) end
  b:SetText(area.label)
  b:SetScript("OnClick",function() CP:OpenArea(area.key) end)
  if i==1 then b:SetPoint("TOPLEFT",frame,"BOTTOMLEFT",12,2)
  else b:SetPoint("LEFT",U.areaTabs[i-1],"RIGHT",b.fallbackTab and 4 or -14,0) end
  b:Hide()
  U.areaTabs[i]=b
end
U.areaPages={}
-- With or without purchases: the auction house, or only your own things and what you farm.
U.buying={segment(header,98,26,L("Mit Zukauf"),function() CP:SetBuying(true) end),segment(header,98,26,L("Ohne Zukauf"),function() CP:SetBuying(false) end)}
tooltip(U.buying[1],L("Mit Zukauf"),function() return {L("Fehlendes Material kommt aus dem Auktionshaus oder vom Händler, der günstigste Weg gewinnt.")} end)
tooltip(U.buying[2],L("Ohne Zukauf"),function() return {L("Skillen ohne Gold für Material: zuerst dein Vorrat, der Rest wird gefarmt, mit dem besten Gebiet dafür."),L("Nur Kleinteile vom Händler und das Lernen kosten noch etwas.")} end)
for _,b in ipairs(U.buying) do b:Hide() end
CP.buyingSwitch=U.buying
for i=1,6 do
  local b=segment(header,112,26,"",function(self) CP:OpenArea(CP.db.ui.area or "skill",self.pageKey) end)
  b.craftPage=true
  b:Hide()
  U.areaPages[i]=b
end
U.twinksButton=button(header,64,26,0,0,L("Twinks"),function() CP:OpenTab("twinks") end)
U.twinksButton:Hide()
-- Endgame: four sub-pages as segment buttons.
U.endgamePages={{key="profit",label=L("Gewinn")},{key="stock",label=L("Raid-Vorrat")},{key="wish",label=L("Wunschliste")},{key="favor",label=L("Merchant's Favor")}}
U.endgameButtons={}
for i,p in ipairs(U.endgamePages) do
  local b=segment(stage,128,26,p.label,function() CP.db.ui.endgamePage=p.key;CP:Render() end)
  b:Hide()
  U.endgameButtons[i]=b
end
-- 1.2.0: item database – three pages, a search field and "back to the results".
U.itemPages={{key="search",label=L("Suchen")},{key="build",label=L("Jetzt herstellbar")},{key="watch",label=L("Merkliste")}}
U.itemButtons={}
for i,p in ipairs(U.itemPages) do
  local b=segment(stage,128,26,p.label,function() CP.db.ui.itemPage=p.key;CP:Render() end)
  b:Hide()
  U.itemButtons[i]=b
end
U.itemSearch=CP:StyleField(CreateFrame("EditBox","CraftPilotProItemSearch",stage,"InputBoxTemplate"))
U.itemSearch:SetSize(260,24);U.itemSearch:SetAutoFocus(false);U.itemSearch:Hide()
U.itemPlaceholder=text(U.itemSearch,"GameFontDisableSmall",3,-6,130,L("Gegenstand suchen"))
U.itemSearch:SetScript("OnTextChanged",function(self,user)
  U.itemPlaceholder:SetShown((self:GetText() or "")=="")
  if not user then return end
  CP.db.ui.itemQuery=self:GetText();CP.db.ui.itemSelected=nil
  CP.db.ui.itemPage="search" -- typing searches, whatever item page is open
  if CP:NewDesign() then CP.db.ui.tab="items" end
  if CP.itemSearchTimer and CP.itemSearchTimer.Cancel then CP.itemSearchTimer:Cancel() end
  if C_Timer and type(C_Timer.NewTimer)=="function" then CP.itemSearchTimer=C_Timer.NewTimer(.25,function() CP:Render() end) else CP:Render() end
end)
U.itemSearch:SetScript("OnEnterPressed",function(self) self:ClearFocus();CP:Render() end)
U.itemSearch:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
CP.itemSearchBox=U.itemSearch
U.itemResults=segment(stage,150,26,L("Zu den Ergebnissen"),function() CP.db.ui.itemSelected=nil;CP:Render() end)
U.itemResults:Hide()
U.recipeToolbar=CreateFrame("Frame",nil,stage)
U.recipeToolbar:SetPoint("TOPLEFT",stage,"TOPLEFT",18,-104)
U.recipeToolbar:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-18,-104)
U.recipeToolbar:SetHeight(66)
U.recipeToolbar:Hide()
U.collectionSearch=CP:StyleField(CreateFrame("EditBox","CraftPilotProRecipeSearch",U.recipeToolbar,"InputBoxTemplate"))
U.collectionSearch:SetSize(228,24)
U.collectionSearch:SetPoint("LEFT",U.recipeToolbar,"TOPLEFT",8,-13)
U.collectionSearch:SetAutoFocus(false)
U.collectionPlaceholder=text(U.collectionSearch,"GameFontDisableSmall",3,-6,212,L("Rezept suchen"))
U.collectionSearch:SetScript("OnTextChanged",function(field,user)
  local query=field:GetText() or ""
  U.collectionPlaceholder:SetShown(query=="")
  if not user then return end
  local view=CP:CollectionView(CP.db.view)
  view.query=query;view.knownPage=1;view.missingPage=1;view.pendingPage=1
  -- Same pause as the item search: one redraw after typing, not one per letter.
  if CP.collectionSearchTimer and CP.collectionSearchTimer.Cancel then CP.collectionSearchTimer:Cancel() end
  if C_Timer and type(C_Timer.NewTimer)=="function" then CP.collectionSearchTimer=C_Timer.NewTimer(.25,function() CP:Render() end) else CP:Render() end
end)
U.collectionSearch:SetScript("OnEnterPressed",function(field) field:ClearFocus();CP:Render() end)
U.collectionSearch:SetScript("OnEscapePressed",function(field) field:ClearFocus() end)
U.collectionMap=button(U.recipeToolbar,138,26,0,0,L("Karte · Fehlende"),function() CP:ShowCollectionMap(CP.db.view) end)
U.collectionMap:ClearAllPoints()
U.collectionMap:SetPoint("TOPRIGHT",U.recipeToolbar,"TOPRIGHT",0,0)
U.collectionTour=button(U.recipeToolbar,116,26,0,0,L("Sammeltour"),function() CP:StartCollectionTour(CP.db.view) end)
U.collectionTour:ClearAllPoints()
U.collectionTour:SetPoint("RIGHT",U.collectionMap,"LEFT",-8,0)
U.collectionFilters={}
for i,filter in ipairs(CP.CollectionKinds) do
  local b=segment(U.recipeToolbar,74,26,L(filter.label),function()
    CP.db.ui.collectFilter=filter.key
    local view=CP:CollectionView(CP.db.view)
    view.knownPage=1;view.missingPage=1;view.pendingPage=1
    CP:Render()
  end)
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT",U.recipeToolbar,"TOPLEFT",(i-1)*76,-34)
  U.collectionFilters[i]=b
end
U.collectionLocal=segment(U.recipeToolbar,128,26,L("Nur dieses Gebiet"),function()
  local view=CP:CollectionView(CP.db.view)
  view.onlyZone=not view.onlyZone;view.knownPage=1;view.missingPage=1;view.pendingPage=1
  CP:Render()
end)
U.collectionLocal:ClearAllPoints()
U.collectionLocal:SetPoint("TOPRIGHT",U.recipeToolbar,"TOPRIGHT",0,-34)
U.back=button(header,110,26,0,0,L("Zurück"),function() CP:OpenTab(CP.db.ui.lastMainTab or "now") end)
U.section=text(stage,"GameFontNormal",18,-104,W-50,"")

-- Generic scroll area, used by every view except the recipe list --------------------------------------------
U.contentPanel=CreateFrame("Frame",nil,stage)
U.scroll=CreateFrame("ScrollFrame","CraftPilotProScroll",U.contentPanel,"UIPanelScrollFrameTemplate")
U.scroll:SetPoint("TOPLEFT",U.contentPanel,"TOPLEFT",0,0)
U.scroll:SetPoint("BOTTOMRIGHT",U.contentPanel,"BOTTOMRIGHT",-24,0)
U.content=CreateFrame("Frame",nil,U.scroll)
U.content:SetWidth(W-96)
U.content:SetHeight(320)
U.scroll:SetScrollChild(U.content)
local content=U.content

-- Recipe list (left) and detail (right) for the Jetzt tab --------------------------------------------------
U.listPanel=panel(stage,"panel")
U.filterButton=button(U.listPanel,190,26,8,-8,"",function()
  U.filterMenu:SetShown(not U.filterMenu:IsShown());U.profMenu:Hide()
end)
U.countText=text(U.listPanel,"GameFontDisableSmall",0,-14,120,"")
U.countText:SetJustifyH("RIGHT")
U.filterMenu=panel(stage,"raised")
U.filterMenu:SetFrameStrata("DIALOG")
U.filterMenu:SetSize(240,128)
U.filterMenu:Hide()
for i,view in ipairs({{key="useful",label=L("Sinnvolle Rezepte"),hint=L("erlernt, gibt Punkte")},
    {key="unlearned",label=L("Nicht gelernt"),hint=L("beim Lehrer oder Händler")},
    {key="all",label=L("Alle Rezepte"),hint=L("inkl. grauer und zukünftiger")},
    {key="merchants",label=L("Händlerrezepte"),hint=L("vollständiges Verzeichnis")}}) do
  local item=button(U.filterMenu,224,26,8,-8-(i-1)*29,view.label,function()
    U.filterMenu:Hide()
    local ui=CP.db.ui
    ui.vendorBrowser=view.key=="merchants";ui.vendorOnly=view.key=="unlearned";ui.allRecipes=view.key=="all"
    if view.key=="merchants" then CP:OpenTab("trainers") else CP:Render() end
  end)
  item.viewKey=view.key;item.hint=view.hint
  U.filterItems[i]=item
end
U.sortCols={}
for i,col in ipairs({{key="name",label=L("Rezept")},{key="chance",label=L("Chance")},{key="cost",label=L("je Punkt")}}) do
  local b=CreateFrame("Button",nil,U.listPanel)
  b:SetHeight(18)
  local label=b:CreateFontString(nil,"OVERLAY",CP:Font("GameFontDisableSmall"))
  label:SetAllPoints(b);label:SetJustifyH(i==1 and "LEFT" or "RIGHT")
  if type(b.SetFontString)=="function" then b:SetFontString(label) end
  -- without a font of its own the button puts the default of the game on its label
  b:SetNormalFontObject(CP:Font("GameFontDisableSmall"))
  b.label=label;b.sortKey=col.key;b.baseLabel=col.label
  b:SetScript("OnClick",function() CP.db.ui.recipeSort=col.key;CP:Render() end)
  U.sortCols[i]=b
end
U.listLine=U.listPanel:CreateTexture(nil,"ARTWORK")
U.listLine:SetHeight(1)
U.listLine:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
U.listScroll=CreateFrame("ScrollFrame","CraftPilotProRecipeScroll",U.listPanel,"UIPanelScrollFrameTemplate")
U.listContent=CreateFrame("Frame",nil,U.listScroll)
U.listContent:SetSize(300,200)
U.listScroll:SetScrollChild(U.listContent)

-- Recommendation banner above the list: the single next step, ready to act on.
U.rec=panel(stage,"raised")
U.rec.stripe=U.rec:CreateTexture(nil,"OVERLAY");U.rec.stripe:SetWidth(3)
U.rec.stripe:SetPoint("TOPLEFT",U.rec,"TOPLEFT",0,0);U.rec.stripe:SetPoint("BOTTOMLEFT",U.rec,"BOTTOMLEFT",0,0)
U.rec.stripe:SetColorTexture(.902,.741,.412,1)
U.rec.icon=U.rec:CreateTexture(nil,"ARTWORK");U.rec.icon:SetSize(30,30);U.rec.icon:SetPoint("TOPLEFT",U.rec,"TOPLEFT",12,-21)
U.rec.kicker=text(U.rec,"GameFontDisableSmall",54,-9,400,L("Nächster Schritt"))
U.rec.title=text(U.rec,"GameFontHighlight",54,-26,400,"");U.rec.title:SetWordWrap(true)
U.rec.detail=text(U.rec,"GameFontHighlightSmall",54,-44,400,"");U.rec.detail:SetWordWrap(true)
U.rec.search=primaryButton(U.rec,184,30,L("Rezept öffnen"),function() end)
U.rec.map=button(U.rec,76,28,0,0,L("Karte"),function()
  local r=CP.currentRecommendation
  if r and r.learningTarget and r.learningTarget.location then CP:ShowRecipeLearnMap(r.key,r.id,r.learningTarget)
  elseif r then CP:ShowStationMap(r.id) end
end)
U.rec.auction=button(U.rec,92,28,0,0,L("AH-Suche"),function() CP:SearchRecommendation() end)
U.rec.pick=button(U.rec,110,28,0,0,L("Auswählen"),function()
  local r=CP.currentRecommendation;if not r then return end
  CP.db.ui.selectedVendorRecipe=nil;CP.db.ui.selectedVendorKey=nil
  CP.db.ui.selectedRecipes[r.key]=r.id;CP:Render()
end)
U.rec.prices=button(U.rec,120,28,0,0,L("Preise prüfen"),function()
  local r=CP.currentRecommendation;if not (r and r.path) then return end
  local items={};for _,id in ipairs(r.path.priceItems or {}) do items[#items+1]={id=id,quantity=1} end
  if not CP:AuctionHouseOpen() then CP:Say(L("Am Auktionshaus scannt Auctionator genau diese Materialien neu."));return end
  CP:SearchItems(items,L("Preise"),L("Auctionator scannt die Materialien deines Weges."))
end)
U.rec.prices:Hide()
-- 1.3.0: switch between your plan and the cheapest path; it stays a suggestion.
U.rec.switch=button(U.rec,140,28,0,0,"",function()
  local r=CP.currentRecommendation;if not (r and r.alternative) then return end
  CP.db.ui.recSource=type(CP.db.ui.recSource)=="table" and CP.db.ui.recSource or {}
  CP.db.ui.recSource[r.key]=r.alternative.source
  CP:Render()
end)
U.rec.switch:Hide()
U.rec:Hide()
-- 1.1.0: the budget, visible on "Jetzt" right below the recommendation; a click opens the input.
U.budget=CreateFrame("Button",nil,stage,"BackdropTemplate")
CP:Round(U.budget,true);U.budget:SetBackdropColor(CP:Warm(.098,.114,.137,1))
U.budget.icon=U.budget:CreateTexture(nil,"ARTWORK");U.budget.icon:SetSize(16,16);U.budget.icon:SetPoint("LEFT",U.budget,"LEFT",12,0)
if type(U.budget.icon.SetTexture)=="function" then U.budget.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02") end
U.budget.text=U.budget:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlightSmall"));U.budget.text:SetPoint("LEFT",U.budget,"LEFT",36,0);U.budget.text:SetJustifyH("LEFT");U.budget.text:SetWordWrap(false)
U.budget.action=U.budget:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormalSmall"));U.budget.action:SetPoint("RIGHT",U.budget,"RIGHT",-12,0);U.budget.action:SetJustifyH("RIGHT")
U.budget:SetScript("OnClick",function() CP:OpenBudgetWindow() end)
CP.budgetStrip=U.budget
U.budget:Hide()

U.detailPanel=panel(stage,"panel")
U.detailScroll=CreateFrame("ScrollFrame","CraftPilotProDetailScroll",U.detailPanel,"UIPanelScrollFrameTemplate")
U.detailContent=CreateFrame("Frame",nil,U.detailScroll)
U.detailContent:SetSize(300,200)
U.detailScroll:SetScrollChild(U.detailContent)
CP.recipeDetail=U.detail
CP.recBanner=U.rec

-- Plan & Einkauf controls -------------------------------------------------------------------------------------
U.plan={}
U.plan.rangeLabel=text(stage,"GameFontHighlightSmall",18,0,36,L("Von"))
U.plan.rangeStart=CP:StyleField(CreateFrame("EditBox",nil,stage,"InputBoxTemplate"))
U.plan.rangeStart:SetSize(46,24)
U.plan.targetLabel=text(stage,"GameFontHighlightSmall",0,0,28,L("bis"))
U.plan.rangeEnd=CP:StyleField(CreateFrame("EditBox",nil,stage,"InputBoxTemplate"))
U.plan.rangeEnd:SetSize(46,24)
U.plan.quantityLabel=text(stage,"GameFontHighlightSmall",0,0,52,L("Menge"))
U.plan.rangeQty=CP:StyleField(CreateFrame("EditBox",nil,stage,"InputBoxTemplate"))
U.plan.rangeQty:SetSize(46,24)
for _,field in ipairs({U.plan.rangeStart,U.plan.rangeEnd,U.plan.rangeQty}) do
  if type(field.SetNumeric)=="function" then field:SetNumeric(true) end
  if type(field.SetAutoFocus)=="function" then field:SetAutoFocus(false) end
  field:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
  field:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
end
local function fieldNumber(field,fallback)
  local value=type(field.GetText)=="function" and field:GetText() or nil
  return tonumber(value) or fallback
end
U.plan.build=primaryButton(stage,130,26,L("Plan erstellen"),function()
  local key=CP.db.view
  local p=CP:PlanFor(key)
  if not CP:SetPlanRange(key,fieldNumber(U.plan.rangeStart,p.start),fieldNumber(U.plan.rangeEnd,p.target)) then
    CP:Say(L("Ungültiger Bereich."))
    return
  end
  local ok,route=CP:RequestRouteBuild(key)
  if not ok then CP:Say(route or L("Keine Kandidaten.")) end
  CP:Render()
end)
U.plan.add=button(stage,200,26,0,0,L("Gewähltes Rezept hinzufügen"),function()
  local key=CP.db.view
  if CP.db.ui.selectedVendorKey==key and CP.db.ui.selectedVendorRecipe then CP:Say(L("Erst das Kaufrezept lernen und den Beruf neu einlesen."));return end
  local p=CP:PlanFor(key)
  local a,z=fieldNumber(U.plan.rangeStart,p.start),fieldNumber(U.plan.rangeEnd,p.target)
  if (a~=p.start or z~=p.target) and not CP:SetPlanRange(key,a,z) then CP:Say(L("Ungültiger Bereich."));return end
  local chosen=CP:SelectedOption(key)
  if not chosen then CP:Say(L("Bitte erst ein aktuelles Rezept wählen."));return end
  if CP:AddPlanCraft(key,chosen.id,fieldNumber(U.plan.rangeQty,1)) then CP:Render()
  else CP:Say(L("Rezept oder Menge ungültig.")) end
end)
U.plan.draft=button(stage,150,26,0,0,L("Schnellschritt +10"),function()
  if CP:DraftPlanStep(CP.db.view) then CP:Render() end
end)
U.plan.print=button(stage,130,30,0,0,L("Im Chat ausgeben"),function() CP:PrintPlanShopping(CP.db.view) end)
U.plan.clear=button(stage,120,26,0,0,L("Plan leeren"),function()
  if CP.pendingPlanClear~=CP.db.view then
    CP.pendingPlanClear=CP.db.view
  else
    CP:ClearPlanCraft(CP.db.view)
    CP.pendingPlanClear=nil
  end
  CP:Render()
end)
U.plan.export=primaryButton(stage,150,30,L("An Auctionator"),function()
  local p=CP:PlanFor(CP.db.view)
  if fieldNumber(U.plan.rangeStart,p.start)~=p.start or fieldNumber(U.plan.rangeEnd,p.target)~=p.target then CP:Say(L("Bereich geändert · zuerst Plan erstellen."));return end
  CP:ExportToAuctionator(CP.db.view);CP:Render()
end)
U.plan.manual=button(stage,150,30,0,0,L("Eigene Liste bearbeiten"),function() CP:OpenPersonalShopping() end)
U.plan.totalLabel=text(stage,"GameFontDisableSmall",0,0,200,L("Zukauf gesamt"))
U.plan.total=text(stage,"GameFontNormalLarge",0,0,220,"")
U.plan.footerLine=stage:CreateTexture(nil,"ARTWORK")
U.plan.footerLine:SetHeight(1)
U.plan.footerLine:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
U.plan.flowPanel=panel(stage,"panel")
U.plan.workflow=text(U.plan.flowPanel,"GameFontNormalSmall",10,-8,400,"")
U.plan.workflow:SetWordWrap(true)
U.plan.pages={}
for i,page in ipairs({{key="shopping",label=L("Einkaufen")},{key="crafts",label=L("Herstellen")},{key="leftovers",label=L("Verwerten")},{key="details",label=L("Details")},{key="projects",label=L("Projekte")}}) do
  U.plan.pages[i]=segment(stage,96,24,page.label,function() CP.db.ui.planPage=page.key;CP:Render() end)
  U.plan.pages[i].pageKey=page.key
end
U.plan.controls={U.plan.rangeLabel,U.plan.rangeStart,U.plan.targetLabel,U.plan.rangeEnd,U.plan.quantityLabel,U.plan.rangeQty,
  U.plan.build,U.plan.add,U.plan.draft,U.plan.print,U.plan.clear,U.plan.export,U.plan.manual,U.plan.totalLabel,U.plan.total,
  U.plan.footerLine,U.plan.flowPanel,U.plan.pages[1],U.plan.pages[2],U.plan.pages[3],U.plan.pages[4],U.plan.pages[5]}
local syncedPlan
local function syncPlanFields(key)
  local p=CP:PlanFor(key)
  local selected=CP:SelectedOption(key)
  local selectedID=selected and selected.id
  local marker=key..":"..p.start..":"..p.target..":"..tostring(selectedID)..":"..tostring(selectedID and CP:RecipeQuantityOverride(key,selectedID))
  if marker==syncedPlan then return end
  syncedPlan=marker
  U.plan.rangeStart:SetText(tostring(p.start))
  U.plan.rangeEnd:SetText(tostring(p.target))
  U.plan.rangeQty:SetText(tostring(selectedID and CP:RequestedRecipeQuantity(key,selectedID) or 1))
end

-- Lehrer & Händler controls ------------------------------------------------------------------------------------
U.trainer={}
U.trainer.pages={}
for i,page in ipairs({{key="trainers",label=L("Lehrer")},{key="merchants",label=L("Händlerrezepte")},{key="tour",label=L("Lerntour")},{key="spec",label=L("Spezialisierung")}}) do
  U.trainer.pages[i]=segment(stage,130,24,page.label,function()
    CP.db.ui.vendorBrowser=page.key=="merchants";CP.db.ui.trainerPage=page.key;CP:Render()
  end)
  U.trainer.pages[i].pageKey=page.key
end
U.trainer.info=text(stage,"GameFontHighlightSmall",0,0,300,"")
U.trainer.recommend=primaryButton(stage,190,26,L("Empfohlenen markieren"),function() CP:TrainerWaypoint() end)
U.trainer.nearest=button(stage,150,26,0,0,L("Nächsten markieren"),function() CP:TrainerWaypoint("nearest") end)
U.merchant={}
U.merchant.searchLabel=text(stage,"GameFontDisableSmall",0,0,50,L("Suche"))
U.merchant.search=CP:StyleField(CreateFrame("EditBox",nil,stage,"InputBoxTemplate"));U.merchant.search:SetAutoFocus(false);U.merchant.search:SetSize(220,24)
U.merchant.search:SetScript("OnTextChanged",function(box) if not box.craftSync and CP.db then CP.db.ui.vendorQuery=box:GetText();CP:Render() end end)
U.merchant.search:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
U.merchant.search:SetScript("OnEnterPressed",function(box) box:ClearFocus() end)
U.merchant.clear=button(stage,70,26,0,0,L("Leeren"),function() CP.db.ui.vendorQuery="";CP:Render() end)
U.merchant.bySkill=button(stage,100,26,0,0,L("Nach Skill"),function() CP.db.ui.vendorSort="skill";CP:Render() end)
U.merchant.byName=button(stage,100,26,0,0,L("Nach Name"),function() CP.db.ui.vendorSort="name";CP:Render() end)
U.merchant.map=button(stage,90,26,0,0,L("Karte"),function() CP:ShowTrainerMap(CP.db.view) end)
U.merchant.controls={U.merchant.searchLabel,U.merchant.search,U.merchant.clear,U.merchant.bySkill,U.merchant.byName,U.merchant.map}
-- 1.4.0: trainers, rank books and recipe vendors on the map.
U.trainer.map=button(stage,90,26,0,0,L("Karte"),function() CP:ShowTrainerMap(CP.db.view) end)
U.trainer.controls={U.trainer.map,U.trainer.info,U.trainer.recommend,U.trainer.nearest,U.trainer.pages[1],U.trainer.pages[2],U.trainer.pages[3],U.trainer.pages[4]}

-- Camping controls --------------------------------------------------------------------------------------------
U.camp={}
for i,page in ipairs({{key="fires",label=L("Lagerfeuer")},{key="buffs",label=L("Buffs")},{key="objects",label=L("Objekte")},{key="shopping",label=L("Einkauf")}}) do
  U.camp[i]=segment(stage,110,24,page.label,function()
    CP.db.ui.campingPage=page.key;CP:Render()
  end)
  U.camp[i].pageKey=page.key
end
U.campFilter=button(stage,170,26,0,0,L("Nur gewählter Beruf"),function()
  CP.db.ui.campingAll=CP.db.ui.campingAll==false
  CP:Render()
end)

U.segBg={}
for _,name in ipairs({"plan","trainer","camp","items","endgame"}) do
  local bg=panel(stage,"raised")
  bg:SetFrameLevel(math.max(0,(stage:GetFrameLevel() or 1)))
  bg:Hide()
  U.segBg[name]=bg
end
local function segmentGroup(name,buttons)
  local first,last=buttons[1],buttons[#buttons]
  local bg=U.segBg[name]
  local x1,y1=select(4,first:GetPoint(1)),select(5,first:GetPoint(1))
  local x2=select(4,last:GetPoint(1))
  if type(x1)~="number" or type(x2)~="number" or type(y1)~="number" then return end
  local w=(x2-x1)+(last:GetWidth() or 0)
  bg:ClearAllPoints();bg:SetPoint("TOPLEFT",stage,"TOPLEFT",x1-3,y1+3);bg:SetSize(w+6,(first:GetHeight() or 24)+6)
  bg:Show()
  for _,b in ipairs(buttons) do if type(b.SetFrameLevel)=="function" then b:SetFrameLevel((bg:GetFrameLevel() or 0)+2) end end
end
U.segmentGroup=segmentGroup

-- Settings header -----------------------------------------------------------------------------------------------
U.settingsDone=button(header,90,26,0,0,L("Fertig"),function() CP:ToggleSettings() end)
U.settingsDone:ClearAllPoints()
U.settingsDone:SetPoint("TOPRIGHT",header,"TOPRIGHT",-45,-55)
U.settingsDone:Hide()

-- Footer --------------------------------------------------------------------------------------------------------
U.footer=text(stage,"GameFontDisableSmall",19,0,W-200,"")
U.report=button(stage,110,22,0,0,L("Fehler melden"),function() CP:OpenDiagnosticReport() end)
U.footerLine=stage:CreateTexture(nil,"ARTWORK")
U.footerLine:SetHeight(1)
U.footerLine:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)

-- Shared renderers ----------------------------------------------------------------------------------------------
local resetContentScroll=true
local lastContentContext
local function gold(value) return CP:FormatMoney(value) end
-- Room for the pages, from the edge of the stage.
local function width()
  local w=(type(frame.GetWidth)=="function" and frame:GetWidth()) or W
  if CP.glass then w=w-CP.Cockpit.LEFT-CP.Cockpit.RIGHT end
  return w
end
local function tall()
  local h=type(frame.GetHeight)=="function" and frame:GetHeight() or H
  if type(h)~="number" then h=H end
  if CP.glass then h=h-CP.Cockpit.TOP+CP.Cockpit.LIFT-CP.Cockpit.BOTTOM end
  return h
end

local function clearRows()
  for _,r in ipairs(U.rows) do r:Hide() end
  for _,b in ipairs(U.trainerRows) do b:Hide() end
  for _,b in ipairs(U.recipeRows) do b:Hide() end
  for _,b in ipairs(U.vendorRows) do b:Hide() end
  for _,b in ipairs(U.cards) do b:Hide() end
  for _,b in ipairs(U.learnRows) do b:Hide() end
  if U.rows.learnTitle then U.rows.learnTitle:Hide() end
end

local function finishContent(height)
  content:SetHeight(math.max(200,height))
  if resetContentScroll and type(U.scroll.SetVerticalScroll)=="function" then U.scroll:SetVerticalScroll(0) end
end

local function setRows(lines)
  clearRows()
  for i,entry in ipairs(lines) do
    local row=U.rows[i]
    if not row then
      row=content:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlightSmall"))
      row:SetJustifyV("TOP")
      row:SetJustifyH("LEFT")
      row:SetWordWrap(true)
      U.rows[i]=row
    end
    row:ClearAllPoints();row:SetPoint("TOPLEFT",content,"TOPLEFT",5,-(i-1)*35)
    row:SetWidth((content:GetWidth() or W-96)-10);row:SetHeight(35)
    row:SetText(entry)
    row:Show()
  end
  finishContent(#lines*35+16)
end

local function learnRow(i,offset,entry,key)
  local r=U.learnRows[i]
  if not r then
    r=CP:CreateFlatAction(content,W-120,44,function() end)
    r.dot=r:CreateTexture(nil,"OVERLAY");r.dot:SetSize(8,8);r.dot:SetPoint("LEFT",r,"LEFT",12,0)
    r.nameLabel=text(r,"GameFontHighlight",28,-6,300,"")
    r.infoLabel=text(r,"GameFontDisableSmall",28,-24,300,"")
    r.fee=text(r,"GameFontHighlightSmall",0,-15,110,"");r.fee:SetJustifyH("RIGHT")
    r.go=button(r,90,24,0,0,L("Wegpunkt"),function() if r.go.waypoint then CP:SetWaypoint(r.go.waypoint) end end)
    r.sep=r:CreateTexture(nil,"ARTWORK");r.sep:SetHeight(1)
    r.sep:SetPoint("BOTTOMLEFT",r,"BOTTOMLEFT",8,0);r.sep:SetPoint("BOTTOMRIGHT",r,"BOTTOMRIGHT",-8,0)
    U.learnRows[i]=r
  end
  local w=(content:GetWidth() or W-96)-8
  r:ClearAllPoints();r:SetPoint("TOPLEFT",content,"TOPLEFT",4,-offset);r:SetSize(w,44)
  r:SetBackdropColor(0,0,0,0);r:SetBackdropBorderColor(0,0,0,0)
  r.sep:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
  dot(r.dot,SKILL_COLORS[colorOf(entry)])
  local vendor=entry.vendors and entry.vendors[1]
  r.go.waypoint=vendor and vendor.location
  r.craftRecipe=entry
  r.nameLabel:SetWidth(w-260);r.nameLabel:SetText(entry.name)
  local source=vendor and (vendor.name..(vendor.location and (" · "..vendor.location.zone) or "")) or L("Bezugsquelle unbekannt")
  r.infoLabel:SetWidth(w-260);r.infoLabel:SetText((entry.trainerRecipe and L("Lehrer · ") or L("Händler · "))..source)
  local fee=entry.trainerRecipe and entry.comparison and entry.comparison.cost and (entry.comparison.cost.feeUnknown and L("unbekannt") or CP:CompactMoney(entry.comparison.cost.fee))
    or (entry.recipeCost and CP:CompactMoney(entry.recipeCost)) or L("Preis prüfen")
  r.fee:ClearAllPoints();r.fee:SetPoint("RIGHT",r,"RIGHT",-108,0);r.fee:SetText(fee)
  r.go:ClearAllPoints();r.go:SetPoint("RIGHT",r,"RIGHT",-8,0);r.go:SetEnabled(r.go.waypoint~=nil)
  r:SetScript("OnClick",function() CP.db.ui.tab="now";CP:ActivateRecipeRow(key,entry) end)
  r:Show()
  return 44
end

local function setTrainerRows(choices,recommended,nearest,selected,offers,key)
  clearRows()
  local offset=0
  local w=(content:GetWidth() or W-96)-8
  for i,entry in ipairs(choices) do
    local b=U.trainerRows[i]
    if not b then
      b=CP:CreateFlatAction(content,W-120,44,function()
        local current=b.craftTrainer
        if current then
          CP.db.ui.selectedTrainers[CP.db.view]=current.name
          CP:SetWaypoint(current)
          CP:Render()
        end
      end)
      b.nameLabel=text(b,"GameFontHighlight",12,-6,300,"")
      b.infoLabel=text(b,"GameFontDisableSmall",12,-24,300,"")
      b.capLabel=text(b,"GameFontHighlightSmall",0,-15,140,"");b.capLabel:SetJustifyH("RIGHT")
      b.sep=b:CreateTexture(nil,"ARTWORK");b.sep:SetHeight(1)
      b.sep:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",8,0);b.sep:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-8,0)
      U.trainerRows[i]=b
    end
    local npc=entry.npc
    b.craftTrainer=npc
    b:ClearAllPoints();b:SetPoint("TOPLEFT",content,"TOPLEFT",4,-offset);b:SetSize(w,44)
    b:SetBackdropColor(0,0,0,0);b:SetBackdropBorderColor(0,0,0,0)
    b.sep:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
    local flags=""
    if npc==recommended then flags=flags.."  |cff7fd99a"..L("Empfohlen")..RESET end
    if npc==nearest then flags=flags.."  "..GOLD..L("Am nächsten")..RESET end
    if selected==npc.name then flags=flags.."  |cfff0d08a"..L("Wegpunkt gesetzt")..RESET end
    b.nameLabel:SetWidth(w-170);b.nameLabel:SetText(npc.name..flags)
    local metric=entry.distance and string.format(L(" · Kartenabstand %.1f"),entry.distance)
      or (entry.inZone and L(" · gleiche Zone") or "")
    -- 1.4.0: rank books and quests of the secondary professions say how they teach.
    local how=npc.how=="book" and string.format(L("Buch „%s“ kaufen"),CP:ItemName(npc.book))
      or npc.how=="quest" and string.format(L("Quest „%s“"),CP:RankQuestName(npc)) or nil
    b.infoLabel:SetWidth(w-170);b.infoLabel:SetText((how and (GOLD..how..RESET.." · ") or "")..npc.zone..string.format(" · %.1f / %.1f",npc.x*100,npc.y*100)..metric)
    b.capLabel:ClearAllPoints();b.capLabel:SetPoint("RIGHT",b,"RIGHT",-12,0)
    b.capLabel:SetText(entry.canTeach and ((npc.how=="book" and L("Buch bis ") or npc.how=="quest" and L("Quest bis ") or L("lehrt bis "))..npc.cap) or (MUTED..L("nur bis ")..npc.cap..RESET))
    b:Show()
    offset=offset+44
  end
  if #choices==0 then
    setRows({L("Für deine Fraktion ist noch kein Lehrer hinterlegt."),L("Bitte einen fehlenden Lehrerstandort als GitHub-Issue melden.")})
    offset=80
  end
  if offers and #offers>0 then
    local label=U.rows.learnTitle or content:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormal"))
    U.rows.learnTitle=label
    label:ClearAllPoints();label:SetPoint("TOPLEFT",content,"TOPLEFT",6,-(offset+12));label:SetText(L("Rezepte zum Lernen"));label:Show()
    offset=offset+38
    for i,entry in ipairs(offers) do offset=offset+learnRow(i,offset,entry,key) end
  elseif U.rows.learnTitle then U.rows.learnTitle:Hide() end
  finishContent(offset+12)
end

-- Merchant directory cards (Lehrer & Händler → Händlerrezepte). Recipe icons come from the game client.
local function setRecipeRows(key,options,chosen)
  clearRows()
  local offset=0
  for i,entry in ipairs(options) do
    local b=U.recipeRows[i]
    if not b then
      b=CP:CreateFlatAction(content,W-113,80,function()
        if b.craftRecipe and CP.db then
          CP:ActivateRecipeRow(CP.db.view,b.craftRecipe)
        end
      end)
      b.nameLabel=text(b,"GameFontHighlight",48,-7,W-180,"")
      b.infoLabel=text(b,"GameFontDisableSmall",48,-30,W-180,"")
      b.rangeLabel=text(b,"GameFontDisableSmall",48,-54,W-180,"")
      b.stockLabel=text(b,"GameFontHighlightSmall",48,-76,W-180,"")
      b.marketLabel=text(b,"GameFontHighlightSmall",48,-100,W-180,"")
      if type(b.CreateTexture)=="function" then
        local icon=b:CreateTexture(nil,"ARTWORK")
        if icon then
          icon:SetSize(32,32)
          icon:SetPoint("TOPLEFT",b,"TOPLEFT",9,-8)
          b.craftIcon=icon
        end
        local stripe=b:CreateTexture(nil,"OVERLAY")
        if stripe then
          stripe:SetSize(2,68)
          stripe:SetPoint("LEFT",b,"LEFT",1,0)
          b.craftStripe=stripe
        end
      end
      U.recipeRows[i]=b
    end
    b.craftRecipe=entry
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT",content,"TOPLEFT",4,-offset)
    b:SetSize((content:GetWidth() or (W-95))-8,122)
    if b.craftIcon and type(b.craftIcon.SetTexture)=="function" then
      local texture=entry.icon
      if not texture and entry.outputItemID and C_Item and type(C_Item.GetItemIconByID)=="function" then
        local ok,value=pcall(C_Item.GetItemIconByID,entry.outputItemID)
        if ok then texture=value end
      end
      b.craftIcon:SetTexture(texture or "Interface\\Icons\\INV_Misc_Note_01")
    end
    local active=entry.vendorRecipe and CP.db.ui.selectedVendorKey==key and CP.db.ui.selectedVendorRecipe==entry.id
    b:SetBackdropBorderColor(active and .85 or PALETTE.border[1],active and .64 or PALETTE.border[2],active and .3 or PALETTE.border[3],1)
    b.nameLabel:SetText(entry.name)
    b:SetAlpha(entry.dimmed and .5 or 1)
    if entry.referenceOnly then b.infoLabel:SetText(entry.referenceStatus or "") end
    entry.active=active
    local rowHeight=entry.merchantBrowse and CP:LayoutVendorRecipeCard(b,key,entry,(b:GetWidth() or W-110))
      or CP:LayoutRecipeCard(b,key,entry,(b:GetWidth() or W-110))
    b:SetHeight(rowHeight)
    if b.craftStripe then
      b.craftStripe:SetHeight(rowHeight-12)
      b.craftStripe:SetColorTexture(active and .91 or .37,active and .68 or .48,active and .31 or .67,.95)
    end
    b:Show()
    offset=offset+rowHeight+6
  end
  finishContent(offset+16)
end

-- Cards for plan, camping, settings, economy and data views.
-- 0.2.2: optional controls on a card: a stepper (minus, value, plus) at the top right, a progress bar and up to
-- two buttons at the bottom right. Returns the extra height the card needs.
function CP:CardControls(b,entry,cardWidth,height)
  local extra=0
  local st=entry.stepper
  if st and not rawget(b,"stepMinus") then
    b.stepMinus=button(b,26,24,0,0,"-",function() local s=b.stepSpec;if s then s.apply(math.max(s.min,s.value-(s.step or 1))) end end)
    b.stepPlus=button(b,26,24,0,0,"+",function() local s=b.stepSpec;if s then s.apply(math.min(s.max,s.value+(s.step or 1))) end end)
    b.stepValue=b:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormal"));b.stepValue:SetWidth(30);b.stepValue:SetJustifyH("CENTER")
  end
  if rawget(b,"stepMinus") then
    b.stepSpec=st
    b.stepMinus:SetShown(st~=nil);b.stepPlus:SetShown(st~=nil);b.stepValue:SetShown(st~=nil)
    if st then
      b.stepPlus:ClearAllPoints();b.stepPlus:SetPoint("TOPRIGHT",b,"TOPRIGHT",-10,-8)
      b.stepValue:ClearAllPoints();b.stepValue:SetPoint("RIGHT",b.stepPlus,"LEFT",-2,0)
      b.stepMinus:ClearAllPoints();b.stepMinus:SetPoint("RIGHT",b.stepValue,"LEFT",-2,0)
      b.stepValue:SetText(tostring(st.value))
      if b.titleLabel and type(b.titleLabel.SetWidth)=="function" then b.titleLabel:SetWidth(math.max(80,cardWidth-170)) end
    end
  end
  local p=entry.progress
  if p and not rawget(b,"progBg") then
    b.progBg=b:CreateTexture(nil,"ARTWORK");b.progBg:SetHeight(5);b.progBg:SetColorTexture(CP:Warm(.15,.17,.2,1))
    b.progFill=b:CreateTexture(nil,"OVERLAY");b.progFill:SetHeight(5)
  end
  if rawget(b,"progBg") then
    b.progBg:SetShown(p~=nil);b.progFill:SetShown(p~=nil and p>0)
    if p then
      local w=math.max(40,cardWidth-80)
      b.progBg:ClearAllPoints();b.progBg:SetPoint("TOPLEFT",b,"TOPLEFT",55,-(height-6));b.progBg:SetWidth(w)
      b.progFill:ClearAllPoints();b.progFill:SetPoint("TOPLEFT",b.progBg,"TOPLEFT",0,0);b.progFill:SetWidth(math.max(1,w*math.min(1,p)))
      if p>=1 then b.progFill:SetColorTexture(.37,.79,.54,1) else b.progFill:SetColorTexture(.88,.69,.31,1) end
      extra=extra+10
    end
  end
  local list=entry.buttons
  b.cardButtons=rawget(b,"cardButtons") or {}
  -- 2.0: up to five buttons, e.g. the source switches of the basket.
  for i=1,math.min(5,math.max(2,list and #list or 0,#b.cardButtons)) do
    local item=list and list[i]
    local cb=b.cardButtons[i]
    if item and not cb then
      cb=button(b,150,24,0,0,"",function() local spec=b.cardButtons[i].spec;if spec and spec.action then spec.action() end end)
      b.cardButtons[i]=cb
    end
    if cb then
      cb.spec=item
      cb:SetShown(item~=nil)
      if item then
        cb:SetText(item.label)
        cb:ClearAllPoints()
        if i==1 and entry.sectionHeader then cb:SetPoint("RIGHT",b,"RIGHT",-5,0)
        elseif i==1 then cb:SetPoint("TOPRIGHT",b,"TOPRIGHT",-10,-(height+extra-4))
        else cb:SetPoint("RIGHT",b.cardButtons[i-1],"LEFT",-6,0) end
        cb:SetWidth(entry.sectionHeader and 86 or 150)
      end
    end
  end
  if list and #list>0 then extra=extra+28 end
  return extra
end

local function setVisualCards(entries)
  clearRows()
  local ui=CP.db and CP.db.ui
  local settingsView=ui and (ui.tab=="settings" or ui.tab=="audit" or ui.tab=="reservations")
  local baseHeight=settingsView and 92 or 73
  local offset=0
  -- 0.2.3: cards marked grid sit side by side, two or three per row depending on the width.
  local gridCol,gridRow,gridCols=0,0,2
  for i,entry in ipairs(entries) do
    if not entry.grid and gridCol>0 then offset=offset+gridRow+8;gridCol,gridRow=0,0 end
    local market=not entry.metrics and not entry.bars and entry.showMarket~=false and (entry.recipeID and CP:RecipeMarketText(entry.recipeKey or CP.db.view,entry.recipeID)
      or (entry.tooltipItem and CP:ItemMarketText(entry.tooltipItem))) or nil
    local cardHeight=market and 122 or baseHeight
    local b=U.cards[i]
    if not b then
      b=CreateFrame("Button",nil,content,"BackdropTemplate")
      b:SetSize(W-110,cardHeight-5)
      CP:Round(b)
      b.titleLabel=text(b,"GameFontNormal",55,-7,W-170,"")
      b.detailLabel=text(b,"GameFontHighlightSmall",55,-30,W-170,"")
      b.footLabel=text(b,"GameFontDisableSmall",55,-51,W-170,"")
      b.marketLabel=text(b,"GameFontHighlightSmall",55,-52,W-170,"")
      if type(b.CreateTexture)=="function" then
        b.artFrame=CreateFrame("Frame",nil,b)
        b.artFrame:SetAllPoints(b)
        b.craftIcon=b.artFrame:CreateTexture(nil,"ARTWORK")
        if b.craftIcon then
          b.craftIcon:SetSize(30,30)
          b.craftIcon:SetPoint("TOPLEFT",b,"TOPLEFT",12,-9)
        end
        b.craftStripe=b.artFrame:CreateTexture(nil,"OVERLAY")
        if b.craftStripe then
          b.craftStripe:SetSize(3,52)
          b.craftStripe:SetPoint("LEFT",b,"LEFT",1,0)
        end
        b.craftDot=b.artFrame:CreateTexture(nil,"OVERLAY")
        if b.craftDot then
          b.craftDot:SetSize(1,1)
          b.craftDot:SetPoint("BOTTOMLEFT",b,"BOTTOMLEFT",22,8)
        end
      end
      -- 0.2.1: right-click runs a card's second action (e.g. wishlist on/off), left-click the first.
      if type(b.RegisterForClicks)=="function" then b:RegisterForClicks("LeftButtonUp","RightButtonUp") end
      b:SetScript("OnClick",function(_,button)
        if button=="RightButton" and type(b.craftRightAction)=="function" then b.craftRightAction()
        elseif type(b.craftAction)=="function" then b.craftAction() end
      end)
      U.cards[i]=b
    end
    -- Parts a card drew for an earlier page (value bars, metric panels, tables) go before it is reused.
    for _,row in ipairs(rawget(b,"barRows") or {}) do for _,part in pairs(row) do part:Hide() end end
    for _,p in ipairs(rawget(b,"metricPanels") or {}) do p:Hide() end
    for _,t in ipairs(rawget(b,"reagentTiles") or {}) do t:Hide() end
    for _,r in ipairs(rawget(b,"infoRows") or {}) do r.left:Hide();r.middle:Hide();r.right:Hide();r.line:Hide() end
    if rawget(b,"dataTable") then b.dataTable:Hide() end
    CP:CardControls(b,{},0,0)
    if rawget(b,"removeButton") then b.removeButton:Hide() end
    if rawget(b,"settingCheck") then b.settingCheck:Hide() end
    b.craftAction=entry.action
    b.craftRightAction=entry.rightAction
    b.tooltipItem=entry.tooltipItem
    b.tooltipSpell=entry.tooltipSpell
    if entry.sectionHeader then
      -- A plain group heading between cards, no frame.
      if type(b.SetBackdropColor)=="function" then b:SetBackdropColor(0,0,0,0);b:SetBackdropBorderColor(0,0,0,0) end
      for _,name in ipairs({"detailLabel","footLabel","marketLabel","craftIcon","craftStripe","craftDot"}) do if rawget(b,name) then b[name]:Hide() end end
      for _,p in ipairs(rawget(b,"metricPanels") or {}) do p:Hide() end
      if rawget(b,"dataTable") then b.dataTable:Hide() end
      if b.settingSlider then b.settingSlider:Hide() end
      CP:CardControls(b,{},0,0)
      b:SetScript("OnEnter",nil);b:SetScript("OnLeave",nil)
      b.titleLabel:Show();b.titleLabel:SetFontObject(CP:Font(entry.action and "GameFontNormal" or "GameFontDisableSmall"))
      b.titleLabel:ClearAllPoints();b.titleLabel:SetPoint("LEFT",b,"LEFT",4,0)
      b.titleLabel:SetWidth((content:GetWidth() or W-95)-30-92*#(entry.buttons or {}))
      b.titleLabel:SetText(entry.title or "")
      b:ClearAllPoints();b:SetPoint("TOPLEFT",content,"TOPLEFT",5,-offset)
      b:SetSize((content:GetWidth() or W-95)-8,30)
      CP:CardControls(b,entry,b:GetWidth(),30)
      offset=offset+32
      b:Show()
    else
    b.titleLabel:ClearAllPoints();b.titleLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,-7)
    if type(b.SetBackdropColor)=="function" then
      b:SetBackdropColor(PALETTE.panel[1],PALETTE.panel[2],PALETTE.panel[3],1)
      b:SetBackdropBorderColor(PALETTE.panel[1],PALETTE.panel[2],PALETTE.panel[3],1)
    end
    if entry.slider then
      if not b.settingSlider then
        local slider=CreateFrame("Slider","CraftPilotProSettingsSlider"..i,b)
        b.settingSlider=slider
        slider:SetPoint("TOPLEFT",b,"TOPLEFT",60,-32)
        slider:SetHeight(18)
        slider:SetOrientation("HORIZONTAL")
        slider:EnableMouse(true)
        slider.track=slider:CreateTexture(nil,"BACKGROUND")
        slider.track:SetPoint("LEFT",slider,"LEFT",0,0)
        slider.track:SetPoint("RIGHT",slider,"RIGHT",0,0)
        slider.track:SetHeight(6)
        slider.track:SetColorTexture(CP:Warm(.18,.21,.25,1))
        slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
        local thumb=slider:GetThumbTexture()
        if thumb then thumb:SetSize(14,20);thumb:SetVertexColor(.88,.69,.31,1) end
        for _,part in ipairs({"Low","High","Text"}) do
          local label=rawget(slider,part) or _G["CraftPilotProSettingsSlider"..i..part]
          if label and type(label.Hide)=="function" then label:Hide() end
        end
        slider:SetScript("OnValueChanged",function(control,value)
          if control.craftSync then return end
          local spec=control.craftSpec
          if not spec then return end
          value=math.max(spec.min,math.min(spec.max,math.floor(value/spec.step+.5)*spec.step))
          spec.apply(value)
          if spec.kind~="toggle" then b.titleLabel:SetText(spec.label..value..spec.unit) end
        end)
      end
      local slider=b.settingSlider
      local spec=entry.slider
      slider.craftSync=true
      slider.craftSpec=spec
      slider:SetWidth(spec.kind=="toggle" and 48 or math.max(180,(type(b.GetWidth)=="function" and b:GetWidth() or W-110)-90))
      slider:SetMinMaxValues(spec.min,spec.max)
      slider:SetValueStep(spec.step)
      if type(slider.SetObeyStepOnDrag)=="function" then slider:SetObeyStepOnDrag(true) end
      slider:SetValue(spec.value)
      slider.craftSync=false
      slider:Show()
      b.detailLabel:ClearAllPoints()
      b.detailLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,-30)
      b.detailLabel:SetShown(false)
    else
      if b.settingSlider then b.settingSlider:Hide() end
      b.detailLabel:ClearAllPoints()
      b.detailLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,-30)
      b.detailLabel:Show()
    end
    b.footLabel:ClearAllPoints()
    b.footLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,market and -100 or (settingsView and -72 or -51))
    b:ClearAllPoints()
    local fullW=(content:GetWidth() or W-95)-8
    if entry.grid then
      gridCols=fullW>=900 and 3 or 2
      local colW=math.floor((fullW-(gridCols-1)*8)/gridCols)
      b:SetPoint("TOPLEFT",content,"TOPLEFT",5+gridCol*(colW+8),-offset)
      b:SetSize(colW,cardHeight-5)
    else
      b:SetPoint("TOPLEFT",content,"TOPLEFT",5,-offset)
      b:SetSize(fullW,cardHeight-5)
    end
    if entry.tint and type(b.SetBackdropColor)=="function" then b:SetBackdropColor(entry.tint[1],entry.tint[2],entry.tint[3],1) end
    local r,g,bl=CP:Warm(.32,.47,.69)
    if entry.color=="green" then r,g,bl=.19,.75,.55 end
    if entry.color=="gold" then r,g,bl=.90,.69,.28 end
    if entry.color=="red" then r,g,bl=.93,.42,.36 end
    if b.craftStripe and type(b.craftStripe.SetColorTexture)=="function" then
      b.craftStripe:SetColorTexture(r,g,bl,1)
      if entry.grid and type(b.craftStripe.Hide)=="function" then b.craftStripe:Hide() end
    end
    if b.craftIcon and type(b.craftIcon.SetTexture)=="function" then
      b.craftIcon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_Note_01")
    end
    b.titleLabel:SetText(entry.title or "")
    b.detailLabel:SetText(entry.detail or "")
    b.titleLabel:SetFontObject(CP:Font(entry.emphasis and "GameFontNormalLarge" or "GameFontNormal"))
    b.footLabel:SetText(entry.footer or "")
    b.marketLabel:SetWidth((type(b.GetWidth)=="function" and b:GetWidth() or W-110)-70)
    b.marketLabel:SetText(market or "");b.marketLabel:SetShown(market~=nil)
    if market then
      local measured=b.marketLabel:GetStringHeight()
      measured=type(measured)=="number" and measured or 34
      local footHeight=b.footLabel:GetStringHeight()
      footHeight=type(footHeight)=="number" and footHeight or 14
      cardHeight=math.max(cardHeight,52+measured+footHeight+24)
      b.footLabel:ClearAllPoints();b.footLabel:SetPoint("TOPLEFT",b,"TOPLEFT",55,-(52+measured+8))
      b:SetHeight(cardHeight-5)
    end
    if entry.checkbox then CP:RenderCheckbox(b,entry.checkbox,(b:GetWidth() or W-110)) end
    if not entry.slider then
      cardHeight=CP:LayoutVisualCard(b,entry,(type(b.GetWidth)=="function" and b:GetWidth() or W-110))+5
      cardHeight=cardHeight+CP:CardControls(b,entry,(type(b.GetWidth)=="function" and b:GetWidth() or W-110),cardHeight)
      b:SetHeight(cardHeight-5)
    else
      CP:CardControls(b,{},0,0)
      for _,p in ipairs(rawget(b,"metricPanels") or {}) do p:Hide() end
      if rawget(b,"dataTable") then b.dataTable:Hide() end
      b.titleLabel:Show();b.footLabel:Show()
      -- 0.2.1: slider cards with an item (raid stock) show its tooltip like every other item card.
      local item=entry.tooltipItem
      b:SetScript("OnEnter",item and function() CP:ShowCraftTooltip(b,entry.recipeKey or CP.db.view,entry.recipeID,item) end or nil)
      b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
      if b.settingSlider and type(b.settingSlider.SetScript)=="function" then
        b.settingSlider:SetScript("OnEnter",item and function() CP:ShowCraftTooltip(b,entry.recipeKey or CP.db.view,entry.recipeID,item) end or nil)
        b.settingSlider:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
      end
    end
    if entry.remove then
      local x=rawget(b,"removeButton")
      if not x then
        x=CP:StyleClose(CreateFrame("Button",nil,b,"UIPanelCloseButton"));b.removeButton=x
        x:SetSize(24,24);x:SetPoint("TOPRIGHT",b,"TOPRIGHT",-2,-2)
        x:SetScript("OnEnter",function()
          if GameTooltip and x.tip then GameTooltip:SetOwner(x,"ANCHOR_RIGHT");GameTooltip:SetText(x.tip,1,1,1,1,true);GameTooltip:Show() end
        end)
        x:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
      end
      x.tip=entry.removeTip
      x:SetScript("OnClick",function() if GameTooltip then GameTooltip:Hide() end;entry.remove() end)
      x:Show()
      b.titleLabel:SetWidth((b:GetWidth() or W-110)-94)
    end
    if entry.grid then
      gridRow=math.max(gridRow,cardHeight);gridCol=gridCol+1
      if gridCol>=gridCols then offset=offset+gridRow+8;gridCol,gridRow=0,0 end
    else
      offset=offset+cardHeight+1
    end
    b:Show()
    end
  end
  if gridCol>0 then offset=offset+gridRow+8 end
  finishContent(offset+15)
end

-- Recipe list rows ----------------------------------------------------------------------------------------------
local RECIPE_ROW_HEIGHT=44
local RECIPE_ROW_STEP=46
local function listRow(i)
  local r=U.listRows[i]
  if r then return r end
  r=CreateFrame("Button",nil,U.listContent,"BackdropTemplate")
  CP:Round(r,true)
  r:SetHeight(RECIPE_ROW_HEIGHT)
  r.stripe=r:CreateTexture(nil,"OVERLAY");r.stripe:SetWidth(2)
  r.stripe:SetPoint("TOPLEFT",r,"TOPLEFT",0,-3);r.stripe:SetPoint("BOTTOMLEFT",r,"BOTTOMLEFT",0,3)
  r.stripe:SetColorTexture(.902,.741,.412,1)
  r.recipeIcon=r:CreateTexture(nil,"ARTWORK");r.recipeIcon:SetSize(24,24);r.recipeIcon:SetPoint("LEFT",r,"LEFT",10,0)
  r.dot=r:CreateTexture(nil,"OVERLAY");r.dot:SetSize(8,8);r.dot:SetPoint("BOTTOMRIGHT",r.recipeIcon,"BOTTOMRIGHT",2,-2)
  r.nameLabel=text(r,"GameFontHighlight",43,-7,200,"");r.nameLabel:SetWordWrap(false)
  r.subLabel=text(r,"GameFontDisableSmall",43,-25,200,"");r.subLabel:SetWordWrap(false)
  r.chanceLabel=text(r,"GameFontHighlightSmall",0,-15,54,"");r.chanceLabel:SetJustifyH("RIGHT")
  r.costLabel=text(r,"GameFontHighlightSmall",0,-15,80,"");r.costLabel:SetJustifyH("RIGHT")
  -- Unlearned trainer, vendor or AH recipe: one click to the way there.
  r.go=CreateFrame("Button",nil,r)
  r.go:SetSize(20,20)
  r.go:SetNormalTexture("Interface\\Icons\\INV_Misc_Map_01")
  r.go:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
  r.go:SetScript("OnClick",function()
    if not (r.craftRecipe and CP.db) then return end
    local key,id=CP.db.view,r.craftRecipe.id
    local target=CP:LearnTarget(key,id)
    if target and target.location then CP:ShowRecipeLearnMap(key,id,target)
    else CP:GoLearn(key,id,target) end
  end)
  r.go:SetScript("OnEnter",function()
    if not (r.craftRecipe and CP.db and GameTooltip) then return end
    local target=CP:LearnTarget(CP.db.view,r.craftRecipe.id)
    GameTooltip:SetOwner(r.go,"ANCHOR_RIGHT")
    GameTooltip:SetText(target and target.location and L("Karte") or CP:LearnTargetLabel(target) or L("Kein Lernort hinterlegt"))
    if target then
      local where=target.location and target.location.zone and (target.name..", "..target.location.zone) or target.name
      GameTooltip:AddLine(where,1,1,1)
      if target.cost then GameTooltip:AddLine(L("Kosten: ")..CP:FormatCostMoney(target.cost),.8,.8,.8) end
      if target.learnAt then GameTooltip:AddLine(string.format(L("Lernbar ab Skill %d"),target.learnAt),.8,.8,.8) end
    end
    GameTooltip:Show()
  end)
  r.go:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
  r:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
  local h=r:GetHighlightTexture();if h then h:SetVertexColor(CP:Warm(.35,.55,.75,.10)) end
  r:SetScript("OnClick",function() if r.craftRecipe and CP.db then CP:ActivateRecipeRow(CP.db.view,r.craftRecipe) end end)
  r:SetScript("OnEnter",function() if r.craftRecipe then CP:ShowCraftTooltip(r,CP.db.view,r.craftRecipe.id) end end)
  r:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
  U.listRows[i]=r
  return r
end

local function isActive(key,entry,chosen)
  if entry.vendorRecipe then return CP.db.ui.selectedVendorKey==key and CP.db.ui.selectedVendorRecipe==entry.id end
  return chosen and entry.id==chosen.id and not (CP.db.ui.selectedVendorKey==key and CP.db.ui.selectedVendorRecipe) or false
end

local function setRecipeList(key,entries,chosen)
  local offset=tonumber((U.listScroll:GetVerticalScroll())) or 0
  local anchor=not resetContentScroll and U.listRows[math.floor(offset/RECIPE_ROW_STEP)+1]
  local previous=anchor and anchor:IsShown() and anchor.craftRecipe
  local nextOffset
  for _,r in ipairs(U.listRows) do r:Hide() end
  local w=(U.listScroll:GetWidth() or 300)
  if type(w)~="number" or w<=0 then w=300 end
  U.listContent:SetWidth(w)
  local active
  for i,entry in ipairs(entries) do
    local r=listRow(i)
    if type(previous)=="table" and entry.id==previous.id and entry.vendorRecipe==previous.vendorRecipe then
      nextOffset=(i-1)*RECIPE_ROW_STEP+offset%RECIPE_ROW_STEP
    end
    r.craftRecipe=entry
    r:ClearAllPoints();r:SetPoint("TOPLEFT",U.listContent,"TOPLEFT",0,-(i-1)*RECIPE_ROW_STEP);r:SetWidth(w)
    local on=isActive(key,entry,chosen)
    if on then active=entry end
    entry.active=on
    local selected=PALETTE.raised
    r:SetBackdropColor(on and selected[1] or 0,on and selected[2] or 0,on and selected[3] or 0,on and 1 or 0)
    r:SetBackdropBorderColor(0,0,0,0)
    r.stripe:SetShown(on)
    r.recipeIcon:SetTexture(CP:RecipeIcon(key,entry.id));r.recipeIcon:Show()
    dot(r.dot,SKILL_COLORS[colorOf(entry)]);r.dot:Show()
    local learnable=(entry.vendorRecipe or entry.trainerRecipe) and not entry.referenceOnly
    local nameWidth=w-(learnable and 219 or 196)
    r.nameLabel:SetWidth(nameWidth);r.subLabel:SetWidth(nameWidth)
    r.go:ClearAllPoints();r.go:SetPoint("TOPRIGHT",r,"TOPRIGHT",-150,-12);r.go:SetShown(learnable==true)
    r.nameLabel:SetText(entry.name)
    r.nameLabel:SetTextColor(entry.vendorRecipe and .78 or .93,entry.vendorRecipe and .76 or .92,entry.vendorRecipe and .72 or .88)
    local sub
    if entry.referenceOnly then sub=entry.referenceStatus or ""
    elseif entry.trainerRecipe then
      local at=entry.requiredSkill or entry.learnAt
      sub=at and at>((CP.db.professions[key] or {}).skill or 0) and (L("Noch nicht gelernt")..L(" · ab Skill ")..at) or L("Beim Lehrer lernbar")
    elseif entry.vendorRecipe then sub=L("Kaufrezept · ab ")..(entry.recipeCost and CP:CompactMoney(entry.recipeCost) or L("Preis unbekannt"))
    elseif colorOf(entry)=="grey" then sub=L("gibt keine Punkte mehr")
    elseif (entry.missing or 0)==1 then sub=L("1 Teil fehlt")
    elseif (entry.missing or 0)>1 then sub=string.format(L("%d Teile fehlen"),entry.missing)
    elseif entry.fromStorage then sub=L("vorrätig · erst aus Bank/von Twinks holen")
    else sub=L("Sofort machbar") end
    r.subLabel:SetText(sub)
    local chance=(entry.chance or 0)>0
    r.chanceLabel:ClearAllPoints();r.chanceLabel:SetPoint("TOPRIGHT",r,"TOPRIGHT",-92,-15)
    r.chanceLabel:SetText(chance and string.format("%.0f %%",entry.chance*100) or "—")
    r.chanceLabel:SetTextColor(chance and .553 or .663,chance and .847 or .678,chance and .667 or .714)
    r.costLabel:ClearAllPoints();r.costLabel:SetPoint("TOPRIGHT",r,"TOPRIGHT",-8,-15)
    r.costLabel:SetText(CP:ListCostText(entry))
    r:SetAlpha(entry.dimmed and .55 or 1)
    r:Show()
  end
  local height=#entries*RECIPE_ROW_STEP
  U.listContent:SetHeight(math.max(RECIPE_ROW_STEP,height))
  if type(U.listScroll.SetVerticalScroll)=="function" then
    local max=math.max(0,height-(tonumber((U.listScroll:GetHeight())) or 0))
    U.listScroll:SetVerticalScroll(resetContentScroll and 0 or math.min(nextOffset or offset,max))
  end
  return active
end

-- Recipe detail (right pane) ----------------------------------------------------------------------------------------
local function detailLabel(name,font)
  local d=U.detail
  if not d[name] then d[name]=U.detailContent:CreateFontString(nil,"OVERLAY",CP:Font(font or "GameFontHighlightSmall"));d[name]:SetJustifyH("LEFT");d[name]:SetJustifyV("TOP") end
  return d[name]
end
local function detailButton(name,w,h,caption,fn,isPrimary)
  local d=U.detail
  if not d[name] then d[name]=isPrimary and primaryButton(U.detailContent,w,h,caption,fn) or button(U.detailContent,w,h,0,0,caption,fn) end
  return d[name]
end
local function textHeight(node,fallback)
  local n=node:GetStringHeight();return type(n)=="number" and n>0 and n or fallback
end

local function hideDetail()
  U.detail.entry=nil
  for _,v in pairs(U.detail) do if type(v)=="table" and type(v.Hide)=="function" then v:Hide() end end
  for _,r in ipairs(U.detail.matRows or {}) do r:Hide() end
  for _,r in ipairs(U.detail.costRows or {}) do r:Hide() end
  for _,h in ipairs(U.detail.matHeaders or {}) do h:Hide() end
  for _,r in ipairs(U.detail.vendorRows or {}) do r:Hide() end
  for _,p in ipairs(rawget(U.detailContent,"metricPanels") or {}) do p:Hide() end
end

local function renderDetail(key,entry)
  local mark=key..":"..tostring(entry and entry.id)
  if U.detailMark~=mark then
    U.detailMark=mark
    if type(U.detailScroll.SetVerticalScroll)=="function" then U.detailScroll:SetVerticalScroll(0) end
  end
  hideDetail()
  local d=U.detail
  local w=(U.detailScroll:GetWidth() or 300)
  if type(w)~="number" or w<=0 then w=300 end
  U.detailContent:SetWidth(w)
  local inner=w-24
  local y=12
  local function put(node,x,height)
    node:ClearAllPoints();node:SetPoint("TOPLEFT",U.detailContent,"TOPLEFT",x or 12,-y);node:Show()
    y=y+(height or textHeight(node,16))
  end
  if not entry then
    local empty=detailLabel("empty","GameFontHighlight")
    empty:SetWidth(inner);empty:SetText(L("Rezept links auswählen."))
    put(empty,12,20)
    local hint=detailLabel("emptyHint","GameFontDisableSmall")
    hint:SetWidth(inner);hint:SetText(L("Berufsfenster öffnen, damit CraftPilot erlernte Rezepte und Skillfarben einliest."))
    put(hint,12)
    U.detailContent:SetHeight(y+12)
    return
  end
  d.entry=entry
  if not d.iconButton then
    d.iconButton=CreateFrame("Button",nil,U.detailContent)
    d.iconButton:SetSize(30,30)
    d.iconButton:SetPoint("TOPLEFT",U.detailContent,"TOPLEFT",12,-12)
    d.iconButton:SetScript("OnEnter",function(owner)
      if d.entry then CP:ShowCraftTooltip(owner,CP.db.view,d.entry.id) end
    end)
    d.iconButton:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
  end
  d.iconButton:SetNormalTexture(CP:RecipeIcon(key,entry.id))
  d.iconButton:Show()
  local name=detailLabel("name","GameFontNormalLarge");name:SetWidth(inner-40)
  name:SetText((entry.trainerRecipe and L("Lehrerrezept: ") or (entry.vendorRecipe and not entry.referenceOnly and L("Kaufrezept: ") or ""))..entry.name)
  put(name,52,math.max(30,textHeight(name,18)));y=y+6
  local colorLine=detailLabel("color","GameFontHighlightSmall");colorLine:SetWidth(inner)
  local chance=(entry.chance or 0)>0 and string.format(L(" · Skillchance ca. %.0f%%"),entry.chance*100) or ""
  colorLine:SetText((entry.referenceOnly and (entry.referenceStatus or "") or CP:RecipeColorLabel(key,entry.id))..chance)
  put(colorLine,12);y=y+4
  local rangeLabel=detailLabel("rangeLabel","GameFontDisableSmall");rangeLabel:SetWidth(inner)
  local observed=CP.SkillObservationText and CP:SkillObservationText(key,entry.id)
  rangeLabel:SetText(CP:RecipeRangeText(key,entry.id)..(observed and ("\n|cff8fd6a6"..observed.."|r") or ""))
  put(rangeLabel,12);y=y+12

  if entry.vendorRecipe or entry.referenceOnly then
    local info=detailLabel("learnInfo","GameFontHighlightSmall");info:SetWidth(inner)
    if entry.referenceOnly then
      info:SetText(entry.referenceStatus or "")
    elseif entry.trainerRecipe then
      local c=entry.comparison
      info:SetText(L("Noch nicht erlernt · Lernen einmalig: ")..(c.cost.feeUnknown and L("unbekannt") or gold(c.cost.fee))
        ..(c.cashSaving and c.cashSaving>0 and ("\n"..L("Günstiger inkl. Lernen: ")..gold(c.cashSaving)..L(" / erwartetem Punkt")) or ""))
    else
      info:SetText(L("Noch nicht erlernt · Rezeptpreis ab ")..(entry.recipeCost and gold(entry.recipeCost) or L("unbekannt"))..L(" · Angebot prüfen"))
    end
    put(info,12);y=y+10
    if not entry.referenceOnly then
      local target=CP:LearnTarget(key,entry.id)
      local go=detailButton("goLearn",inner,30,"",function() end,true)
      go:SetText(CP:LearnTargetLabel(target) or L("Kein Lernort hinterlegt"))
      local recipeID=entry.id
      go:SetScript("OnClick",function() CP:GoLearn(key,recipeID) end)
      setPrimaryEnabled(go,target~=nil)
      go:SetWidth(inner);put(go,12,36)
      if target and target.location then
        local map=detailButton("learnMap",inner,26,L("Karte"),function() end)
        map:SetScript("OnClick",function() CP:ShowRecipeLearnMap(key,recipeID,target) end)
        map:SetWidth(inner);put(map,12,32)
      end
    end
    if entry.vendorRecipe and not entry.referenceOnly and entry.active then
      local comparison=CP:VendorSkillComparison(key,entry)
      local calc=detailButton("calc",inner,40,"",function() end)
      calc:SetText(comparison.crafts..L("x herstellen + Rezept: ")..(comparison.cost.cashComplete and "" or L("Bekannter Teil: "))..CP:FormatCostMoney(comparison.cost.cash))
      local recipeID,crafts=entry.id,comparison.crafts
      calc:SetScript("OnClick",function() CP:OpenCostCalculation("recipe",key,recipeID,crafts) end)
      calc:SetWidth(inner);put(calc,12,46)
    end
    d.vendorRows=d.vendorRows or {}
    for i,vendor in ipairs(entry.vendors or {}) do
      local row=d.vendorRows[i]
      if not row then
        row=CP:CreateFlatAction(U.detailContent,inner,50,function() end)
        row.nameLabel=text(row,"GameFontHighlightSmall",10,-6,inner-20,"")
        row.infoLabel=text(row,"GameFontDisableSmall",10,-24,inner-20,"")
        row:SetScript("OnClick",function() if row.vendorTarget then CP:SetWaypoint(row.vendorTarget) end end)
        d.vendorRows[i]=row
      end
      row.vendorTarget=vendor.location
      row:SetEnabled(vendor.location~=nil)
      local place=vendor.location and string.format("%s %.1f / %.1f",vendor.location.zone,vendor.location.x*100,vendor.location.y*100) or L("Standort unbekannt")
      row.nameLabel:SetWidth(inner-20);row.infoLabel:SetWidth(inner-20)
      row.nameLabel:SetText(vendor.name.." · "..place)
      row.infoLabel:SetText(CP:VendorOfferPrice(vendor).." · "..L("Klick: Wegpunkt")..(CP:VendorOfferNotes(vendor)~="" and ("\n"..CP:VendorOfferNotes(vendor)) or ""))
      local h=math.max(46,28+textHeight(row.infoLabel,14)+6)
      row:SetSize(inner,h)
      put(row,12,h+4)
    end
    U.detailContent:SetHeight(y+12)
    return
  end

  -- Learned recipe: quantity, materials, actions, cost details.
  local qty=CP:RequestedRecipeQuantity(key,entry.id)
  local advice=CP:CraftSuggestion(key,entry.id)
  local cost=CP:CostCalculation("recipe",key,entry.id,qty)
  d.overview=d.overview or panel(U.detailContent,"raised")
  local overviewHeight=CP:DrawRecipeOverview(d.overview,cost,inner,qty)
  d.overview:SetSize(inner,overviewHeight)
  put(d.overview,12,overviewHeight+8)
  local qtyBox=d.qtyBox or panel(U.detailContent,"raised");d.qtyBox=qtyBox
  local qtyHint=d.qtyHint or text(qtyBox,"GameFontHighlightSmall",10,-8,inner-20,"");d.qtyHint=qtyHint
  qtyHint:SetWidth(inner-20)
  qtyHint:SetText((advice.forward and L("Für Folgeschritte eingeplant · ") or "")..(advice.target>((CP.db.professions[key] or {}).skill or 0)
    and string.format(L("Vorschlag: ca. %d× bis Skill %d"),advice.count,advice.target) or L("Menge frei wählen")))
  local qtyInput=d.qtyInput
  if not qtyInput then
    qtyInput=CP:StyleField(CreateFrame("EditBox",nil,qtyBox,"InputBoxTemplate"));qtyInput:SetSize(46,22);qtyInput:SetAutoFocus(false);qtyInput:SetNumeric(true)
    qtyInput:SetScript("OnEditFocusLost",function(box)
      if CP.redrawing then return end -- only hidden for a moment, still being typed
      local n=tonumber(box:GetText());local k,r=box.recipeKey,box.recipeID
      if n and n==CP:RecipeQuantityOverride(k,r) then return end
      if CP:SetRecipeQuantity(k,r,n or -1) then CP:Render() else box:SetText(tostring(CP:RequestedRecipeQuantity(k,r)));CP:Say(L("Menge 1–9999 eingeben.")) end
    end)
    qtyInput:SetScript("OnEnterPressed",function(box) box:ClearFocus() end)
    qtyInput:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
    d.qtyInput=qtyInput
    d.qtyMinus=button(qtyBox,24,22,0,0,"-",function()
      local e=U.detail.entry;if not e then return end
      CP:SetRecipeQuantity(CP.db.view,e.id,math.max(1,CP:RequestedRecipeQuantity(CP.db.view,e.id)-1));CP:Render()
    end)
    d.qtyPlus=button(qtyBox,24,22,0,0,"+",function()
      local e=U.detail.entry;if not e then return end
      CP:SetRecipeQuantity(CP.db.view,e.id,CP:RequestedRecipeQuantity(CP.db.view,e.id)+1);CP:Render()
    end)
    d.qtyReset=button(qtyBox,90,20,0,0,L("Vorschlag"),function()
      local e=U.detail.entry;if not e then return end
      CP:SetRecipeQuantity(CP.db.view,e.id,nil);CP:Render()
    end)
  end
  qtyInput.recipeKey=key;qtyInput.recipeID=entry.id
  if not qtyInput:HasFocus() then qtyInput:SetText(tostring(qty)) end
  local hintHeight=textHeight(qtyHint,14)
  qtyBox:SetSize(inner,hintHeight+44)
  local row=-(hintHeight+14)
  d.qtyMinus:ClearAllPoints();d.qtyMinus:SetPoint("TOPLEFT",qtyBox,"TOPLEFT",10,row)
  qtyInput:ClearAllPoints();qtyInput:SetPoint("TOPLEFT",qtyBox,"TOPLEFT",44,row)
  d.qtyPlus:ClearAllPoints();d.qtyPlus:SetPoint("TOPLEFT",qtyBox,"TOPLEFT",96,row)
  d.qtyReset:ClearAllPoints();d.qtyReset:SetPoint("TOPRIGHT",qtyBox,"TOPRIGHT",-10,row)
  for _,c in ipairs({qtyHint,qtyInput,d.qtyMinus,d.qtyPlus,d.qtyReset}) do c:Show() end
  put(qtyBox,12,hintHeight+52)

  local openNative=detailButton("open",160,32,L("Berufsfenster öffnen"),function()
    local e=U.detail.entry;if e then CP:OpenLearnedRecipe(CP.db.view,e.id) end
  end,true)
  local addList=detailButton("addList",160,32,L("Auf Einkaufsliste"),function()
    local e=U.detail.entry;if not e then return end
    CP:AddCostDeficits({kind="recipe",key=CP.db.view,id=e.id,quantity=CP:RequestedRecipeQuantity(CP.db.view,e.id)})
    CP:Render()
  end)
  local half=(inner-8)/2
  openNative:SetWidth(half);addList:SetWidth(half)
  openNative:ClearAllPoints();openNative:SetPoint("TOPLEFT",U.detailContent,"TOPLEFT",12,-y);openNative:Show()
  addList:ClearAllPoints();addList:SetPoint("TOPLEFT",U.detailContent,"TOPLEFT",20+half,-y);addList:Show()
  y=y+42

  local cols={{L("Material"),.46,"LEFT"},{L("Bedarf"),.18,"RIGHT"},{L("Vorrat"),.18,"RIGHT"},{L("Kaufen"),.18,"RIGHT"}}
  d.matHeaders=d.matHeaders or {}
  local x=12
  for i,c in ipairs(cols) do
    local h=d.matHeaders[i] or U.detailContent:CreateFontString(nil,"OVERLAY",CP:Font("GameFontDisableSmall"));d.matHeaders[i]=h
    h:ClearAllPoints();h:SetPoint("TOPLEFT",U.detailContent,"TOPLEFT",x,-y);h:SetWidth(inner*c[2]-6);h:SetJustifyH(c[3]);h:SetText(c[1]);h:Show()
    x=x+inner*c[2]
  end
  y=y+18
  d.matRows=d.matRows or {}
  for i,mat in ipairs(cost.materials) do
    local row=d.matRows[i]
    if not row then
      row=CreateFrame("Button",nil,U.detailContent);row:SetHeight(22);row.cells={}
      row.line=row:CreateTexture(nil,"ARTWORK");row.line:SetHeight(1);row.line:SetPoint("TOPLEFT",row,"TOPLEFT",0,0);row.line:SetPoint("TOPRIGHT",row,"TOPRIGHT",0,0)
      row.line:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
      for j=1,4 do row.cells[j]=row:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlightSmall")) end
      row:SetScript("OnEnter",function() if row.itemID and GameTooltip then GameTooltip:SetOwner(row,"ANCHOR_RIGHT");if type(GameTooltip.SetItemByID)=="function" then pcall(GameTooltip.SetItemByID,GameTooltip,row.itemID) end;GameTooltip:Show() end end)
      row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
      d.matRows[i]=row
    end
    row.itemID=mat.id
    local values={CP:ItemName(mat.id),mat.quantity,(mat.bag or 0)+(mat.bankKnown and mat.bank or 0)+(mat.mail or 0)+(mat.altStock or 0),mat.missing}
    x=0
    for j,c in ipairs(cols) do
      local cell=row.cells[j];cell:ClearAllPoints();cell:SetPoint("TOPLEFT",row,"TOPLEFT",x,-5);cell:SetWidth(inner*c[2]-6);cell:SetJustifyH(c[3]);cell:SetWordWrap(false)
      cell:SetText(tostring(values[j]))
      cell:SetTextColor(1,1,1)
      if j==4 then cell:SetTextColor(mat.missing>0 and .94 or .44,mat.missing>0 and .70 or .75,mat.missing>0 and .35 or .54) end
      x=x+inner*c[2]
    end
    row:SetWidth(inner)
    put(row,12,22)
  end
  if #cost.materials==0 then
    local none=detailLabel("noMats","GameFontDisableSmall");none:SetWidth(inner);none:SetText(L("Materialien unbekannt · Berufsfenster aktualisieren."))
    put(none,12)
  end
  y=y+8
  local pickups={}
  for _,mat in ipairs(cost.materials) do
    if (mat.alts or 0)>0 then pickups[#pickups+1]=CP:AltPickupText(mat.id,mat.alts) end
  end
  if #pickups>0 then
    local pickup=detailLabel("altPickup","GameFontHighlightSmall");pickup:SetWidth(inner)
    pickup:SetText("|cff8fd6a6"..L("Von Twinks holen: ")..RESET..table.concat(pickups,", "))
    put(pickup,12);y=y+8
  end
  -- Raw materials one step back: ore for missing bars, cloth for bolts, ...
  local raw=CP.RawMaterialHints and CP:RawMaterialHints(cost.materials,3) or {}
  if #raw>0 then
    local rawLine=detailLabel("rawHint","GameFontHighlightSmall");rawLine:SetWidth(inner)
    rawLine:SetText("|cff8fd6a6"..L("Selbst herstellen: ")..RESET..table.concat(raw,"\n"))
    put(rawLine,12);y=y+8
  end
  -- Made for a later step: say clearly to keep it (or that enough is already there).
  local output=CP:RecipeMarketOutput(key,entry.id)
  local keep=output and CP:KeepEntry(key,output)
  if keep then
    local keepLine=detailLabel("keepLine","GameFontHighlightSmall");keepLine:SetWidth(inner)
    keepLine:SetText((keep.enough and "|cff8fd6a6" or "|cffffd200")..CP:KeepText(keep)..RESET)
    put(keepLine,12);y=y+8
  end
  if advice.nextStep and advice.nextStep.id then
    local nextLine=detailLabel("nextStep","GameFontDisableSmall");nextLine:SetWidth(inner)
    nextLine:SetText(L("Danach: ")..CP:RecipeName(key,advice.nextStep.id)..L(" ab Skill ")..tostring(advice.nextStep.skill or "?"))
    put(nextLine,12);y=y+8
  end
  y=y+2

  local open=CP.db.ui.detailsOpen==true
  local toggle=detailButton("detailsToggle",inner,22,"",function() CP.db.ui.detailsOpen=not CP.db.ui.detailsOpen;CP:Render() end)
  toggle:SetText((open and COLLAPSE or EXPAND)..L("Kosten-Details"))
  toggle:SetWidth(inner);put(toggle,12,28)
  if open then
    local data=CP:RecipeDisplayData(key,entry.id)
    -- Label left, amount right: readable in the narrow detail pane (the three-box strip wrapped).
    local costRows={
      {string.format(L("Zukauf für %d×"),qty),(data.cost.missingBuy==0 and data.cost.unknownRecipes==0) and CP:DisplayMoney(data.cost.buy) or L("unvollständig"),{1,.84,.46}},
    }
    -- What the crafts bring back: the vendor's price is certain, an AH sale only possible, so it is never
    -- counted in costs. Both for the whole quantity.
    local recipe=(CP:RecipeVendorCatalog(key) or {recipes={}}).recipes[entry.id]
    local native=(CP.db.recipes[key] or {})[entry.id]
    local made=qty*math.max(1,(native and native.outputMin) or (recipe and (recipe.count or recipe.yield)) or 1)
    local vendor=data.market and data.market.vendor
    local net=data.market and not data.market.bound and data.market.net
    costRows[#costRows+1]={string.format(L("Händler zahlt sicher (%d×)"),made),vendor and CP:DisplayMoney(vendor*made) or "—",{.91,.90,.87}}
    costRows[#costRows+1]={string.format(L("AH vielleicht (%d×, nicht eingerechnet)"),made),net and CP:DisplayMoney(net*made) or "—",{.55,.9,.7}}
    d.costRows=d.costRows or {}
    for i,row in ipairs(costRows) do
      local line=d.costRows[i]
      if not line then
        line=CreateFrame("Frame",nil,U.detailContent);line:SetHeight(22)
        line.label=line:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlightSmall"));line.label:SetPoint("LEFT",line,"LEFT",0,0);line.label:SetJustifyH("LEFT")
        line.value=line:CreateFontString(nil,"OVERLAY",CP:Font("GameFontHighlight"));line.value:SetPoint("RIGHT",line,"RIGHT",0,0);line.value:SetJustifyH("RIGHT")
        line.sep=line:CreateTexture(nil,"ARTWORK");line.sep:SetHeight(1);line.sep:SetPoint("BOTTOMLEFT",line,"BOTTOMLEFT",0,0);line.sep:SetPoint("BOTTOMRIGHT",line,"BOTTOMRIGHT",0,0)
        line.sep:SetColorTexture(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
        d.costRows[i]=line
      end
      line:SetWidth(inner);line.label:SetWidth(inner*.64);line.value:SetWidth(inner*.36)
      line.label:SetText(row[1]);line.value:SetText(row[2]);line.value:SetTextColor(row[3][1],row[3][2],row[3][3])
      put(line,12,24)
    end
    y=y+6
    local stock=detailLabel("stock","GameFontDisableSmall");stock:SetWidth(inner)
    stock:SetText(string.format(L("Vorrat genutzt: Tasche %d · Bank %s · Zukauf %d"),data.bag,not CP.db.includeBank and L("aus") or (data.bankUnknown and "?" or tostring(data.bank)),data.buy))
    put(stock,12);y=y+8
    local notes={}
    for _,n in ipairs(CP:FollowupNeeds(key,entry.id,qty,advice)) do
      notes[#notes+1]=n.short>0 and string.format(L("%s: Folgeschritt braucht ca. %d · zusätzlich einplanen %d"),CP:ItemName(n.id),n.next,n.short)
        or string.format(L("%s: Folgeschritt braucht ca. %d · Vorrat reicht"),CP:ItemName(n.id),n.next)
    end
    if #notes>0 then
      local follow=detailLabel("follow","GameFontHighlightSmall");follow:SetWidth(inner);follow:SetText(table.concat(notes,"\n"))
      put(follow,12);y=y+8
    end
    local calc=detailButton("costCalc",(inner-8)/2,26,L("Kostenkalkulation"),function()
      local e=U.detail.entry;if e then CP:OpenCostCalculation("recipe",CP.db.view,e.id,CP:RequestedRecipeQuantity(CP.db.view,e.id)) end
    end)
    local eco=detailButton("economy",(inner-8)/2,26,L("Clever skillen"),function() CP:OpenTab("economy") end)
    calc:SetWidth((inner-8)/2);eco:SetWidth((inner-8)/2)
    calc:ClearAllPoints();calc:SetPoint("TOPLEFT",U.detailContent,"TOPLEFT",12,-y);calc:Show()
    eco:ClearAllPoints();eco:SetPoint("TOPLEFT",U.detailContent,"TOPLEFT",20+(inner-8)/2,-y);eco:Show()
    y=y+34
    local note=detailLabel("note","GameFontDisableSmall");note:SetWidth(inner)
    note:SetText(L("Preise sind gespeicherte AH-Scans, keine Live-Angebote."))
    put(note,12)
  end
  U.detailContent:SetHeight(y+12)
  if resetContentScroll and type(U.detailScroll.SetVerticalScroll)=="function" then U.detailScroll:SetVerticalScroll(0) end
end

-- Theme -----------------------------------------------------------------------------------------------------------
local function paint(f,c,alpha)
  if f and type(f.SetBackdropColor)=="function" then
    f:SetBackdropColor(c[1],c[2],c[3],alpha or 1)
    f:SetBackdropBorderColor(PALETTE.border[1],PALETTE.border[2],PALETTE.border[3],1)
  end
end

-- 2.0: Blizzard's own frame art – the rock background and the metal border of its panel windows.
local function setWowSkin(on)
  if on and not U.rock then
    U.rock=frame:CreateTexture(nil,"BACKGROUND",nil,-7)
    U.rock:SetPoint("TOPLEFT",frame,"TOPLEFT",2,-2);U.rock:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-2,2)
    U.rock:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock","REPEAT","REPEAT")
    if type(U.rock.SetHorizTile)=="function" then U.rock:SetHorizTile(true);U.rock:SetVertTile(true) end
    U.metal=CreateFrame("Frame",nil,frame)
    U.metal:SetAllPoints(frame)
    if type(U.metal.SetFrameLevel)=="function" and type(frame.GetFrameLevel)=="function" then
      U.metal:SetFrameLevel((frame:GetFrameLevel() or 1)+40)
    end
    if NineSliceUtil and type(NineSliceUtil.ApplyLayoutByName)=="function" then
      pcall(NineSliceUtil.ApplyLayoutByName,U.metal,"ButtonFrameTemplateNoPortrait")
    end
  end
  if U.rock then U.rock:SetShown(on);U.metal:SetShown(on) end
  -- The metal frame gets a title bar above the window, like Blizzard's panels, so it covers no header row.
  if on and U.metal then
    U.metal:ClearAllPoints();U.metal:SetPoint("TOPLEFT",frame,"TOPLEFT",0,22);U.metal:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",0,0)
    U.rock:ClearAllPoints();U.rock:SetPoint("TOPLEFT",frame,"TOPLEFT",2,20);U.rock:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-2,2)
    if not U.wowTitle then
      U.wowTitle=U.metal:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormal"))
      U.wowTitle:SetPoint("TOP",U.metal,"TOP",0,-5)
      U.wowTitle:SetText("CraftPilot")
    end
    U.close:ClearAllPoints();U.close:SetPoint("TOPRIGHT",frame,"TOPRIGHT",3,24)
    if type(U.close.SetFrameLevel)=="function" and type(U.metal.GetFrameLevel)=="function" then
      U.close:SetFrameLevel((U.metal:GetFrameLevel() or 1)+2)
    end
  elseif U.close then
    U.close:ClearAllPoints();U.close:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-6,-12)
  end
  if U.wowTitle then U.wowTitle:SetShown(on) end
end

-- The cockpit: the case around the pages, and what lies on the window itself moves onto the screen.
local AREA_ICON="Interface\\Icons\\INV_Misc_QuestionMark"
local function setCockpit(on)
  local cockpit=CP.Cockpit
  if on then
    cockpit.Build(frame,U.areas,{
      open=function(area) CP:OpenArea(area) end,
      settings=function() CP:ToggleSettings() end,
      help=function() CP:ToggleHelp() end,
      close=function() frame:Hide() end,
      twinks=function() if CP.db.ui.tab=="twinks" then CP:OpenTab(CP.db.ui.lastMainTab or "now") else CP:OpenTab("twinks") end end,
      companion=function() CP:ToggleSetting("companion") end,
      pick=function(key) CP:ChangeView(key,false) end,
      move=startMove,drop=stopMove})
  end
  cockpit.Show(on)
  if (CP.glass or false)==on then return end
  frame.craftHollow=on or nil
  cockpit.Dress(on)
  stage:ClearAllPoints()
  if on then
    stage:SetPoint("TOPLEFT",frame,"TOPLEFT",cockpit.LEFT,cockpit.LIFT-cockpit.TOP)
    stage:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-cockpit.RIGHT,cockpit.BOTTOM)
  else
    stage:SetAllPoints(frame)
  end
  local line=on and cockpit.C.line or PALETTE.border
  for _,t in ipairs({U.tabLine,U.footerLine,U.listLine,U.plan.footerLine}) do t:SetColorTexture(line[1],line[2],line[3],1) end
  U.profButton:SetParent(on and cockpit.side or header)
  for _,b in ipairs(U.areaTabs) do b:Hide() end
end
local function gaugeState(self)
  local ui,key=self.db.ui,self.db.view
  local record=self.db.professions[key]
  local own={}
  for _,k in ipairs(D.order) do
    if self:OwnsProfession(k) then
      local r=self.db.professions[k]
      own[#own+1]={key=k,name=D.professions[k].name,icon=D.professionIcons[k] or AREA_ICON,skill=r and r.skill,cap=r and r.cap,
        due=r and r.cap and r.cap<300 and r.skill>=r.cap or false}
    end
  end
  local count=self:BasketCount()
  return {width=(type(frame.GetWidth)=="function" and frame:GetWidth()) or W,tab=ui.tab,area=ui.area or "skill",view=key,
    basket=L("Korb")..(count>0 and " ("..count..")" or ""),skill=record and record.skill,cap=record and record.cap,
    companion=ui.companion~=false,professions=own}
end
-- The window grows to what the layout needs; the cockpit has its instruments beside the pages.
local function bounds()
  if CP:CockpitLayout() then return CP.Cockpit.WIDTH,CP.Cockpit.HEIGHT-40,1400,1000 end
  return 750,570,1100,930
end

function CP:ApplyTheme()
  if not self.db then return end
  -- A skin may reset the strata; keep the window above unit frames and action bars.
  -- Only when needed and never in combat (ADDON_ACTION_BLOCKED if the window counts as protected).
  if type(frame.SetFrameStrata)=="function" and not inCombat()
    and not (type(frame.GetFrameStrata)=="function" and frame:GetFrameStrata()=="HIGH") then frame:SetFrameStrata("HIGH") end
  local pref=self.db.ui.skin
  if pref=="classic" then
    PALETTE.window={.16,.115,.07};PALETTE.panel={.20,.145,.085};PALETTE.raised={.24,.175,.10};PALETTE.border={.45,.33,.19}
  else
    PALETTE.window={.082,.094,.114};PALETTE.panel={.102,.122,.153};PALETTE.raised={.137,.165,.200};PALETTE.border={.188,.216,.255}
  end
  local glass=self:CockpitLayout()
  local wowSkin=self:NewDesign() and not glass
  if self.SetWowButtons and (self.wowButtons or false)~=wowSkin then self:SetWowButtons(wowSkin) end
  if wowSkin then
    PALETTE.window={.06,.045,.03};PALETTE.panel={.10,.075,.045};PALETTE.raised={.15,.11,.065};PALETTE.border={.42,.32,.17}
  end
  if glass then
    PALETTE.window={.082,.094,.114};PALETTE.panel={.102,.122,.153};PALETTE.raised={.137,.165,.200};PALETTE.border=self.Cockpit.C.line
  end
  setCockpit(glass)
  local sideColor=pref=="classic" and {.128,.092,.056} or PALETTE.sidebar
  paint(U.rangeChip,PALETTE.raised)
  paint(U.rec,PALETTE.raised)
  paint(U.plan.flowPanel,PALETTE.panel)
  paint(U.detail.overview,PALETTE.raised)
  if U.sideBacking and type(U.sideBacking.SetColorTexture)=="function" then
    U.sideBacking:SetColorTexture(sideColor[1],sideColor[2],sideColor[3],1)
  end
  paint(frame,PALETTE.window,1)
  paint(U.side,sideColor,1)
  if type(header.SetBackdrop)=="function" then header:SetBackdrop(nil) end
  paint(U.listPanel,PALETTE.panel)
  paint(U.detailPanel,PALETTE.panel)
  paint(U.profMenu,PALETTE.raised)
  paint(U.filterMenu,PALETTE.raised)
  setWowSkin(wowSkin)
  U.close:SetShown(not glass)
  if wowSkin and type(frame.SetBackdropColor)=="function" then
    frame:SetBackdropColor(0,0,0,0);frame:SetBackdropBorderColor(0,0,0,0)
    paint(U.listPanel,{0,0,0},.45);paint(U.detailPanel,{0,0,0},.45)
  end
end

function CP:FitWindow(w,h)
  local minW,minH,maxW,maxH=bounds()
  if type(frame.SetResizeBounds)=="function" then frame:SetResizeBounds(minW,minH,maxW,maxH) end
  if self:CockpitLayout() and (w<minW or h<minH) then h=math.max(h,self.Cockpit.HEIGHT) end
  frame:SetSize(math.max(minW,math.min(maxW,w)),math.max(minH,math.min(maxH,h)))
end

-- Window position ---------------------------------------------------------------------------------------------------
local restored=false
function CP:RestoreWindowPosition()
  if restored or not self.db then return end
  restored=true
  self:FitWindow(self.db.ui.width or W,self.db.ui.height or H)
  local pos=self.db.ui.position
  if type(pos)=="table" and type(pos.point)=="string"
     and type(pos.relPoint)=="string" and type(pos.x)=="number"
     and type(pos.y)=="number" then
    frame:ClearAllPoints()
    frame:SetPoint(pos.point,UIParent,pos.relPoint,pos.x,pos.y)
  end
end

function CP:SaveWindowPosition()
  if not self.db then return end
  local w=type(frame.GetWidth)=="function" and frame:GetWidth()
  local h=type(frame.GetHeight)=="function" and frame:GetHeight()
  local minW,minH,maxW,maxH=bounds()
  if type(w)=="number" then self.db.ui.width=math.max(minW,math.min(maxW,w)) end
  if type(h)=="number" then self.db.ui.height=math.max(minH,math.min(maxH,h)) end
  local point,_,relPoint,x,y=frame:GetPoint(1)
  if type(point)=="string" and type(relPoint)=="string" and
     type(x)=="number" and type(y)=="number" then
    self.db.ui.position={point=point,relPoint=relPoint,x=x,y=y}
  end
end

function CP:ResetWindowPosition()
  if not self.db then return end
  self.db.ui.position=nil
  frame:ClearAllPoints()
  frame:SetPoint("CENTER",UIParent,"CENTER",0,0)
  self:Say(L("Fensterposition zurückgesetzt."))
end

-- Static layout (depends on window size only) -----------------------------------------------------------------------
local function layout()
  local w=width()
  local inner=w-36
  U.title:ClearAllPoints();U.title:SetPoint("LEFT",header,"LEFT",50,0)
  U.profButton:ClearAllPoints();U.profButton:SetPoint("LEFT",header,"LEFT",14,0)
  U.profMenu:ClearAllPoints();U.profMenu:SetPoint("TOPLEFT",U.profButton,"BOTTOMLEFT",0,-4)
  U.close:ClearAllPoints();U.close:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-6,-12)
  U.gear:ClearAllPoints();U.gear:SetPoint("RIGHT",header,"RIGHT",-44,0)
  U.help:ClearAllPoints();U.help:SetPoint("RIGHT",U.gear,"LEFT",-6,0)
  U.priceChip:ClearAllPoints();U.priceChip:SetPoint("RIGHT",U.help,"LEFT",-10,0)
  U.skillText:ClearAllPoints();U.skillText:SetPoint("RIGHT",U.priceChip,"LEFT",-10,0)
  U.skillBar:ClearAllPoints();U.skillBar:SetPoint("LEFT",U.profButton,"RIGHT",14,0);U.skillBar:SetPoint("RIGHT",U.skillText,"LEFT",-8,0)
  U.skillHover:ClearAllPoints();U.skillHover:SetPoint("TOPLEFT",U.skillBar,"TOPLEFT",0,10);U.skillHover:SetPoint("BOTTOMRIGHT",U.skillText,"BOTTOMRIGHT",0,-10)
  if CP:NewDesign() then
    -- 2.0: logo, profession, skill and status in one header row; pages and search in the second.
    if U.title then U.title:Hide() end
    if brandFrame then brandFrame:Show();brandFrame:ClearAllPoints();brandFrame:SetPoint("TOPLEFT",header,"TOPLEFT",12,-12) end
    U.profButton:ClearAllPoints();U.profButton:SetPoint("TOPLEFT",header,"TOPLEFT",50,-12);U.profButton:SetSize(180,30)
    U.profMenu:ClearAllPoints();U.profMenu:SetPoint("TOPLEFT",U.profButton,"BOTTOMLEFT",0,-4)
    U.gear:ClearAllPoints();U.gear:SetPoint("TOPRIGHT",header,"TOPRIGHT",-44,-12)
    U.help:ClearAllPoints();U.help:SetPoint("RIGHT",U.gear,"LEFT",-6,0)
    U.twinksButton:ClearAllPoints();U.twinksButton:SetPoint("RIGHT",U.help,"LEFT",-8,0)
    U.priceChip:ClearAllPoints();U.priceChip:SetPoint("RIGHT",U.twinksButton,"LEFT",-8,0)
    -- A profession bar as in the game: textured blue fill, a frame around it and the rank inside.
    U.skillBar:ClearAllPoints();U.skillBar:SetPoint("LEFT",U.profButton,"RIGHT",16,0);U.skillBar:SetPoint("RIGHT",U.priceChip,"LEFT",-14,0)
    U.skillBar:SetHeight(18)
    if type(U.skillBar.SetStatusBarTexture)=="function" then U.skillBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar") end
    if type(U.skillBar.SetStatusBarColor)=="function" then U.skillBar:SetStatusBarColor(.12,.38,.86,1) end
    U.skillTrack:SetColorTexture(.03,.03,.05,.85)
    if not U.skillBorder then
      U.skillBorder=CreateFrame("Frame",nil,U.skillBar,"BackdropTemplate")
      U.skillBorder:SetPoint("TOPLEFT",U.skillBar,"TOPLEFT",-5,5);U.skillBorder:SetPoint("BOTTOMRIGHT",U.skillBar,"BOTTOMRIGHT",5,-5)
      if type(U.skillBorder.SetBackdrop)=="function" then
        U.skillBorder:SetBackdrop({edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12})
        U.skillBorder:SetBackdropBorderColor(.75,.62,.38,1)
      end
    end
    U.skillBorder:Show()
    U.skillText:ClearAllPoints();U.skillText:SetPoint("CENTER",U.skillBar,"CENTER",0,0);U.skillText:SetWidth(160)
    U.skillText:SetJustifyH("CENTER")
    if type(U.skillText.SetParent)=="function" then U.skillText:SetParent(U.skillBorder) end
    U.skillHover:ClearAllPoints();U.skillHover:SetPoint("TOPLEFT",U.skillBar,"TOPLEFT",0,0);U.skillHover:SetPoint("BOTTOMRIGHT",U.skillBar,"BOTTOMRIGHT",0,0)
    U.reservedChip:ClearAllPoints();U.reservedChip:Hide()
    U.itemSearch:ClearAllPoints();U.itemSearch:SetPoint("TOPRIGHT",header,"TOPRIGHT",-20,-62);U.itemSearch:SetSize(200,24)
    U.back:ClearAllPoints();U.back:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-230,-62)
    U.section:SetWidth(inner)
    content:SetWidth(inner-26)
    for _,r in ipairs(U.rows) do if type(r.SetWidth)=="function" then r:SetWidth(inner-36) end end
    U.footerLine:ClearAllPoints();U.footerLine:SetPoint("BOTTOMLEFT",stage,"BOTTOMLEFT",1,32);U.footerLine:SetPoint("BOTTOMRIGHT",stage,"BOTTOMRIGHT",-1,32)
    U.footer:ClearAllPoints();U.footer:SetPoint("BOTTOMLEFT",stage,"BOTTOMLEFT",18,12);U.footer:SetWidth(inner-140)
    U.report:ClearAllPoints();U.report:SetPoint("LEFT",U.footer,"RIGHT",10,0)
    for i,b in ipairs(U.endgameButtons) do b:ClearAllPoints();b:SetPoint("TOPLEFT",stage,"TOPLEFT",18+(i-1)*134,-104) end
    for i,b in ipairs(U.itemButtons) do b:ClearAllPoints();b:SetPoint("TOPLEFT",stage,"TOPLEFT",18+(i-1)*134,-104) end
    U.itemResults:ClearAllPoints();U.itemResults:SetPoint("TOPLEFT",stage,"TOPLEFT",432,-104)
    if CP.glass then
      -- profession and skill stand among the instruments, the state of the prices beside the help
      local side,cockpit=CP.Cockpit.side,CP.Cockpit
      brandFrame:Hide()
      U.skillBar:Hide()
      U.report:ClearAllPoints();U.report:SetPoint("BOTTOMRIGHT",stage,"BOTTOMRIGHT",-20,6)
      U.settingsDone:ClearAllPoints();U.settingsDone:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-20,-61)
      U.profButton:ClearAllPoints();U.profButton:SetPoint("TOP",side,"TOP",0,-17);U.profButton:SetSize(cockpit.RIGHT-28,26)
      U.profMenu:ClearAllPoints();U.profMenu:SetPoint("TOPRIGHT",U.profButton,"TOPLEFT",-10,0)
      U.skillHover:SetParent(side)
      U.skillHover:ClearAllPoints();U.skillHover:SetPoint("TOPLEFT",side.dial,"TOPLEFT",0,0);U.skillHover:SetPoint("BOTTOMRIGHT",side.dial,"BOTTOMRIGHT",0,0)
      U.priceChip:SetParent(cockpit.frame)
      U.priceChip:ClearAllPoints();U.priceChip:SetPoint("TOPRIGHT",cockpit.frame,"TOPRIGHT",-108,-16)
    else
      U.skillBar:Show();U.skillHover:SetParent(header);U.priceChip:SetParent(header)
      U.settingsDone:ClearAllPoints();U.settingsDone:SetPoint("TOPRIGHT",header,"TOPRIGHT",-45,-55)
    end
    return
  end
  -- 0.2.3: brand, profession and skill in the sidebar; page title and status fields in the header.
  if U.skillBorder then U.skillBorder:Hide() end
  U.skillBar:Show();U.skillHover:SetParent(header);U.priceChip:SetParent(header)
  U.settingsDone:ClearAllPoints();U.settingsDone:SetPoint("TOPRIGHT",header,"TOPRIGHT",-45,-55)
  if type(U.skillText.SetParent)=="function" then U.skillText:SetParent(header) end
  U.skillText:SetJustifyH("RIGHT")
  U.skillBar:SetHeight(6)
  if type(U.skillBar.SetStatusBarTexture)=="function" then U.skillBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8") end
  if type(U.skillBar.SetStatusBarColor)=="function" then U.skillBar:SetStatusBarColor(.88,.69,.31,1) end
  U.skillTrack:SetColorTexture(CP:Warm(.15,.17,.2,1))
  if U.title then U.title:Hide() end
  if brandFrame then brandFrame:Hide() end
  U.profButton:ClearAllPoints();U.profButton:SetPoint("TOPLEFT",side,"TOPLEFT",8,-54);U.profButton:SetSize(SIDE-16,30)
  U.profMenu:ClearAllPoints();U.profMenu:SetPoint("TOPLEFT",U.profButton,"TOPRIGHT",6,0)
  if type(U.profMenu.SetFrameLevel)=="function" and type(side.GetFrameLevel)=="function" then
    local level=side:GetFrameLevel();if type(level)=="number" then U.profMenu:SetFrameLevel(level+30) end
  end
  U.skillBar:ClearAllPoints();U.skillBar:SetPoint("TOPLEFT",side,"TOPLEFT",12,-92);U.skillBar:SetPoint("TOPRIGHT",side,"TOPRIGHT",-12,-92)
  U.skillText:ClearAllPoints();U.skillText:SetPoint("TOPRIGHT",side,"TOPRIGHT",-12,-100);U.skillText:SetWidth(SIDE-24)
  U.skillHover:ClearAllPoints();U.skillHover:SetPoint("TOPLEFT",U.skillBar,"TOPLEFT",0,6);U.skillHover:SetPoint("BOTTOMRIGHT",U.skillText,"BOTTOMRIGHT",0,-2)
  U.reservedChip:ClearAllPoints();U.reservedChip:SetPoint("RIGHT",U.priceChip,"LEFT",-8,0)
  U.pageTitle:SetWidth(inner-290)
  for i,b in ipairs(U.endgameButtons) do b:ClearAllPoints();b:SetPoint("TOPLEFT",stage,"TOPLEFT",18+(i-1)*134,-104) end
  for i,b in ipairs(U.itemButtons) do b:ClearAllPoints();b:SetPoint("TOPLEFT",stage,"TOPLEFT",18+(i-1)*134,-104) end
  U.itemSearch:ClearAllPoints();U.itemSearch:SetPoint("TOPLEFT",stage,"TOPLEFT",432,-105)
  U.itemResults:ClearAllPoints();U.itemResults:SetPoint("TOPLEFT",stage,"TOPLEFT",704,-104)
  U.back:ClearAllPoints();U.back:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-18,-62)
  U.footerLine:ClearAllPoints();U.footerLine:SetPoint("BOTTOMLEFT",stage,"BOTTOMLEFT",1,32);U.footerLine:SetPoint("BOTTOMRIGHT",stage,"BOTTOMRIGHT",-1,32)
  U.footer:ClearAllPoints();U.footer:SetPoint("BOTTOMLEFT",stage,"BOTTOMLEFT",18,12);U.footer:SetWidth(inner-140)
  U.report:ClearAllPoints();U.report:SetPoint("LEFT",U.footer,"RIGHT",10,0)
  U.section:SetWidth(inner)
  content:SetWidth(inner-26)
  for _,r in ipairs(U.rows) do if type(r.SetWidth)=="function" then r:SetWidth(inner-36) end end
end
-- 1.4.4: catch up on what changed while the window was closed.
frame:HookScript("OnShow",function()
  if CP.renderStale and CP.db then CP.renderStale=false;CP:Render() end
  if CP.db then CP:FollowPlansSoon() end
end)
-- Re-render once after resizing settles instead of on every size step.
local resizeToken=0
frame:SetScript("OnSizeChanged",function()
  layout()
  if not (CP.db and frame:IsShown()) then return end
  resizeToken=resizeToken+1
  local token=resizeToken
  if C_Timer and type(C_Timer.After)=="function" then
    C_Timer.After(.15,function() if token==resizeToken and frame:IsShown() then CP:Render() end end)
  end
end)
layout()

-- Navigation ----------------------------------------------------------------------------------------------------
local MAIN={now=true,plan=true,trainers=true,recipes=true,camping=true,twinks=true,endgame=true,items=true}
function CP:AreaPage(area)
  local ui=self.db.ui
  if type(ui.areaPage)~="table" then ui.areaPage={} end
  local def=U.areaByKey[area] or U.areas[1]
  for _,p in ipairs(def.pages) do if p[1]==ui.areaPage[area] then return p[1] end end
  return def.pages[1][1]
end
function CP:OpenArea(area,page)
  if not self.db then return end
  local ui=self.db.ui
  area=U.areaByKey[area] and area or "skill"
  ui.area=area
  if type(ui.areaPage)~="table" then ui.areaPage={} end
  if page then ui.areaPage[area]=page end
  ui.tab="area";ui.lastMainTab="area"
  if U.profMenu then U.profMenu:Hide();U.filterMenu:Hide() end
  frame:Show()
  self:Render()
end
-- Where a page of the classic layout lives in the new one, so every existing link keeps working.
local function areaFor(self,tab)
  local ui=self.db.ui
  if tab=="area" then return ui.area or "skill" end
  if tab=="now" then return "skill","now" end
  if tab=="plan" then
    local page=ui.planPage
    if page=="projects" then return "goals","projects" end
    if page=="leftovers" then return "basket","leftovers" end
    if page=="shopping" then return "basket","list" end
    return "skill",page=="details" and "details" or "crafts"
  end
  if tab=="trainers" then
    if ui.vendorBrowser then return "book","merchants" end
    return "book",(ui.trainerPage=="tour" or ui.trainerPage=="spec") and ui.trainerPage or "trainers"
  end
  if tab=="recipes" then return "book","collection" end
  if tab=="camping" then return "goals","camping" end
  if tab=="reservations" then return "goals","order" end
  if tab=="endgame" then
    local page=ui.endgamePage
    if page=="stock" then return "goals","raid" end
    if page=="wish" then ui.collectFilter="wish";return "book","collection" end
    return "book","gold"
  end
end
function CP:OpenTab(tab)
  if not self.db then return end
  local alias={stages="plan",mats="now",after300="endgame"}
  tab=alias[tab] or tab
  if self:NewDesign() then
    local area,page=areaFor(self,tab)
    if area then return self:OpenArea(area,page) end
  elseif tab=="area" then
    tab="now"
  end
  if not (MAIN[tab] or tab=="economy" or tab=="audit" or tab=="reservations" or tab=="settings" or tab=="help") then return end
  if MAIN[tab] then self.db.ui.lastMainTab=tab end
  self.db.ui.tab=tab
  if U.profMenu then U.profMenu:Hide();U.filterMenu:Hide() end
  frame:Show()
  self:Render()
end

function CP:ToggleSettings()
  if not self.db then return end
  if self.db.ui.tab=="settings" then self:OpenTab(self.db.ui.lastMainTab or "now") else self:OpenTab("settings") end
end

function CP:ToggleHelp()
  if self.db.ui.tab=="help" then self:OpenTab(self.db.ui.lastMainTab or "now") else self:OpenTab("help") end
end

function CP:RenderProfessionMenu()
  local key=self.db.view
  local own,others={},{}
  for _,k in ipairs(D.order) do
    if self:OwnsProfession(k) then own[#own+1]=k else others[#others+1]=k end
  end
  local byKey={}
  for _,item in ipairs(U.profItems) do byKey[item.professionKey]=item;item:Hide() end
  local y=8
  U.profMenu.ownLabel:ClearAllPoints();U.profMenu.ownLabel:SetPoint("TOPLEFT",U.profMenu,"TOPLEFT",10,-y);U.profMenu.ownLabel:SetShown(#own>0)
  if #own>0 then y=y+18 end
  local function add(k,owned)
    local item=byKey[k]
    local record=self.db.professions[k]
    item:ClearAllPoints();item:SetPoint("TOPLEFT",U.profMenu,"TOPLEFT",8,-y)
    item:SetText((owned and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t " or "").."|T"..D.professionIcons[k]..":14|t "..D.professions[k].name
      ..(owned and record and ("  "..MUTED..record.skill.."/"..record.cap..RESET) or ""))
    item.selectionMarker:SetShown(k==key)
    item:Show()
    y=y+28
  end
  for _,k in ipairs(own) do add(k,true) end
  U.profMenu.otherLabel:ClearAllPoints();U.profMenu.otherLabel:SetPoint("TOPLEFT",U.profMenu,"TOPLEFT",10,-(y+4));U.profMenu.otherLabel:SetShown(#others>0)
  if #others>0 then y=y+22 end
  for _,k in ipairs(others) do add(k,false) end
  U.profMenu:SetHeight(y+8)
  -- Owned crafting professions open the game window through a secure spell button on top.
  if inCombat() then return end
  for i,item in ipairs(U.profItems) do
    local k=item.professionKey
    local spell=self.db.ui.autoOpen~=false and self:OwnsProfession(k) and item:IsShown() and self:ProfessionSpellName(k)
    local s=secureButton(i)
    if spell then
      s:SetAttribute("spell",spell)
      s.castSpell=spell
      s.professionKey=k
      s:ClearAllPoints();s:SetPoint("TOPLEFT",item,"TOPLEFT",0,0);s:SetPoint("BOTTOMRIGHT",item,"BOTTOMRIGHT",0,0)
      s:Show()
    else
      s.castSpell=nil
      s:Hide()
    end
  end
end

-- Render ----------------------------------------------------------------------------------------------------------
local function hideAll()
  for _,c in ipairs(U.plan.controls) do c:Hide() end
  for _,c in ipairs(U.trainer.controls) do c:Hide() end
  for _,c in ipairs(U.merchant.controls) do c:Hide() end
  for _,c in ipairs(U.camp) do c:Hide() end
  for _,b in ipairs(U.stageButtons) do b:Hide() end
  for _,b in ipairs(U.buying) do b:Hide() end
  U.campFilter:Hide();U.settingsDone:Hide();U.back:Hide()
  U.listPanel:Hide();U.detailPanel:Hide();U.contentPanel:Hide();U.section:Hide();U.rec:Hide();U.budget:Hide()
  for _,bg in pairs(U.segBg) do bg:Hide() end
end

local function showContent(top,bottom)
  U.contentPanel:ClearAllPoints()
  U.contentPanel:SetPoint("TOPLEFT",stage,"TOPLEFT",18,-top)
  U.contentPanel:SetPoint("BOTTOMRIGHT",stage,"BOTTOMRIGHT",-12,bottom or 42)
  U.contentPanel:Show()
end

local function renderHeader(self,key,prof,record)
  local skill=record and record.skill or 0
  local cap=record and record.cap or 0
  local owned=self:OwnsProfession(key)
  U.profButton:SetText((owned and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t " or "").."|T"..D.professionIcons[key]..":16|t "..prof.name.."  "..ARROW_DOWN)
  if CP.glass then U.profButton:SetText(prof.name) end
  if type(U.skillBar.SetMinMaxValues)=="function" then U.skillBar:SetMinMaxValues(0,math.max(75,cap>0 and cap or 300)) end
  if type(U.skillBar.SetValue)=="function" then U.skillBar:SetValue(math.max(0,skill)) end
  U.skillText:SetText(record and (skill.." / "..cap) or L("nicht eingelesen"))
  local nextRank=self:NextRank(key)
  U.skillTitle=prof.name..(record and ("  "..skill.." / "..cap) or "")
  if nextRank then
    local playerLevel=type(UnitLevel)=="function" and UnitLevel("player") or 0
    local needLevel=self:RankCharacterLevel(key,nextRank)
    local notices={}
    if skill<nextRank.min then notices[#notices+1]=L("ab Berufsskill ")..nextRank.min end
    if playerLevel<needLevel then notices[#notices+1]=L("Charakterstufe ")..needLevel..L(" erforderlich") end
    U.rankText=L("Nächster Rang: ")..nextRank.name..L(" bis ")..nextRank.cap..(#notices>0 and (" ("..table.concat(notices,", ")..")") or "")
  else
    U.rankText=prof.ranksUnverified and L("Ausbildungsanforderungen bitte im Spiel prüfen")
      or record and L("Höchster Ausbildungsrang erreicht")
      or L("Berufsfenster oder Berufeübersicht öffnen, um Daten einzulesen")
  end
  U.skillLines={U.rankText}
  local priceStatus,priceState=self:ProfessionPriceStatus(key)
  U.priceDetail=priceStatus
  U.bankDetail=self:BankStatus()
  local fresh=priceState=="fresh"
  U.priceDot:SetColorTexture(fresh and .30 or .95,fresh and .77 or .70,fresh and .48 or .30,1)
  U.priceText:SetText(fresh and L("AH aktuell") or (priceState=="unknown" and L("AH ohne Scan") or L("AH prüfen")))
  if type(U.priceChip.SetBackdropColor)=="function" then
    U.priceChip:SetBackdropColor(fresh and .10 or .16,fresh and .16 or .14,fresh and .13 or .09,1)
    U.priceChip:SetBackdropBorderColor(0,0,0,0)
  end
  -- 0.2.2: settings and help live in the sidebar.
  U.gear:Hide();U.help:Hide()
  U.profButton:Show();U.priceChip:Show()
  local reserved=0
  for _ in pairs(self.ReservedItems and self:ReservedItems() or {}) do reserved=reserved+1 end
  U.reservedText:SetText(string.format(L("%d Gegenstände reserviert"),reserved))
  U.reservedChip:SetBackdropColor(PALETTE.raised[1],PALETTE.raised[2],PALETTE.raised[3],1)
  U.reservedChip:SetShown(reserved>0)
end

-- 0.2.2: sidebar navigation, page title and subtitle.
local PAGE_SUB={
  trainers=L("Lehrer, Händlerrezepte, Lerntour und Spezialisierung"),
  camping=L("Lagerfeuer, Buffs und Camp-Objekte aller Berufe"),
  twinks=L("Bestände, Cooldowns und Hersteller deiner Charaktere"),
  items=L("Wofür ein Gegenstand gebraucht wird, wer ihn herstellt und was du jetzt bauen kannst"),
  help=L("So funktioniert CraftPilot"),
}
local ENDGAME_SUB={
  profit=L("Was deine erlernten Rezepte einbringen · eigene Materialien zählen mit ihrem Verkaufswert"),
  stock=L("Tränke, Fläschchen und Essen für den Raid · reserviert und gegen Verkauf geschützt"),
  wish=L("Deine Wunschrezepte und ihre Bezugsquellen"),
  favor=L("Rezepte für Merchant's Favor und wann sie sich bezahlt machen"),
}
local function navState(b,on)
  if b.bg and type(b.bg.SetColorTexture)=="function" then
    if on then b.bg:SetColorTexture(PALETTE.raised[1],PALETTE.raised[2],PALETTE.raised[3],1) else b.bg:SetColorTexture(1,1,1,0) end
  end
  b.selectionMarker:SetShown(on)
  if b.label and type(b.label.SetTextColor)=="function" then
    if on then b.label:SetTextColor(.95,.94,.91) else b.label:SetTextColor(.72,.74,.76) end
  end
end
local function renderTabs(self,tab,prof,inner)
  local compact=tab=="now" or tab=="plan"
  local headerHeight=compact and 72 or 94
  U.pageTop=headerHeight+11
  header:SetHeight(headerHeight-1)
  U.tabLine:ClearAllPoints()
  U.tabLine:SetPoint("TOPLEFT",stage,"TOPLEFT",1,-headerHeight)
  U.tabLine:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-1,-headerHeight)
  U.pageTitle:ClearAllPoints();U.pageTitle:SetPoint("TOPLEFT",header,"TOPLEFT",18,compact and -13 or -25)
  U.pageSub:ClearAllPoints();U.pageSub:SetPoint("TOPLEFT",header,"TOPLEFT",18,compact and -39 or -49)
  U.pageSub:SetWidth(compact and inner-300 or inner-60)
  U.priceChip:ClearAllPoints();U.priceChip:SetPoint("TOPRIGHT",header,"TOPRIGHT",-46,compact and -41 or -29)
  local planRange=tab=="plan" and not (prof.gathering and not prof.crafting)
  if planRange then
    local plan=self:PlanFor(self.db.view)
    U.rangeChip.label:SetText(string.format(L("Skill %d %s %d"),plan.start,arrowRight(),plan.target))
  end
  U.rangeChip:SetShown(planRange)
  local mainTab=MAIN[tab] and tab or nil
  local alarms=self.AuctionAlarms and #self:AuctionAlarms() or 0
  for i,b in ipairs(U.tabButtons) do
    local key=U.tabs[i].key
    navState(b,key==mainTab)
    b:SetText(U.tabs[i].label)
    b.badge:SetText(key=="endgame" and alarms>0 and tostring(alarms) or "")
    b:Show()
  end
  navState(U.sideSettings,tab=="settings")
  navState(U.sideHelp,tab=="help")
  U.side:Show()
  for _,b in ipairs(U.endgameButtons) do b:Hide() end
  for _,b in ipairs(U.itemButtons) do b:Hide() end
  U.itemSearch:Hide();U.itemResults:Hide()
  U.recipeToolbar:SetShown(tab=="recipes")
  local titles={items=L("Gegenstände"),now=L("Jetzt skillen"),plan=L("Plan & Einkauf"),trainers=L("Lehrer & Händler"),recipes=L("Rezepte"),camping=L("Camping"),twinks=L("Twinks"),
    settings=L("Einstellungen"),
    endgame=L("Endgame"),help=L("Hilfe"),economy=L("Clever skillen"),audit=L("Berufsdaten"),reservations=L("Vorratsreservierung")}
  local sub=compact and prof.name or PAGE_SUB[tab]
  if tab=="recipes" then sub=prof.name end
  if tab=="endgame" then sub=ENDGAME_SUB[self.db.ui.endgamePage or "profit"] or ENDGAME_SUB.profit end
  U.pageTitle:SetText(titles[tab] or "");U.pageSub:SetText(sub or "")
  U.pageTitle:Show();U.pageSub:SetShown(tab~="settings")
  U.sideFoot:SetText("CraftPilot "..tostring(self.version or ""))
end

local AREA_TITLES={items=L("Gegenstände"),twinks=L("Twinks"),settings=L("Einstellungen"),help=L("Hilfe"),
  economy=L("Clever skillen"),audit=L("Berufsdaten")}
local function renderAreaChrome(self,tab,inner)
  header:SetHeight(93)
  U.pageTop=105
  U.tabLine:ClearAllPoints()
  U.tabLine:SetPoint("TOPLEFT",stage,"TOPLEFT",1,-94)
  U.tabLine:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-1,-94)
  U.side:Hide();U.sideBase:Hide();U.rangeChip:Hide();U.pageSub:Hide()
  for _,b in ipairs(U.endgameButtons) do b:Hide() end
  for _,b in ipairs(U.itemButtons) do b:Hide() end
  U.itemResults:Hide()
  local area=tab=="area" and (self.db.ui.area or "skill") or nil
  local page=area and self:AreaPage(area)
  U.recipeToolbar:SetShown(area=="book" and page=="collection")
  if self.ShowGuildSearch then self:ShowGuildSearch(false) end
  -- The item search belongs to the areas and the item pages, not to settings, help or the alts.
  -- Six pages of Endgame leave no room for it in a narrow window.
  local room=area~="endgame" or width()>=870
  -- the switch for purchases takes a part of the row
  U.itemSearch:SetWidth(area=="skill" and 145 or 200)
  -- the way back stands at the edge, unless the search is there
  if CP.glass then U.back:ClearAllPoints();U.back:SetPoint("TOPRIGHT",stage,"TOPRIGHT",tab=="items" and -230 or -20,-62) end
  U.itemSearch:SetShown((area~=nil and area~="book" and room) or tab=="items")
  if not (type(U.itemSearch.HasFocus)=="function" and U.itemSearch:HasFocus()) then U.itemSearch:SetText(self.db.ui.itemQuery or "") end
  local count=self:BasketCount()
  local selected=0
  for i,b in ipairs(U.areaTabs) do
    local def=U.areas[i]
    b:SetText(def.key=="basket" and count>0 and (def.label.." ("..count..")") or def.label)
    if not b.fallbackTab and type(PanelTemplates_TabResize)=="function" then pcall(PanelTemplates_TabResize,b,0) end
    if def.key==area then selected=i end
    if b.fallbackTab then b.selectionMarker:SetShown(def.key==area) end
    b:SetShown(not CP.glass)
  end
  if not CP.glass and not U.areaTabs[1].fallbackTab and type(PanelTemplates_SetNumTabs)=="function" then
    pcall(PanelTemplates_SetNumTabs,frame,#U.areaTabs)
    pcall(PanelTemplates_SetTab,frame,selected)
  end
  local pages=area and U.areaByKey[area].pages or {}
  local width=#pages>4 and 104 or 116
  for i,b in ipairs(U.areaPages) do
    local p=pages[i]
    if p then
      b.pageKey=p[1];b:SetText(p[2]);b:SetSize(width-4,26)
      b:ClearAllPoints();b:SetPoint("TOPLEFT",header,"TOPLEFT",16+(i-1)*width,-61)
      b.selectionMarker:SetShown(p[1]==page);b:Show()
    else
      b:Hide()
    end
  end
  U.pageTitle:ClearAllPoints();U.pageTitle:SetPoint("TOPLEFT",header,"TOPLEFT",18,-64)
  U.pageTitle:SetText(AREA_TITLES[tab] or "");U.pageTitle:SetShown(area==nil)
  for _,b in ipairs({U.twinksButton,U.gear,U.help}) do b:SetShown(not CP.glass) end
  U.sideFoot:SetText("CraftPilot "..tostring(self.version or ""))
end

local function showBuying(self,prof)
  local area=U.newDesign and self.db.ui.tab=="area"
  if (prof.gathering and not prof.crafting) or (area and (self.db.ui.area or "skill")~="skill") then return end
  local off=self:BuyingOff()
  for i,b in ipairs(U.buying) do
    b:ClearAllPoints()
    if area then b:SetPoint("TOPLEFT",header,"TOPLEFT",372+(i-1)*98,-61) else b:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-18-(2-i)*98,-62) end
    b.selectionMarker:SetShown((i==2)==off);b:Show()
  end
end

local function recipeEntries(self,key,chosen,options,current)
  local ui=self.db.ui
  local offers=self:VendorRecipeOptions(key)
  for _,entry in ipairs(self:TrainerOffersCached(key)) do offers[#offers+1]=entry end
  -- The column headers sort the whole list, not only the learned part of it.
  local function sorted(list)
    if ui.recipeSort~="name" and ui.recipeSort~="chance" then return list end
    local place={};for i,entry in ipairs(list) do place[entry]=i end
    table.sort(list,function(a,b)
      if ui.recipeSort=="chance" and (a.chance or 0)~=(b.chance or 0) then return (a.chance or 0)>(b.chance or 0) end
      if (a.name or "")~=(b.name or "") then return (a.name or "")<(b.name or "") end
      return place[a]<place[b]
    end)
    return list
  end
  if ui.allRecipes then return sorted(self:AllRecipeOptions(key,options,offers)),"all" end
  if ui.vendorOnly then return sorted(offers),"unlearned" end
  local overview={}
  for _,entry in ipairs(offers) do if entry.trainerRecipe and entry.comparison.cashSaving and entry.comparison.cashSaving>0 then overview[#overview+1]=entry end end
  if current then for _,entry in ipairs(options) do overview[#overview+1]=entry end end
  for _,entry in ipairs(offers) do if not (entry.trainerRecipe and entry.comparison.cashSaving and entry.comparison.cashSaving>0) then overview[#overview+1]=entry end end
  return sorted(overview),"useful"
end

local function renderNow(self,key,prof,record,inner)
  showBuying(self,prof)
  local gatheringOnly=prof.gathering and not prof.crafting
  if gatheringOnly then
    showContent(U.pageTop)
    self.currentRecommendation=nil
    local skill=record and record.skill or 0
    local current=self:CurrentStage(key)
    setVisualCards({
      {title=GOLD..L("AKTUELL")..RESET.."  ·  Skill "..skill,
        detail=current and current[3] or L("Für diesen Beruf ist noch keine geprüfte Sammelroute hinterlegt."),
        footer=L("Unter Route stehen die nächsten Sammelgebiete."),
        icon=key=="herbalism" and "Interface\\Icons\\INV_Misc_Herb_07" or "Interface\\Icons\\INV_Ore_Copper_01",color="gold"},
      {title=L("Sammelweg statt Rezeptmenge"),
        detail=L("Sammeln ergibt keine feste Menge für garantierte Skillpunkte."),
        footer=L("Deshalb erstellt CraftPilot hier keine künstliche Zutaten-Einkaufsliste."),
        icon="Interface\\Icons\\INV_Misc_Map_01",color="blue"}})
    return
  end
  local h=tall()
  local leftW=math.floor((inner-12)*.53)
  local rightW=inner-12-leftW
  local top=U.pageTop
  local recHeight=self:RenderRecommendation(key,inner)
  if recHeight then top=top+recHeight+8 end
  local skill=record and tonumber(record.skill)
  if skill then
    local plan=self.db.plans[key]
    local target=plan and tonumber(plan.target)
    if not target or target<=skill then
      target=math.min(tonumber(record.cap) or 300,skill+25)
    end
    U.rangeChip.label:SetText(target>skill and string.format(L("Skill %d %s %d"),skill,arrowRight(),target)
      or string.format(L("Skill %d"),skill))
    -- The new header has no room for it; Skillen > Route shows the range.
    U.rangeChip:SetShown(not U.newDesign)
  end
  local budgetLine=CP:BudgetLine(key,CP.currentRecommendation)
  if budgetLine then
    U.budget:ClearAllPoints();U.budget:SetPoint("TOPLEFT",stage,"TOPLEFT",18,-top);U.budget:SetSize(inner,28);U.budget:Show()
    U.budget.text:SetWidth(inner-180);U.budget.text:SetText(budgetLine.text)
    U.budget.action:SetText(budgetLine.action)
    top=top+36
  else U.budget:Hide() end
  U.listPanel:ClearAllPoints();U.listPanel:SetPoint("TOPLEFT",stage,"TOPLEFT",18,-top);U.listPanel:SetSize(leftW,h-top-44);U.listPanel:Show()
  U.detailPanel:ClearAllPoints();U.detailPanel:SetPoint("TOPLEFT",stage,"TOPLEFT",30+leftW,-top);U.detailPanel:SetSize(rightW,h-top-44);U.detailPanel:Show()
  U.countText:ClearAllPoints();U.countText:SetPoint("TOPRIGHT",U.listPanel,"TOPRIGHT",-12,-15)
  U.filterMenu:ClearAllPoints();U.filterMenu:SetPoint("TOPLEFT",U.filterButton,"BOTTOMLEFT",0,-4)
  -- Header columns line up with the row labels: rows sit 4 px into the panel and are leftW-30 wide.
  local colX={47,leftW-172,leftW-114}
  local colW={leftW-224,54,80}
  for i,b in ipairs(U.sortCols) do
    b:ClearAllPoints();b:SetPoint("TOPLEFT",U.listPanel,"TOPLEFT",colX[i],-42);b:SetWidth(colW[i])
    local on=self.db.ui.recipeSort==b.sortKey
    b:SetText(b.baseLabel..(on and (b.sortKey=="chance" and (" "..ARROW_DOWN) or (" "..ARROW_UP)) or ""))
    if b.label and type(b.label.SetTextColor)=="function" then if on then b.label:SetTextColor(.88,.69,.31) else b.label:SetTextColor(.56,.60,.64) end end
  end
  U.listLine:ClearAllPoints();U.listLine:SetPoint("TOPLEFT",U.listPanel,"TOPLEFT",1,-62);U.listLine:SetPoint("TOPRIGHT",U.listPanel,"TOPRIGHT",-1,-62)
  U.listScroll:ClearAllPoints();U.listScroll:SetPoint("TOPLEFT",U.listPanel,"TOPLEFT",4,-64);U.listScroll:SetPoint("BOTTOMRIGHT",U.listPanel,"BOTTOMRIGHT",-26,4)
  U.detailScroll:ClearAllPoints();U.detailScroll:SetPoint("TOPLEFT",U.detailPanel,"TOPLEFT",0,-2);U.detailScroll:SetPoint("BOTTOMRIGHT",U.detailPanel,"BOTTOMRIGHT",-24,2)
  if type(U.listScroll.SetWidth)=="function" then U.listScroll:SetWidth(leftW-30) end
  if type(U.detailScroll.SetWidth)=="function" then U.detailScroll:SetWidth(rightW-24) end

  local chosen,options=self:SelectedOption(key)
  local captured=self.db.lastCapture
  local skill=record and record.skill or 0
  local current=captured and captured.key==key and captured.skill==skill
  local entries,viewKey=recipeEntries(self,key,chosen,options or {},current)
  local labels={useful=L("Sinnvolle Rezepte"),unlearned=L("Nicht gelernt"),all=L("Alle Rezepte")}
  U.filterButton:SetText(labels[viewKey].."  "..ARROW_DOWN)
  for _,item in ipairs(U.filterItems) do item.selectionMarker:SetShown(item.viewKey==viewKey) end
  U.countText:SetText(string.format(#entries==1 and L("%d Rezept") or L("%d Rezepte"),#entries))
  local active=setRecipeList(key,entries,chosen)
  if not active and chosen and (#entries>0 or chosen.outside) then active=chosen end
  if #entries==0 then
    local row=listRow(1)
    row.craftRecipe=nil
    row:ClearAllPoints();row:SetPoint("TOPLEFT",U.listContent,"TOPLEFT",0,0);row:SetWidth(leftW-30)
    row.nameLabel:SetWidth(leftW-82);row.subLabel:SetWidth(leftW-82)
    row.nameLabel:SetText(not record and L("Beruf noch nicht auf diesem Charakter erfasst.")
      or (not current and L("Berufsfenster öffnen und aktualisieren.") or L("Keine passenden Rezepte.")))
    row.subLabel:SetText(not current and L("Nur aktuelle Skillfarben lassen sich sinnvoll vergleichen.") or L("Filter oben ändern oder alle Rezepte anzeigen."))
    row.chanceLabel:SetText("");row.costLabel:SetText("");row.stripe:Hide();row.dot:Hide();row.recipeIcon:Hide();row.go:Hide()
    row:SetBackdropColor(0,0,0,0);row:SetBackdropBorderColor(0,0,0,0)
    row:Show()
  end
  renderDetail(key,active)
end

local function renderPlan(self,key,prof,record,inner)
  showBuying(self,prof)
  local ui=self.db.ui
  local gatheringOnly=prof.gathering and not prof.crafting
  local skill=record and record.skill or 0
  local y=U.pageTop
  local stages=D.stages[key]
  if stages then
    local n=#stages
    local bw=(inner-(n-1)*3)/n
    for i,segment in ipairs(stages) do
      local b=U.stageButtons[i]
      if not b then
        b=button(stage,60,26,0,0,"",function() end)
        U.stageButtons[i]=b
      end
      local first,last,description=segment[1],segment[2],segment[3]
      local done=skill>=last
      local active=skill>=first and skill<last
      b:ClearAllPoints();b:SetPoint("TOPLEFT",stage,"TOPLEFT",18+(i-1)*(bw+3),-y);b:SetSize(bw,26)
      b:SetText((done and "|cff7fc898" or (active and "|cfff0d08a" or "|cff9aa3ad"))..first.."–"..last..RESET)
      local p=self:PlanFor(key)
      b.selectionMarker:SetShown(p.start<last and p.target>first and not gatheringOnly)
      tooltip(b,first.."–"..last..(done and (" · "..L("erledigt")) or (active and (" · "..L("jetzt")) or "")),{description,
        gatheringOnly and L("Sammelbereich ohne garantierte Erntemenge") or L("Klick: Bereich für den Plan übernehmen")})
      b:SetScript("OnClick",function()
        if not gatheringOnly and CP:SetPlanRange(key,math.max(first,math.min(skill,last-1)),last) then CP:Render() end
      end)
      b:Show()
    end
    y=y+36
  end
  if gatheringOnly then
    showContent(y)
    setVisualCards({{title=L("Sammelberuf · kein Rezept-Einkaufsplan"),detail=L("Die Etappen oben zeigen Sammelgebiete; Lehrer stehen unter Rezepte."),color="blue"}})
    return
  end
  if not ({shopping=true,crafts=true,leftovers=true,details=true,projects=true})[ui.planPage] then ui.planPage="shopping" end
  local page=ui.planPage
  syncPlanFields(key)
  local pending=self:RouteBuildPending(key)
  place(U.plan.rangeLabel,18,y+7);U.plan.rangeLabel:Show()
  place(U.plan.rangeStart,48,y+1);U.plan.rangeStart:Show()
  place(U.plan.targetLabel,102,y+7);U.plan.targetLabel:Show()
  place(U.plan.rangeEnd,124,y+1);U.plan.rangeEnd:Show()
  place(U.plan.build,182,y,130);U.plan.build:Show()
  U.plan.build:SetText(pending and L("Berechne…") or (self:AutoRouteShopping(key) and L("Neu berechnen") or L("Plan erstellen")))
  setPrimaryEnabled(U.plan.build,self:Catalog(key)~=nil and not pending)
  local segW=92
  local tabsStart=18+inner-#U.plan.pages*segW-3
  local stacked=tabsStart<324
  local tabsY=y+(stacked and 36 or 0)
  if stacked then tabsStart=21 end
  for i,b in ipairs(U.plan.pages) do
    place(b,tabsStart+(i-1)*segW,tabsY+1,segW);b:Show()
    b.selectionMarker:SetShown(b.pageKey==page)
  end
  segmentGroup("plan",U.plan.pages)
  y=tabsY+38
  local plan=self:PlanFor(key)
  local route=self:AutoRouteShopping(key)
  local workflow=string.format((self:BuyingOff() and L("Bereich planen %s Material holen oder farmen %s Herstellen") or L("Bereich planen %s Material holen oder kaufen %s Herstellen")),arrowRight(),arrowRight())
  if route then
    local seen, learn={},0
    for _,steps in ipairs({route.steps or {},route.intermediates or {}}) do
      for _,step in ipairs(steps) do
        local recipe=(self.db.recipes[step.key or key] or {})[step.id]
        if not seen[step.id] and step.source~="start" and not (recipe and recipe.learned) then
          seen[step.id]=true;learn=learn+1
        end
      end
    end
    workflow=learn>0 and string.format((self:BuyingOff() and L("%d Rezepte lernen %s Material holen oder farmen %s Herstellen") or L("%d Rezepte lernen %s Material holen oder kaufen %s Herstellen")),learn,arrowRight(),arrowRight())
      or string.format((self:BuyingOff() and L("Material holen oder farmen %s Herstellen %s Neu bewerten") or L("Material holen oder kaufen %s Herstellen %s Neu bewerten")),arrowRight(),arrowRight())
  elseif next(plan.crafts) then
    workflow=string.format((self:BuyingOff() and L("Material holen oder farmen %s Herstellen %s Neu bewerten") or L("Material holen oder kaufen %s Herstellen %s Neu bewerten")),arrowRight(),arrowRight())
  end
  U.plan.workflow:SetWidth(inner-20)
  U.plan.workflow:SetText(workflow)
  local flowHeight=textHeight(U.plan.workflow,16)+16
  place(U.plan.flowPanel,18,y,inner,flowHeight);U.plan.flowPanel:Show()
  y=y+flowHeight+10
  if page=="crafts" then
    local p=self:PlanFor(key);local choice=self:SelectedOption(key)
    place(U.plan.quantityLabel,18,y+7);U.plan.quantityLabel:Show()
    place(U.plan.rangeQty,70,y+1);U.plan.rangeQty:Show()
    place(U.plan.add,126,y,210);U.plan.add:Show()
    U.plan.add:SetEnabled(choice~=nil and not p.autoMode and not (ui.selectedVendorKey==key and ui.selectedVendorRecipe))
    place(U.plan.draft,344,y,150);U.plan.draft:Show()
    place(U.plan.clear,502,y,120);U.plan.clear:Show()
    y=y+36
  elseif page=="details" then
    place(U.plan.clear,18,y,140);U.plan.clear:Show()
    y=y+36
  end
  U.plan.clear:SetText(self.pendingPlanClear==key and L("Bestätigen?") or L("Plan leeren"))
  local bottomBar=page=="shopping"
  showContent(y,bottomBar and 92 or 42)
  local cards=self:PlanPageCards(key,page)
  if page=="shopping" then
    local manual=self:PersonalShopping()
    local rows={}
    for id,n in pairs(manual) do
      local _,bag,bank,live,known,alts,mail=self:ItemAvailability(id);local price=self:PriceDetails(id)
      rows[#rows+1]={id=id,quantity=n,bag=bag,bank=bank,mail=mail,altStock=alts,bankKnown=known,missing=n,buy=price.price and price.price*n}
    end
    if #rows>0 then
      cards[#cards+1]={sectionHeader=true,title=L("Persönliche Einkaufsliste"),
        buttons={{label=self.pendingListClear and L("Bestätigen?") or L("Leeren"),action=function() CP:ClearPersonalShopping() end},
          {label=L("Bearbeiten"),action=function() CP:OpenPersonalShopping() end}}}
      cards[#cards+1]={materialTable=rows}
    else
      cards[#cards+1]={title=L("Persönliche Einkaufsliste"),detail=L("Noch nichts hinzugefügt"),color="blue",
        action=function() CP:OpenPersonalShopping() end}
    end
  end
  setVisualCards(cards)
  if bottomBar then
    local h=tall()
    U.plan.footerLine:ClearAllPoints();U.plan.footerLine:SetPoint("TOPLEFT",stage,"TOPLEFT",18,-(h-86));U.plan.footerLine:SetPoint("TOPRIGHT",stage,"TOPRIGHT",-18,-(h-86));U.plan.footerLine:Show()
    local c=self:CostCalculation("plan",key)
    place(U.plan.totalLabel,18,h-80);U.plan.totalLabel:Show()
    place(U.plan.total,18,h-66,260);U.plan.total:Show()
    U.plan.totalLabel:SetText((c.fee>0 or c.feeUnknown) and L("Gesamt inkl. Lernen") or L("Geschätzter Zukauf"))
    U.plan.total:SetText(pending and L("Berechne…") or self:PurchaseEstimate(c.cash,c.cashComplete))
    place(U.plan.export,18+inner-150,h-80,150);U.plan.export:SetShown(not self:BuyingOff());setPrimaryEnabled(U.plan.export,not pending)
    place(U.plan.print,18+inner-150-8-140,h-80,140);U.plan.print:Show()
    place(U.plan.manual,18+inner-150-8-140-8-150,h-80,150);U.plan.manual:Show()
  end
end

local function renderTrainers(self,key,prof,inner)
  local ui=self.db.ui
  local merchants=ui.vendorBrowser==true and not (prof.gathering and not prof.crafting)
  local page=merchants and "merchants" or ((ui.trainerPage=="tour" or ui.trainerPage=="spec") and ui.trainerPage or "trainers")
  local y=106
  if U.newDesign then
    y=70
  else
    for i,b in ipairs(U.trainer.pages) do
      place(b,18+(i-1)*130,y+1,130);b:Show();b.selectionMarker:SetShown(b.pageKey==page)
    end
    segmentGroup("trainer",U.trainer.pages)
  end
  if page=="tour" or page=="spec" then
    showContent(y+36)
    setVisualCards(page=="tour" and self:LearnTourCards(key) or self:SpecCards(key))
    return
  end
  if merchants then
    y=y+36
    place(U.merchant.searchLabel,18,y+7);place(U.merchant.search,70,y+1,220);place(U.merchant.clear,300,y,70);place(U.merchant.map,378,y,90)
    place(U.merchant.bySkill,18+inner-208,y,100);place(U.merchant.byName,18+inner-100,y,100)
    for _,c in ipairs(U.merchant.controls) do c:Show() end
    if not U.merchant.search:HasFocus() then U.merchant.search.craftSync=true;U.merchant.search:SetText(ui.vendorQuery or "");U.merchant.search.craftSync=nil end
    U.merchant.bySkill.selectionMarker:SetShown(ui.vendorSort~="name");U.merchant.byName.selectionMarker:SetShown(ui.vendorSort=="name")
    y=y+36
    showContent(y+22)
    local rows=self:VendorRecipeBrowseOptions(key,ui.vendorQuery,ui.vendorSort)
    U.section:ClearAllPoints();U.section:SetPoint("TOPLEFT",stage,"TOPLEFT",19,-y);U.section:Show()
    U.section:SetText(string.format(L("Händlerrezepte · %d Treffer · alle Skillstufen"),#rows))
    if #rows>0 then setRecipeRows(key,rows,nil) else setRows({L("Keine hinterlegten Händlerrezepte für diese Suche."),L("Suche leeren oder einen anderen Beruf wählen. Der Datenbestand ist nicht vollständig live bestätigt.")}) end
    return
  end
  local choices,rank,recommended,nearest=self:TrainerChoices(key)
  -- Four page segments fill the first row; the trainer actions sit on the second next to the rank text.
  y=y+36
  place(U.trainer.nearest,18+inner-150,y,150);U.trainer.nearest:Show();U.trainer.nearest:SetEnabled(nearest~=nil)
  place(U.trainer.recommend,18+inner-150-8-190,y,190);U.trainer.recommend:Show();setPrimaryEnabled(U.trainer.recommend,recommended~=nil)
  place(U.trainer.map,18+inner-150-8-190-8-90,y,90);U.trainer.map:Show()
  place(U.trainer.info,18,y+6,inner-460);U.trainer.info:Show()
  local gate=self.RankGate and self:RankGate(key)
  U.trainer.info:SetText(gate and gate.text or (U.rankText or ""))
  y=y+34
  showContent(y)
  local offers={}
  if not (prof.gathering and not prof.crafting) then
    for _,entry in ipairs(self:VendorRecipeOptions(key)) do offers[#offers+1]=entry end
    for _,entry in ipairs(self:TrainerOffersCached(key)) do offers[#offers+1]=entry end
  end
  setTrainerRows(choices,recommended,nearest,ui.selectedTrainers[key],offers,key)
end

local function renderCamping(self,key,inner)
  local y=106
  local w=(inner-16-180)/4
  for i,b in ipairs(U.camp) do
    place(b,18+(i-1)*w,y+1,w);b:Show();b.selectionMarker:SetShown(self.db.ui.campingPage==b.pageKey)
  end
  segmentGroup("camp",U.camp)
  place(U.campFilter,18+inner-180,y,180);U.campFilter:Show()
  U.campFilter:SetText(self.db.ui.campingAll==false and L("Alle Camping-Berufe") or L("Nur gewählter Beruf"))
  showContent(y+36)
  setVisualCards(self:CampingCards(key))
end

local function settingsList(self)
  local groups={general={},route={},display={},advanced={}}
  local order={general=L("ALLGEMEIN"),route=L("REZEPTWAHL UND ROUTE"),display=L("DARSTELLUNG"),advanced=L("ERWEITERT")}
  for _,card in ipairs(self:SettingsCards()) do
    local g=groups[card.group or "advanced"] or groups.advanced
    g[#g+1]=card
  end
  local out={}
  for _,name in ipairs({"general","route","display"}) do
    if #groups[name]>0 then
      out[#out+1]={sectionHeader=true,title=order[name]}
      for _,card in ipairs(groups[name]) do out[#out+1]=card end
    end
  end
  local open=self.db.ui.settingsAdvanced==true
  out[#out+1]={title=(open and COLLAPSE or EXPAND)..L("Erweitert · Punktgrenzen, Vorausschau, Datenquellen"),
    detail=L("Feineinstellungen für Routen, Datenquellen und Prüfwerkzeuge."),footer="",color="gold",
    action=function() CP.db.ui.settingsAdvanced=not CP.db.ui.settingsAdvanced;CP:Render() end}
  if open then for _,card in ipairs(groups.advanced) do out[#out+1]=card end end
  return out
end

function CP:RenderRecommendation(key,inner)
  local rec=self:Recommendation(key)
  self.currentRecommendation=rec
  if not rec then U.rec:Hide();return false end
  U.rec:ClearAllPoints();U.rec:SetPoint("TOPLEFT",stage,"TOPLEFT",18,-(U.pageTop or 83));U.rec:SetWidth(inner);U.rec:Show()
  if type(U.rec.icon.SetTexture)=="function" then U.rec.icon:SetTexture(self:RecipeIcon(key,rec.id)) end
  local w=inner-54-U.rec.search:GetWidth()-28
  U.rec.kicker:SetWidth(w);U.rec.title:SetWidth(w);U.rec.detail:SetWidth(w)
  local title,detail=rec.title,rec.detail
  if not rec.learn and rec.target and rec.target>(self.db.professions[key].skill or 0) then
    title=string.format(L("%d× %s herstellen"),rec.count,rec.name)
    detail=string.format(L("Etwa bis Skill %d"),rec.target).." · "..detail
  end
  U.rec.title:SetText(title)
  local titleHeight=textHeight(U.rec.title,16)
  U.rec.detail:ClearAllPoints();U.rec.detail:SetPoint("TOPLEFT",U.rec,"TOPLEFT",54,-(30+titleHeight))
  U.rec.detail:SetText(detail)
  local height=math.max(64,40+titleHeight+textHeight(U.rec.detail,13))
  U.rec.search:ClearAllPoints();U.rec.search:SetPoint("TOPRIGHT",U.rec,"TOPRIGHT",-12,-(height-30)/2)
  local learningTarget=rec.learningTarget
  U.rec.map:SetShown(learningTarget and learningTarget.location~=nil or self:StationHasMap(rec.id))
  if rec.learn then
    U.rec.search:SetText(self:LearnTargetLabel(learningTarget) or L("Kein Lernort hinterlegt"))
    U.rec.search:SetScript("OnClick",function()
      local r=CP.currentRecommendation
      if r and r.learningTarget then CP:GoLearn(r.key,r.id,r.learningTarget) end
    end)
  elseif rec.missing>0 then
    local missing=0
    for _,material in ipairs(rec.materials) do missing=missing+material.quantity end
    if rec.farmOnly then U.rec.search:SetText(L("Farmgebiete ansehen"));U.rec.search:SetScript("OnClick",function() CP.db.ui.planPage="crafts";CP:OpenTab("plan") end)
    else
    U.rec.search:SetText(missing==1 and L("1 fehlendes Teil zur Liste") or string.format(L("%d fehlende Teile zur Liste"),missing))
    U.rec.search:SetScript("OnClick",function()
      local r=CP.currentRecommendation
      if r then CP:AddCostDeficits({kind="recipe",key=r.key,id=r.id,quantity=r.count}) end
    end)
    end
  elseif not rec.inBags then
    U.rec.search:SetText(L("Vorräte ansehen"))
    U.rec.search:SetScript("OnClick",function()
      local r=CP.currentRecommendation
      if r then CP:OpenCostCalculation("recipe",r.key,r.id,r.count) end
    end)
  else
    U.rec.search:SetText(L("Rezept öffnen"))
    U.rec.search:SetScript("OnClick",function()
      local r=CP.currentRecommendation
      if r then CP:OpenLearnedRecipe(r.key,r.id) end
    end)
  end
  primary(U.rec.search)
  setPrimaryEnabled(U.rec.search,not rec.learn or (learningTarget and (learningTarget.location~=nil or learningTarget.kind=="ah" or learningTarget.kind=="trainer")) or false)
  local chosen=self:SelectedOption(key)
  U.rec.pick:SetShown(not rec.learn and not (chosen and chosen.id==rec.id and not self.db.ui.selectedVendorRecipe))
  -- Old or missing prices on the way: offer a targeted Auctionator scan of exactly those materials.
  local p=rec.prices
  local doubtful=p and (p.stale+p.missing+p.unknown)>0
  U.rec.prices:SetShown(doubtful==true)
  if doubtful then U.rec.prices:SetText(p.missing>0 and string.format(L("%d ohne Preis"),p.missing) or L("Preise alt")) end
  U.rec.switch:SetShown(rec.alternative~=nil)
  if rec.alternative then
    U.rec.switch:SetText(rec.alternative.source=="cheapest" and L("Günstigsten nehmen") or L("Meinen Plan nehmen"))
  end
  U.rec.auction:SetShown(not rec.learn and rec.missing>0 and not rec.farmOnly)
  local x=54
  for _,b in ipairs({U.rec.map,U.rec.pick,U.rec.auction,U.rec.prices,U.rec.switch}) do
    if b:IsShown() then
      b:ClearAllPoints();b:SetPoint("TOPLEFT",U.rec,"TOPLEFT",x,-height)
      x=x+b:GetWidth()+6
    end
  end
  if x>54 then height=height+36 end
  U.rec:SetHeight(height)
  -- Hover: the whole cheapest path, step by step.
  U.rec:EnableMouse(true)
  tooltip(U.rec,L("Günstigster Weg nach AH-Preisen"),function()
    local r=CP.currentRecommendation
    local lines=r and r.path and CP:PathTooltip(r.path) or {L("Keine Preise für einen Wegvergleich · AH scannen.")}
    -- 1.3.0: why this recipe, compared with the two best alternatives right now.
    local why=r and CP.WhyRecipeLines and CP:WhyRecipeLines(r.key,r.id)
    if why then for i=#why,1,-1 do table.insert(lines,1,why[i]) end end
    -- Hints that did not fit into the banner.
    if r and r.allExtra then
      local all={}
      for part in (r.allExtra.."  ·  "):gmatch("(.-)  ·  ") do all[#all+1]=part end
      for i=#all,1,-1 do table.insert(lines,1,all[i]) end
    end
    return lines
  end)
  return height
end

-- A redraw hides and shows the fields, and a hidden field loses the keyboard: whoever is typing would suddenly press
-- key bindings. The field that had it gets it back with its text and cursor.
--
-- A click on something else is the end of typing: the field takes the number over before the button acts on it. The
-- game keeps the cursor in the field on such a click, so this listens to the mouse. Redrawing waits for the click
-- itself, a button redrawn under the pressed mouse would miss it.
function CP:LeaveField()
  local box=type(GetCurrentKeyBoardFocus)=="function" and GetCurrentKeyBoardFocus() or nil
  if not box or type(box.GetParent)~="function" or type(box.ClearFocus)~="function" then return false end
  if type(IsShiftKeyDown)=="function" and IsShiftKeyDown() then return false end -- an item is being linked into it
  if type(box.IsMouseOver)=="function" and box:IsMouseOver() then return false end
  local parent,ours=box,false
  for _=1,12 do
    parent=type(parent)=="table" and type(parent.GetParent)=="function" and parent:GetParent() or nil
    if not parent then break end
    if parent==self.frame or parent==self.costWindow then ours=true;break end
  end
  if not ours then return false end
  self.holdRender=true
  pcall(box.ClearFocus,box)
  self.holdRender=nil
  if self.renderHeld then
    local function catchUp()
      if not CP.renderHeld then return end
      if type(IsMouseButtonDown)=="function" and IsMouseButtonDown() then C_Timer.After(.1,catchUp) else CP:Render() end
    end
    if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(.15,catchUp) else self:Render() end
  end
  return true
end
local mouse=CreateFrame("Frame")
pcall(mouse.RegisterEvent,mouse,"GLOBAL_MOUSE_DOWN")
mouse:SetScript("OnEvent",function() if CP.db and CP.frame and CP.frame:IsShown() or CP.costWindow and CP.costWindow:IsShown() then CP:LeaveField() end end)

function CP:Render()
  if self.holdRender then self.renderHeld=true;return end
  self.renderHeld=nil
  if self.redrawing then return self:Redraw() end
  local box=type(GetCurrentKeyBoardFocus)=="function" and GetCurrentKeyBoardFocus() or nil
  local text,cursor,recipe
  if box then
    recipe=rawget(box,"recipeID")
    local ok,value=pcall(box.GetText,box);text=ok and value or nil
    ok,value=pcall(box.GetCursorPosition,box);cursor=ok and value or nil
  end
  self.redrawing=true
  local ok,problem=pcall(self.Redraw,self)
  self.redrawing=nil
  -- the same field, but for another recipe by now: what was typed does not belong there
  if box and text and recipe==rawget(box,"recipeID") and type(box.IsVisible)=="function" and box:IsVisible() and not box:HasFocus() then
    if box:GetText()~=text then box:SetText(text) end
    box:SetFocus()
    if cursor then pcall(box.SetCursorPosition,box,cursor) end
  end
  if not ok then error(problem,0) end
end
function CP:Redraw()
  self:InvalidateReservations();self.marketUseCache=nil;self.unlockCache=nil;self.routeAdvice=nil;self.trainerOfferCache=nil
  if not self.db then return end
  self:RestoreWindowPosition()
  self:ApplyTheme()
  local ui=self.db.ui
  local key=self.db.view
  local prof=D.professions[key]
  local record=self.db.professions[key]
  local tab=ui.tab or "now"
  if tab=="stages" then tab="plan" elseif tab=="mats" then tab="now" end
  ui.tab=tab
  local inArea=tab=="area" and (ui.area or "skill")
  local areaPage=inArea and self:AreaPage(inArea)
  -- the plan pages read planPage; set it before the comparison, or the scroll position resets one redraw late
  if inArea=="skill" and areaPage~="now" then ui.planPage=areaPage end
  local context=key..":"..tab..":"..tostring(inArea)..":"..tostring(areaPage)..":"..tostring(ui.endgamePage)..":"..tostring(ui.itemPage)..":"..tostring(ui.itemSelected)..":"..tostring(ui.campingPage)..":"..tostring(ui.campingAll)..":"..tostring(ui.vendorOnly)..":"..tostring(ui.allRecipes)..":"..tostring(ui.planPage)..":"..tostring(ui.vendorBrowser)..":"..tostring(ui.vendorQuery)..":"..tostring(ui.vendorSort)..":"..tostring(ui.trainerPage)..":"..tostring(ui.recipeSort)
  if tab=="recipes" then
    local view=self:CollectionView(key)
    context=context..":"..view.query..":"..(ui.collectFilter or "all")..":"..tostring(view.onlyZone)..":"..view.knownPage..":"..view.missingPage
  end
  resetContentScroll=context~=lastContentContext
  lastContentContext=context
  if tab~="plan" and inArea~="skill" then self.pendingPlanClear=nil end
  if tab~="settings" then self.pendingSettingsReset=nil end
  local inner=width()-36

  local design=self:NewDesign()
  if U.layoutName~=ui.layout then
    local first=U.layoutName==nil
    U.layoutName=ui.layout
    U.newDesign=design
    if not first then self:FitWindow(ui.width or W,ui.height or H) end
    inner=width()-36
    for _,b in ipairs(U.areaTabs) do b:Hide() end
    for _,b in ipairs(U.areaPages) do b:Hide() end
    U.twinksButton:Hide()
    if type(frame.SetClampRectInsets)=="function" then
      if CP.glass then frame:SetClampRectInsets(0,0,0,0) elseif design then frame:SetClampRectInsets(0,0,22,-30) else frame:SetClampRectInsets(-SIDE,0,0,0) end
    end
    layout()
  end
  if design and tab~="area" and not AREA_TITLES[tab] then
    local area,page=areaFor(self,tab)
    ui.area=area or ui.area or "skill"
    if page then if type(ui.areaPage)~="table" then ui.areaPage={} end;ui.areaPage[ui.area]=page end
    tab="area";ui.tab="area"
  end
  if not design and tab=="area" then tab="now";ui.tab="now" end

  renderHeader(self,key,prof,record)
  if CP.glass then
    self.Cockpit.Update(gaugeState(self))
    self.Cockpit.Hint(ui.cockpitHint==true,function() CP:ChooseWindow("wow") end,function() CP:ChooseWindow("cockpit") end)
  end
  if design then renderAreaChrome(self,tab,inner) else renderTabs(self,tab,prof,inner) end
  hideAll()
  clearRows()

  if tab=="area" then
    self:RenderArea(key,prof,record,inner)
    U.footer:SetText("CraftPilot "..tostring(self.version or "").."  ·  "..L("Kauft, lernt und stellt nichts automatisch her."))
    return
  end

  if tab=="settings" then
    U.settingsDone:Show()
    showContent(106)
    setVisualCards(settingsList(self))
  elseif tab=="help" then
    U.back:Show()
    U.section:ClearAllPoints();U.section:SetPoint("TOPLEFT",stage,"TOPLEFT",19,-106);U.section:SetText(L("Hilfe · so funktioniert CraftPilot"));U.section:Show()
    showContent(132)
    setVisualCards(self:HelpCards())
  elseif tab=="economy" or tab=="audit" or tab=="reservations" then
    U.back:Show()
    local titles={economy=L("Clever skillen · verkaufen, behalten oder anders skillen"),audit=L("Berufsdaten · Farbgrenzen und Clientabgleich"),reservations=L("Gemeinsame Vorratsreservierung")}
    U.section:ClearAllPoints();U.section:SetPoint("TOPLEFT",stage,"TOPLEFT",19,-106);U.section:SetText(titles[tab]);U.section:Show()
    showContent(132)
    if tab=="economy" then setVisualCards(self:EconomyCards(key))
    elseif tab=="audit" then setVisualCards(self:ProfessionAuditCards())
    else setVisualCards(self:ReservationCards()) end
  elseif tab=="plan" then
    renderPlan(self,key,prof,record,inner)
  elseif tab=="trainers" then
    renderTrainers(self,key,prof,inner)
  elseif tab=="recipes" then
    local view=self:CollectionView(key)
    if U.collectionSearch:GetText()~=view.query then U.collectionSearch:SetText(view.query) end
    for i,b in ipairs(U.collectionFilters) do self:StyleSegment(b,CP.CollectionKinds[i].key==(ui.collectFilter or "all")) end
    self:StyleSegment(U.collectionLocal,view.onlyZone==true)
    showContent(172)
    setVisualCards(self:CollectionCards(key))
  elseif tab=="camping" then
    renderCamping(self,key,inner)
  elseif tab=="twinks" then
    showContent(106)
    setVisualCards(self:TwinkCards(key))
  elseif tab=="items" then
    local page=ui.itemPage or "search"
    for i,b in ipairs(U.itemButtons) do
      b:Show()
      if b.selectionMarker then b.selectionMarker:SetShown(U.itemPages[i].key==page) end
    end
    segmentGroup("items",U.itemButtons)
    if page=="search" then
      if self.RequestItemNames then self:RequestItemNames() end
      U.itemSearch:Show()
      if not (type(U.itemSearch.HasFocus)=="function" and U.itemSearch:HasFocus()) then U.itemSearch:SetText(ui.itemQuery or "") end
      U.itemResults:SetShown(ui.itemSelected~=nil)
    end
    showContent(140)
    setVisualCards(self:ItemDBCards())
  elseif tab=="endgame" then
    local page=ui.endgamePage or "profit"
    for i,b in ipairs(U.endgameButtons) do
      b:Show()
      if b.selectionMarker then b.selectionMarker:SetShown(U.endgamePages[i].key==page) end
    end
    segmentGroup("endgame",U.endgameButtons)
    showContent(140)
    setVisualCards(self:EndgameCards(key,page))
  else
    renderNow(self,key,prof,record,inner)
  end
  U.footer:SetText("CraftPilot "..tostring(self.version or "").."  ·  "..L("Kauft, lernt und stellt nichts automatisch her."))
  local footerWidth=U.footer:GetStringWidth();if type(footerWidth)=="number" and footerWidth>0 then U.footer:SetWidth(footerWidth) end
end

local function renderCollection(self,key)
  local ui=self.db.ui
  local view=self:CollectionView(key)
  if U.collectionSearch:GetText()~=view.query then U.collectionSearch:SetText(view.query) end
  for i,b in ipairs(U.collectionFilters) do self:StyleSegment(b,CP.CollectionKinds[i].key==(ui.collectFilter or "all")) end
  self:StyleSegment(U.collectionLocal,view.onlyZone==true)
  showContent(172)
  setVisualCards(self:CollectionCards(key))
end

-- 2.0: the page of an area, drawn with the renderers of the classic pages.
function CP:RenderArea(key,prof,record,inner)
  local ui=self.db.ui
  local area=ui.area or "skill"
  local page=self:AreaPage(area)
  if area=="skill" then
    if page=="now" then renderNow(self,key,prof,record,inner);return end
    ui.planPage=page
    renderPlan(self,key,prof,record,inner)
    for _,b in ipairs(U.plan.pages) do b:Hide() end
    if U.segBg.plan then U.segBg.plan:Hide() end
  elseif area=="goals" then
    if page=="camping" then renderCamping(self,key,inner);return end
    showContent(106)
    if page=="projects" then setVisualCards(self:ProjectCards(key))
    elseif page=="raid" then setVisualCards(self:RaidStockCards(key))
    else setVisualCards(self:ReservationCards()) end
  elseif area=="basket" then
    showContent(106)
    setVisualCards(page=="leftovers" and self:LeftoverCards(key) or self:BasketCards())
  elseif area=="endgame" then
    if page=="guild" and self.ShowGuildSearch then
      self:ShowGuildSearch(true)
      showContent(140)
      setVisualCards(self:GuildCards())
      return
    end
    showContent(106)
    local cards
    if page=="keymats" then
      -- key materials, then which profession needs which
      cards=self:EndgameKeyMaterialCards()
      for _,c in ipairs(self:EndgameNetworkCards()) do cards[#cards+1]=c end
    else
      cards=page=="cooldowns" and self:EndgameCooldownCards() or page=="bis" and self:EndgameBiSCards()
        or page=="wishlist" and self:EndgameWishlistCards() or self:EndgameEpicCards()
    end
    setVisualCards(cards)
  else
    if page=="collection" then renderCollection(self,key);return end
    if page=="gold" then
      showContent(106)
      local cards=self:EndgameCards(key,"profit")
      local favor=self:EndgameCards(key,"favor")
      if #favor>0 then
        cards[#cards+1]={sectionHeader=true,title=L("Merchant's Favor")}
        for _,card in ipairs(favor) do cards[#cards+1]=card end
      end
      setVisualCards(cards)
      return
    end
    ui.vendorBrowser=page=="merchants"
    if page~="merchants" then ui.trainerPage=page end
    renderTrainers(self,key,prof,inner)
  end
end

-- The choice holds for characters that have not opened the new window yet, too.
function CP:ChooseWindow(name)
  local ui=self.db.ui
  ui.layout,ui.cockpitHint=name,false
  if self.account then self.account.window=name end
  self:Render()
end

function CP:ToggleWindow()
  if frame:IsShown() then frame:Hide();return end
  -- First start: the help with the three first steps; "Los geht's" marks it as seen.
  if self.db and self.db.ui.firstRunDone==nil then self.db.ui.firstRunDone=false;self.db.ui.tab="help" end
  -- 2.0: one note for players who knew the sidebar.
  if self.db and self.db.ui.firstRunDone~=nil and not self.db.ui.seenLayout20 and self:NewDesign() then
    self.db.ui.seenLayout20=true
    self:Say(L("CraftPilot 2.0: Skillen, Ziele, Korb und Rezepte sind jetzt Reiter unten am Fenster. Das klassische Layout gibt es unter Einstellungen > Fensteraufbau."))
  end
  self:Refresh(true)
  frame:Show()
end
