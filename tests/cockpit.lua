-- The cockpit: standard window with a one-time note, the choice for all characters, and the way back.
local CP,createdFrames=...
local function named(name) for _,f in ipairs(createdFrames) do if rawget(f,"frameName")==name then return f end end end
local ui=CP.db.ui
local saved={layout=ui.layout,tab=ui.tab,area=ui.area,hint=ui.cockpitHint,width=ui.width,height=ui.height,window=CP.account and CP.account.window,shown=CP.frame:IsShown()}
CP.frame:Show()

ui.layout,ui.cockpitHint="cockpit",true
CP:OpenArea("skill","now")
local case=named("CraftPilotProCockpit")
assert(case and case:IsShown() and CP.glass,"The case surrounds the pages")
assert(CP:NewDesign() and CP:CockpitLayout())
assert(CP.frame:GetWidth()>=CP.Cockpit.WIDTH and CP.frame:GetHeight()>=CP.Cockpit.HEIGHT-40,"Room for the instruments")
assert(#case.keys==5 and case.keys[1].lit and not case.keys[2].lit,"One key per area, the open one is lit")
for i=1,5 do assert(not named("CraftPilotProAreaTab"..i):IsShown(),"The keys replace the tabs") end
case.keys[3]:GetScript("OnClick")(case.keys[3])
assert(ui.tab=="area" and ui.area=="basket" and case.keys[3].lit and not case.keys[1].lit)
case.settings:GetScript("OnClick")(case.settings)
assert(ui.tab=="settings" and case.settings.lit)
case.settings:GetScript("OnClick")(case.settings)
assert(ui.tab~="settings")
CP.Cockpit.side.twinks:GetScript("OnClick")(CP.Cockpit.side.twinks)
assert(ui.tab=="twinks" and CP.Cockpit.side.twinks.lit)
local companion=ui.companion~=false
CP.Cockpit.side.lever:GetScript("OnClick")(CP.Cockpit.side.lever)
assert((ui.companion~=false)~=companion,"The lever switches the companion")
CP.Cockpit.side.lever:GetScript("OnClick")(CP.Cockpit.side.lever)

-- The note offers the old window; the answer holds for the other characters as well.
local hint=named("CraftPilotProCockpitHint")
assert(hint and hint:IsShown())
hint.old:GetScript("OnClick")(hint.old)
assert(ui.layout=="wow" and ui.cockpitHint==false and not case:IsShown() and not CP.glass)
if CP.account then assert(CP.account.window=="wow") end
assert(named("CraftPilotProAreaTab1"):IsShown(),"The old window has its tabs")
for _,b in ipairs(CP.actionButtons) do assert(rawget(b,"craftFace")==nil,"No button keeps the look of the glass") end
-- and through all three in the settings
local function card() for _,c in ipairs(CP:SettingsCards()) do if (c.title or ""):find("Fensteraufbau",1,true) then return c end end end
card().action();assert(ui.layout=="classic" and named("CraftPilotProSidebar"):IsShown())
card().action();assert(ui.layout=="cockpit" and case:IsShown() and not hint:IsShown())

-- Small windows: the one opened last comes to the front, frame and cross follow the look.
do
  local border,front={},0
  local f=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
  f.SetBackdropBorderColor=function(_,red,green,blue) border={red,green,blue} end
  f.Raise=function() front=front+1 end
  f.HookScript=function(_,event,call) if event=="OnShow" then f.opened=call end end
  CP:StyleWindow(f,.88,.69,.31,1)
  assert(border[1]<border[3],"The frame takes the line of the glass")
  assert(front==1,"A new window lies on top");f.opened();assert(front==2,"An opened window lies on top")
  local seen={}
  local x=CreateFrame("Button",nil,f)
  x.GetNormalTexture=function() return {SetAlpha=function(_,alpha) seen[#seen+1]=alpha end} end
  assert(CP:StyleClose(x)==x and seen[1]==0,"The red cross makes way for a key")
  CP.Cockpit.Dress(false);assert(border[1]==.88 and seen[#seen]==1,"The old look comes back")
  CP.Cockpit.Dress(true);assert(border[1]<border[3] and seen[#seen]==0)
end

-- Every small window can be built while the glass is on, not only change into it.
do
  local kept={}
  for _,name in ipairs({"budgetWindow","shareWindow","personalShoppingWindow","diagnosticWindow","skillLogWindow","routeChooser","RoundPanel","BuybackHelper","releaseLinkFrame","companion","projectDialog","costWindow"}) do
    kept[name]=rawget(CP,name) or false;CP[name]=nil
  end
  local function built(name)
    local f=CP[name];assert(f,name.." is missing")
    if type(f.Hide)=="function" then f:Hide() end
  end
  assert(CP.glass)
  -- the frames of the test answer every call, the game does not
  local paintFace=CP.Cockpit.PaintFace
  CP.Cockpit.PaintFace=function(b) assert(rawget(b,"craftSetColor"),"A button needs its shape before its colour");return paintFace(b) end
  CP:OpenBudgetWindow();built("budgetWindow")
  assert(CP.budgetWindow.apply.craftFace=="open","The main button is filled")
  CP:OpenShareWindow("engineering","export");built("shareWindow")
  CP:OpenPersonalShopping();built("personalShoppingWindow")
  CP:OpenDiagnosticReport();built("diagnosticWindow")
  CP:OpenRouteAlternatives("engineering",50,55);built("routeChooser")
  CP:OpenCopyLink("Discord","https://example.org");built("releaseLinkFrame")
  CP.costWindow=CP:CreateCostDashboard();built("costWindow")
  CP.Cockpit.PaintFace=paintFace
  for name,f in pairs(kept) do CP[name]=f or nil end
end

-- Surfaces: grey becomes dark blue, a hue stays.
local r,g,b=CP.Cockpit.Tone(.12,.14,.17);assert(r<g and g<b and b<.17)
r,g,b=CP.Cockpit.Tone(.4,.1,.1);assert(r>g and r<.4)

ui.layout,ui.tab,ui.area,ui.cockpitHint,ui.width,ui.height=saved.layout,saved.tab,saved.area,saved.hint,saved.width,saved.height
if CP.account then CP.account.window=saved.window end
CP:Render()
if not saved.shown then CP.frame:Hide() end
print("PASS: cockpit keys, instruments, one-time note, account-wide choice and all three windows")
