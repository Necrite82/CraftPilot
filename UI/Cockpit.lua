-- The window as an instrument: a case with a screen, a key for every area below the glass, and your professions
-- beside it. Same make as the cockpits of GearPilot, HunterPilot and DPS-Pilot. UI.lua switches it on and draws the
-- pages on the screen; Presentation.lua paints buttons and surfaces with the tones from here.
local _,CP=...
local L=CP.L

local MEDIA="Interface\\AddOns\\CraftPilotPro\\Media\\"
local WHITE="Interface\\Buttons\\WHITE8X8"
local HEAD=MEDIA.."Fonts\\Head.ttf"
local C={
  case={.098,.106,.122},edge={.215,.232,.258},pit={.018,.02,.025},key={.165,.178,.2},keyTop={.235,.252,.28},mark={.76,.8,.84},
  glass={.012,.024,.036},line={.11,.22,.27},text={.91,.95,.97},soft={.69,.77,.82},gold={1,.76,.32},ink={.01,.05,.07},
  cyan={.32,.84,1},green={.38,.94,.52},amber={1,.73,.22},red={1,.38,.32},off={.13,.17,.2},
}
-- Distances from the edge of the window to the screen. LIFT: the pages start above the glass, because the row with
-- profession and skill, which they leave room for, stands on the case here.
local Cockpit={C=C,LEFT=20,TOP=54,RIGHT=150,BOTTOM=70,LIFT=52,WIDTH=980,HEIGHT=700}
CP.Cockpit=Cockpit
local case,side

-- Lettering -------------------------------------------------------------------------------------------------------
-- The face has no Cyrillic, Chinese or Korean letters.
local plainFace=({ruRU=1,koKR=1,zhCN=1,zhTW=1})[type(GetLocale)=="function" and GetLocale() or ""]~=nil

-- Text is only sharp on whole pixels of the monitor, and a unit of the interface is rarely one pixel.
function CP:Pixel(value)
  local tall=type(GetPhysicalScreenSize)=="function" and select(2,GetPhysicalScreenSize())
  local scale=UIParent and type(UIParent.GetEffectiveScale)=="function" and UIParent:GetEffectiveScale()
  local unit=type(tall)=="number" and type(scale)=="number" and tall>0 and scale>0 and tall*scale/768 or 1
  return math.floor(value*unit+.5)/unit
end

-- Every text of the addon hangs on a font of its own, so the lettering changes everywhere at once.
local fonts,fontList={},{}
local function dress(entry)
  local font,base=entry.font,_G[entry.base]
  if base then font:CopyFontObject(base) end
  if CP.glass then
    font:SetShadowOffset(0,0);font:SetShadowColor(0,0,0,0)
    local size=base and select(2,base:GetFont())
    if not plainFace and type(size)=="number" and size>0 then
      -- a file the game cannot load yet would leave the text invisible
      if font:SetFont(HEAD,CP:Pixel(math.max(13,size+2)),"")==false then font:CopyFontObject(base) end
    end
    local c=entry.base:find("Normal") and C.gold or entry.base:find("Disable") and C.soft or C.text
    font:SetTextColor(c[1],c[2],c[3])
  end
  if entry.color then font:SetTextColor(entry.color[1],entry.color[2],entry.color[3]) end
end
-- base: one of the game's font names; the answer is a name as well, for CreateFontString and SetFontObject.
function CP:Font(base,tone)
  if type(CreateFont)~="function" then return base end
  local id=base..(tone or "")
  if fonts[id] then return fonts[id] end
  local name="CraftPilotPro"..id
  local font=CreateFont(name)
  if not font or type(font.CopyFontObject)~="function" then return base end
  local entry={font=font,base=base,color=tone and C[tone]}
  fontList[#fontList+1]=entry
  dress(entry)
  fonts[id]=name
  return name
end

-- The game reads a font file when a text first asks for it, and a text written in that moment stays empty. So the
-- file is asked for early, in every size in use, by a line nobody sees.
do
  local warm=CreateFrame("Frame",nil,UIParent)
  warm:SetSize(1,1);warm:SetPoint("BOTTOMRIGHT",UIParent,"BOTTOMLEFT",-200,0)
  local lines={}
  local function ask()
    for _,size in ipairs({12,13,14,15,17,18,22,30}) do
      local line=lines[size] or warm:CreateFontString(nil,"OVERLAY")
      lines[size]=line
      if line:SetFont(HEAD,CP:Pixel(size),"") then line:SetPoint("CENTER");line:SetText("CraftPilot") end
    end
    -- the scale of the interface, and with it the sizes, is only settled at login
    for _,entry in ipairs(fontList) do dress(entry) end
  end
  ask()
  pcall(warm.RegisterEvent,warm,"PLAYER_LOGIN")
  warm:SetScript("OnEvent",ask)
end

-- Tones on the screen ---------------------------------------------------------------------------------------------
-- A grey or brown surface becomes blue glass of the same depth; a coloured one keeps its hue and only gets darker.
function Cockpit.Tone(r,g,b)
  local high,low=math.max(r,g,b),math.min(r,g,b)
  if high-low<.12 then
    local depth=(high+low)/2
    return depth*.17,depth*.53,depth*.82
  end
  return r*.5,g*.5,b*.5
end

-- Buttons on the screen: "plain" outlined, "quiet" only its word, "on" chosen, "open" the main one.
local FLAT={bgFile=WHITE,edgeFile=WHITE,edgeSize=1}
local FACES={
  plain={fill=.07,line="line",label="cyan"},quiet={fill=0,label="soft"},
  on={fill=.2,line="cyan",label="text"},open={fill=1,line="cyan",label="ink"},
}
local function usable(b)
  local answer
  if type(b.IsEnabled)=="function" then answer=b:IsEnabled() end
  return answer~=false
end
function Cockpit.PaintFace(b)
  local face,enabled=FACES[b.craftFace],usable(b)
  local fill=enabled and face.fill or math.min(face.fill,.04)
  if enabled and rawget(b,"craftHover") and fill<1 then fill=fill+.1 end
  b.craftSetColor(b,C.cyan[1],C.cyan[2],C.cyan[3],fill)
  local line=C[enabled and face.line or "line"]
  b.craftSetBorder(b,line[1],line[2],line[3],face.line and 1 or 0)
end
function Cockpit.Face(b,name)
  if not rawget(b,"craftFace") then b:SetBackdrop(FLAT) end
  b.craftFace=name
  local tone=FACES[name].label
  b:SetNormalFontObject(CP:Font("GameFontNormalSmall",tone))
  b:SetHighlightFontObject(CP:Font("GameFontNormalSmall",name=="open" and "ink" or "text"))
  b:SetDisabledFontObject(CP:Font("GameFontDisableSmall"))
  local label=b:GetFontString()
  if label then
    local c=C[usable(b) and tone or "soft"]
    label:SetTextColor(c[1],c[2],c[3])
    if type(label.SetShadowOffset)=="function" then label:SetShadowOffset(0,0) end
  end
  Cockpit.PaintFace(b)
end

-- Input fields: the game's grey frame makes way for a line around dark glass.
local fields={}
local function dressField(box)
  local glass=CP.glass and true or false
  for _,part in ipairs({"Left","Middle","Right"}) do
    if type(box[part])=="table" and type(box[part].SetShown)=="function" then box[part]:SetShown(not glass) end
  end
  if glass and not rawget(box,"craftGlass") then
    local f=CreateFrame("Frame",nil,box,"BackdropTemplate")
    f:SetPoint("TOPLEFT",box,"TOPLEFT",-6,-1);f:SetPoint("BOTTOMRIGHT",box,"BOTTOMRIGHT",1,1)
    if type(box.GetFrameLevel)=="function" and (box:GetFrameLevel() or 0)>0 then f:SetFrameLevel(math.max(0,box:GetFrameLevel()-1)) end
    f:SetBackdrop(FLAT)
    f:SetBackdropColor(C.pit[1],C.pit[2],C.pit[3],1);f:SetBackdropBorderColor(C.line[1]*1.6,C.line[2]*1.6,C.line[3]*1.6,1)
    box.craftGlass=f
  end
  if rawget(box,"craftGlass") then box.craftGlass:SetShown(glass) end
  box:SetFontObject(glass and CP:Font("GameFontHighlightSmall") or "ChatFontNormal")
end
function CP:StyleField(box)
  fields[#fields+1]=box
  if self.glass then dressField(box) end
  return box
end

-- Small windows beside the main one: their frame takes the line of the glass, their red cross the look of a key.
-- They share one layer, so the one opened last has to come to the front, or their texts run into each other.
local windows,crosses={},{}
local function dressWindow(entry)
  local f,c=entry.frame,entry.border
  if rawget(f,"craftRound") then
    -- a surface with round corners has no line of its own and would melt into the window behind it
    if CP.glass and not entry.rim then
      entry.rim=CreateFrame("Frame",nil,f,"BackdropTemplate")
      entry.rim:SetAllPoints(f);entry.rim:SetBackdrop({edgeFile=WHITE,edgeSize=1})
      entry.rim:SetBackdropBorderColor(C.line[1]*1.6,C.line[2]*1.6,C.line[3]*1.6,1)
    end
    if entry.rim then entry.rim:SetShown(CP.glass and true or false) end
    return
  end
  if CP.glass then c={C.line[1]*1.6,C.line[2]*1.6,C.line[3]*1.6,1} end
  f:SetBackdropBorderColor(c[1],c[2],c[3],c[4])
end
function CP:StyleWindow(f,r,g,b,a)
  local entry={frame=f,border={r,g,b,a or 1}}
  windows[#windows+1]=entry
  dressWindow(entry)
  if type(f.SetToplevel)=="function" then f:SetToplevel(true) end
  if type(f.Raise)=="function" then
    -- a new frame is already shown, so the first time there is no OnShow
    f:Raise()
    if type(f.HookScript)=="function" then f:HookScript("OnShow",function() f:Raise() end) end
  end
end
local CROSS_PARTS={"GetNormalTexture","GetPushedTexture","GetHighlightTexture","GetDisabledTexture"}
local function dressCross(entry)
  local b,glass=entry.button,CP.glass and true or false
  for _,name in ipairs(CROSS_PARTS) do
    local part=type(b[name])=="function" and b[name](b)
    if type(part)=="table" and type(part.SetAlpha)=="function" then part:SetAlpha(glass and 0 or 1) end
  end
  if glass and not entry.key then
    local key=CreateFrame("Frame",nil,b,"BackdropTemplate")
    key:SetSize(20,20);key:SetPoint("CENTER",b,"CENTER",entry.shift,entry.shift)
    key:SetBackdrop(FLAT)
    key:SetBackdropColor(C.cyan[1],C.cyan[2],C.cyan[3],.07);key:SetBackdropBorderColor(C.line[1],C.line[2],C.line[3],1)
    local sign=key:CreateFontString(nil,"OVERLAY",CP:Font("GameFontNormalSmall","cyan"))
    sign:SetPoint("CENTER",key,"CENTER",0,1);sign:SetText("x")
    local light=b:CreateTexture(nil,"HIGHLIGHT")
    light:SetTexture(WHITE);light:SetVertexColor(C.cyan[1],C.cyan[2],C.cyan[3],.15)
    light:SetPoint("TOPLEFT",key,"TOPLEFT");light:SetPoint("BOTTOMRIGHT",key,"BOTTOMRIGHT")
    entry.key,entry.light=key,light
  end
  if entry.key then entry.key:SetShown(glass);entry.light:SetShown(glass) end
end
-- shift: moves the key inwards where the cross hangs over the corner of its window
function CP:StyleClose(b,shift)
  local entry={button=b,shift=shift or 0}
  crosses[#crosses+1]=entry
  if self.glass then dressCross(entry) end
  return b
end

-- Everything that already exists changes its clothes; what is made later asks CP.glass itself.
function Cockpit.Dress(on)
  on=on and true or false
  if (CP.glass or false)==on then return end
  CP.glass=on
  for _,entry in ipairs(fontList) do dress(entry) end
  for _,box in ipairs(fields) do dressField(box) end
  for _,entry in ipairs(windows) do dressWindow(entry) end
  for _,entry in ipairs(crosses) do dressCross(entry) end
  for _,b in ipairs(CP.actionButtons) do
    if on then
      Cockpit.Face(b,rawget(b,"craftPrimary") and "open" or "plain")
    elseif rawget(b,"craftFace") then
      b.craftFace=nil
      b:SetBackdrop(CP.ROUND_BACKDROP)
      b:SetNormalFontObject(CP:Font("GameFontNormalSmall"));b:SetHighlightFontObject(CP:Font("GameFontHighlightSmall"))
      b:SetDisabledFontObject(CP:Font("GameFontDisableSmall"))
      local label=b:GetFontString()
      if label then label:SetTextColor(1,.82,0) end
      b:SetBackdropColor(.114,.133,.165,1)
      if rawget(b,"craftPrimary") then CP:StylePrimaryButton(b) end
    end
  end
  for _,f in ipairs(CP.roundFrames) do
    local c=rawget(f,"craftBase")
    if c then f:SetBackdropColor(c[1],c[2],c[3],c[4]) end
  end
end

-- Parts of the case -----------------------------------------------------------------------------------------------
-- Lua only knows the upper case of plain letters
local BIG={["ä"]="Ä",["ö"]="Ö",["ü"]="Ü",["á"]="Á",["é"]="É",["í"]="Í",["ó"]="Ó",["ú"]="Ú",["ñ"]="Ñ"}
local function upper(words)
  words=tostring(words):gsub("[a-z]+",string.upper)
  for small,big in pairs(BIG) do words=words:gsub(small,big) end
  return words
end
local function paint(texture,color,alpha) texture:SetVertexColor(color[1],color[2],color[3],alpha or 1) end
local function rect(parent,layer,color,alpha)
  local t=parent:CreateTexture(nil,layer)
  t:SetTexture(WHITE);paint(t,color,alpha)
  return t
end
local function image(parent,layer,file,color)
  local t=parent:CreateTexture(nil,layer)
  t:SetTexture(MEDIA..file)
  if color then paint(t,color) end
  return t
end
local function letters(parent,size,color,words)
  local label=parent:CreateFontString(nil,"OVERLAY")
  size=CP:Pixel(size)
  if plainFace or label:SetFont(HEAD,size,"")==false then label:SetFont(STANDARD_TEXT_FONT,size,"") end
  label:SetTextColor(color[1],color[2],color[3])
  label:SetText(words and upper(words) or "")
  return label
end

-- A filled box with round corners: four quarter circles and three bars between them.
local function plate(parent,level,radius,color,left,top,right,bottom)
  local function part(file)
    local t=parent:CreateTexture(nil,"BACKGROUND",nil,level)
    t:SetTexture(file);paint(t,color)
    return t
  end
  for _,corner in ipairs({{"TOPLEFT",0,0,left,top},{"TOPRIGHT",.5,0,right,top},{"BOTTOMLEFT",0,.5,left,bottom},{"BOTTOMRIGHT",.5,.5,right,bottom}}) do
    local t=part(MEDIA.."dot")
    t:SetSize(radius,radius)
    t:SetPoint(corner[1],parent,corner[1],corner[4],corner[5])
    t:SetTexCoord(corner[2],corner[2]+.5,corner[3],corner[3]+.5)
  end
  local middle,west,east=part(WHITE),part(WHITE),part(WHITE)
  middle:SetPoint("TOPLEFT",parent,"TOPLEFT",left+radius,top)
  middle:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",right-radius,bottom)
  west:SetPoint("TOPLEFT",parent,"TOPLEFT",left,top-radius)
  west:SetPoint("BOTTOMRIGHT",parent,"BOTTOMLEFT",left+radius,bottom+radius)
  east:SetPoint("TOPRIGHT",parent,"TOPRIGHT",right,top-radius)
  east:SetPoint("BOTTOMLEFT",parent,"BOTTOMRIGHT",right-radius,bottom+radius)
end

local function tip(owner,title,lines)
  owner:HookScript("OnEnter",function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText(type(title)=="function" and title() or title)
    for _,line in ipairs(type(lines)=="function" and lines() or lines or {}) do GameTooltip:AddLine(line,1,1,1,true) end
    GameTooltip:Show()
  end)
  owner:HookScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
end

-- A key on the case, with a strip of light along its top.
local function key(parent,words,width,onClick)
  local b=CreateFrame("Button",nil,parent)
  b:SetSize(width,30)
  plate(b,-2,6,C.pit,-2,2,2,-3)
  plate(b,0,5,C.key,0,0,0,0)
  local top=rect(b,"BORDER",C.keyTop,.55)
  top:SetPoint("TOPLEFT",b,"TOPLEFT",4,-2);top:SetPoint("TOPRIGHT",b,"TOPRIGHT",-4,-2);top:SetHeight(11)
  b.words=letters(b,14,C.mark,words)
  b.words:SetPoint("CENTER",b,"CENTER",0,0)
  b.light=rect(b,"OVERLAY",C.green)
  b.light:SetPoint("TOPLEFT",b,"TOPLEFT",10,-3);b.light:SetPoint("TOPRIGHT",b,"TOPRIGHT",-10,-3);b.light:SetHeight(2)
  local function rest()
    local tone=b.lit and C.text or C.mark
    b.words:SetTextColor(tone[1],tone[2],tone[3])
  end
  b:SetScript("OnMouseDown",function() b.words:SetPoint("CENTER",b,"CENTER",0,-1) end)
  b:SetScript("OnMouseUp",function() b.words:SetPoint("CENTER",b,"CENTER",0,0) end)
  b:SetScript("OnEnter",function() b.words:SetTextColor(C.cyan[1],C.cyan[2],C.cyan[3]) end)
  b:SetScript("OnLeave",rest)
  b:SetScript("OnClick",onClick)
  function b:Name(text) self.words:SetText(upper(text)) end
  function b:Lit(on) self.lit=on and true or false;self.light:SetShown(self.lit);rest() end
  b:Lit(false)
  return b
end

-- A round push button at the top of the case.
local function knob(right,onClick)
  local b=CreateFrame("Button",nil,case)
  b:SetSize(28,28)
  b:SetPoint("TOPRIGHT",case,"TOPRIGHT",right,-13)
  local pit=image(b,"BACKGROUND","dot",C.pit)
  pit:SetPoint("TOPLEFT",b,"TOPLEFT",-2,2);pit:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",2,-2)
  image(b,"BORDER","dot",C.key):SetAllPoints(b)
  b:SetScript("OnClick",onClick)
  return b
end

local function groove(y)
  for i,color in ipairs({C.pit,C.edge}) do
    local line=rect(side,"ARTWORK",color)
    line:SetPoint("TOPLEFT",side,"TOPLEFT",8,y-i+1);line:SetPoint("TOPRIGHT",side,"TOPRIGHT",-8,y-i+1)
    line:SetHeight(1)
  end
end
local function caption(words,y)
  letters(side,13,C.mark,words):SetPoint("TOP",side,"TOP",0,y)
end

-- The skill as a dial from 0 to 300: lit up to your skill, amber where the training ends.
local MARKS,MAX=30,300
local function dial(y)
  local d=CreateFrame("Frame",nil,side)
  d:SetSize(104,96)
  d:SetPoint("TOP",side,"TOP",0,y)
  d.dots={}
  for i=0,MARKS do
    local angle=math.rad(225-i*270/MARKS)
    local dot=image(d,"ARTWORK","dot",C.off)
    local size=i%5==0 and 7 or 5
    dot:SetSize(size,size)
    dot:SetPoint("CENTER",d,"CENTER",math.cos(angle)*46,math.sin(angle)*46-6)
    d.dots[i]=dot
  end
  d.figure=letters(d,30,C.text,"")
  d.figure:SetPoint("CENTER",d,"CENTER",0,-2)
  d.limit=letters(d,13,C.soft,"")
  d.limit:SetPoint("CENTER",d,"CENTER",0,-26)
  return d
end

-- One of your professions: its picture and skill, framed amber when the next rank is due.
local function profession(i)
  local b=side.places[i]
  if b then return b end
  b=CreateFrame("Button",nil,side)
  b:SetSize(28,28)
  b:SetPoint("TOPLEFT",side,"TOPLEFT",12+((i-1)%3)*38,-218-math.floor((i-1)/3)*48)
  b.rim=rect(b,"BACKGROUND",C.edge)
  b.rim:SetPoint("TOPLEFT",b,"TOPLEFT",-2,2);b.rim:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",2,-2)
  b.icon=b:CreateTexture(nil,"ARTWORK")
  b.icon:SetAllPoints(b);b.icon:SetTexCoord(.08,.92,.08,.92)
  local glow=rect(b,"HIGHLIGHT",C.cyan,.25);glow:SetAllPoints(b)
  b.figure=letters(b,13,C.soft,"")
  b.figure:SetPoint("TOP",b,"BOTTOM",0,-3)
  b:SetScript("OnClick",function() side.pick(b.state.key) end)
  tip(b,function() return b.state.name end,function()
    local lines={b.state.skill and (b.state.skill.." / "..b.state.cap) or L("nicht eingelesen")}
    if b.state.due then lines[#lines+1]="|cffffc24a"..L("Ausbildungsgrenze erreicht: nächsten Rang beim Lehrer lernen.").."|r" end
    lines[#lines+1]="|cff52d6ff"..L("Klick: diesen Beruf anzeigen").."|r"
    return lines
  end)
  side.places[i]=b
  return b
end

local function gauges(actions)
  side=CreateFrame("Frame",nil,case)
  side:SetPoint("TOPRIGHT",case,"TOPRIGHT",-12,-58)
  side:SetSize(Cockpit.RIGHT-22,560)
  side.pick,side.places=actions.pick,{}
  Cockpit.side=side
  caption(L("Beruf"),0)
  groove(-52)
  caption(L("Skill"),-62)
  side.dial=dial(-80)
  groove(-186)
  caption(L("Deine Berufe"),-194)
  groove(-366)
  side.twinks=key(side,L("Twinks"),Cockpit.RIGHT-28,actions.twinks)
  side.twinks:SetPoint("TOP",side,"TOP",0,-380)
  groove(-424)
  caption(L("Begleitfenster"),-434)
  local lever=CreateFrame("Button",nil,side)
  lever:SetSize(44,44)
  lever:SetPoint("TOP",side,"TOP",0,-452)
  lever.art=image(lever,"ARTWORK","lever");lever.art:SetAllPoints(lever)
  lever:SetScript("OnClick",actions.companion)
  tip(lever,L("Begleitfenster am Berufsfenster"),{L("Empfehlung, verbleibende Herstellungen, Sitzungsbilanz und Cooldowns direkt neben dem Berufsfenster.")})
  side.lever=lever
end

-- areas: the keys below the glass. actions: open(area), settings(), help(), close(), pick(profession), twinks(),
-- companion(), move(), drop()
function Cockpit.Build(frame,areas,actions)
  if case then return case end
  case=CreateFrame("Frame","CraftPilotProCockpit",frame)
  case:SetAllPoints(frame)
  local level=type(frame.GetFrameLevel)=="function" and frame:GetFrameLevel()
  case:SetFrameLevel(type(level)=="number" and level or 0)
  case:EnableMouse(true);case:RegisterForDrag("LeftButton")
  case:SetScript("OnDragStart",actions.move);case:SetScript("OnDragStop",actions.drop)
  Cockpit.frame=case
  plate(case,-8,20,C.pit,-2,2,2,-2)
  plate(case,-7,19,C.edge,0,0,0,0)
  plate(case,-6,18,C.case,1,-2,-1,1)
  for _,corner in ipairs({{"TOPLEFT",9,-9},{"TOPRIGHT",-9,-9},{"BOTTOMLEFT",9,9}}) do
    local screw=image(case,"BORDER","screw")
    screw:SetSize(11,11);screw:SetPoint(corner[1],case,corner[1],corner[2],corner[3])
  end
  local logo=image(case,"ARTWORK","CraftPilot")
  logo:SetSize(30,30);logo:SetPoint("TOPLEFT",case,"TOPLEFT",28,-12)
  letters(case,22,C.text,"CraftPilot"):SetPoint("TOPLEFT",case,"TOPLEFT",66,-9)
  letters(case,12,C.mark,L("Berufsbegleiter")):SetPoint("TOPLEFT",case,"TOPLEFT",67,-33)

  local off=knob(-26,actions.close)
  local sign=image(off,"ARTWORK","power",C.mark)
  sign:SetPoint("TOPLEFT",off,"TOPLEFT",6,-6);sign:SetPoint("BOTTOMRIGHT",off,"BOTTOMRIGHT",-6,6)
  off:SetScript("OnEnter",function() paint(sign,C.red) end)
  off:SetScript("OnLeave",function() paint(sign,C.mark) end)
  case.off=off
  case.help=knob(-64,actions.help)
  case.help.sign=letters(case.help,17,C.mark,"?")
  case.help.sign:SetPoint("CENTER",case.help,"CENTER",0,0)
  tip(case.help,L("Hilfe"))

  -- the screen; the streak of light stays behind the lettering
  local right,bottom=-Cockpit.RIGHT,Cockpit.BOTTOM
  plate(case,-5,9,C.pit,16,-50,right+4,bottom-4)
  plate(case,-4,6,C.glass,20,-54,right,bottom)
  local shine=image(case,"BORDER","glass")
  shine:SetPoint("TOPLEFT",case,"TOPLEFT",20,-54);shine:SetPoint("BOTTOMRIGHT",case,"BOTTOMRIGHT",right,bottom)

  case.keys={}
  for i,area in ipairs(areas) do
    case.keys[i]=key(case,area.label,100,function() actions.open(area.key) end)
    case.keys[i].area=area.key
  end
  case.settings=key(case,L("Einstellungen"),Cockpit.RIGHT-28,actions.settings)
  case.settings:SetPoint("BOTTOMRIGHT",case,"BOTTOMRIGHT",-16,25)
  gauges(actions)
  return case
end

function Cockpit.Show(on) if case then case:SetShown(on and true or false) end end

-- The window itself starts on a whole pixel as well.
function Cockpit.Settle(frame)
  local left,top=frame:GetLeft(),frame:GetTop()
  if type(left)~="number" or type(top)~="number" then return end
  local x,y=CP:Pixel(left),CP:Pixel(top)
  if math.abs(x-left)<.01 and math.abs(y-top)<.01 then return end
  frame:ClearAllPoints();frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x,y)
end

-- state: width, area, tab, basket, skill, cap, view, companion, professions = { {key, name, icon, skill, cap, due} }
function Cockpit.Update(state)
  if not case then return end
  local width=(state.width-Cockpit.LEFT-Cockpit.RIGHT+8)/#case.keys
  for i,b in ipairs(case.keys) do
    b:ClearAllPoints();b:SetPoint("BOTTOMLEFT",case,"BOTTOMLEFT",CP:Pixel(20+(i-1)*width),25)
    b:SetWidth(CP:Pixel(width-8))
    b:Lit(state.tab=="area" and b.area==state.area)
    if b.area=="basket" then b:Name(state.basket) end
  end
  case.settings:Lit(state.tab=="settings")
  side.twinks:Lit(state.tab=="twinks")
  local tone=state.tab=="help" and C.cyan or C.mark
  case.help.sign:SetTextColor(tone[1],tone[2],tone[3])
  local d,skill,cap=side.dial,state.skill,state.cap or 0
  for i=0,MARKS do
    local at=i*MAX/MARKS
    paint(d.dots[i],skill and at<=skill and C.cyan or cap>0 and cap<MAX and at==math.floor(cap/10)*10 and C.amber or at<=cap and C.edge or C.off)
  end
  d.figure:SetText(skill and tostring(skill) or "–")
  d.limit:SetText(skill and "/ "..cap or "")
  for _,b in ipairs(side.places) do b:Hide() end
  for i,p in ipairs(state.professions) do
    if i>9 then break end
    local b=profession(i)
    b.state=p
    b.icon:SetTexture(p.icon)
    b.figure:SetText(p.skill and tostring(p.skill) or "–")
    paint(b.rim,p.key==state.view and C.cyan or p.due and C.amber or C.edge)
    b:Show()
  end
  if state.companion then side.lever.art:SetTexCoord(0,1,0,1) else side.lever.art:SetTexCoord(0,1,1,0) end
end

-- Once, over the screen: the window looks new, and this is the way back.
local hint
function Cockpit.Hint(on,back,stay)
  if not case or not on then
    if hint then hint:Hide() end
    return
  end
  if not hint then
    local note=CreateFrame("Frame","CraftPilotProCockpitHint",case)
    note:SetSize(440,170);note:SetPoint("CENTER",case,"CENTER",-65,20)
    note:SetFrameStrata("DIALOG");note:EnableMouse(true)
    plate(note,-3,12,C.cyan,-1,1,1,-1)
    plate(note,-1,12,C.case,0,0,0,0)
    letters(note,22,C.text,L("Das neue Cockpit")):SetPoint("TOP",note,"TOP",0,-16)
    local words=CP:DisplayLabel(note,"GameFontHighlight",24,52,392,
      L("Alles ist noch da, nur das Aussehen ist neu. Das alte Fenster findest du unter Einstellungen, Fensteraufbau."),"CENTER")
    if type(words.SetSpacing)=="function" then words:SetSpacing(4) end
    note.old=key(note,L("Altes Fenster"),170,function() note.back() end)
    note.old:SetPoint("BOTTOMLEFT",note,"BOTTOMLEFT",34,20)
    note.fine=key(note,L("Cockpit behalten"),170,function() note.stay() end)
    note.fine:SetPoint("BOTTOMRIGHT",note,"BOTTOMRIGHT",-34,20);note.fine:Lit(true)
    hint=note
  end
  hint.back,hint.stay=back,stay
  hint:Show()
end
