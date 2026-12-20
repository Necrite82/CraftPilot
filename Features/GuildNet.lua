-- 2.1: who in the guild has which profession and recipe, and when their cooldowns are ready.
--
-- Two sources. The game itself gives every guild member's professions (guild roster) and answers
-- "who knows this recipe?" (C_GuildInfo.QueryGuildMembersForRecipe), also for members without CraftPilot.
-- Members with CraftPilot add their skill, their cooldowns and, if they want, their full recipe list over
-- the hidden guild addon channel; nothing of it shows in chat. Settings > Gilde decides what is shared.
local _,CP=...
local L=CP.L
local D=CP.Data

local PREFIX="CraftPilotG"
local MAX=240                  -- bytes of one addon message
local SEND_GAP=1.2             -- seconds between two messages of ours
local QUERY_GAP=1.5            -- seconds between two recipe questions to the server
local CACHE=30*60              -- a recipe looked at on a page is asked again after this long
local SCAN_AGE=7*86400         -- the background scan asks a recipe again after a week
local NO_ANSWER=2              -- seconds without an answer: nobody in the guild knows the recipe

local function safe(fn,...)
  if type(fn)~="function" then return nil end
  local ok,a,b,c,d,e=pcall(fn,...)
  if ok then return a,b,c,d,e end
end
local function now() return type(time)=="function" and time() or 0 end

local keyBySkillLine
local function professionKey(skillLine)
  if not keyBySkillLine then
    keyBySkillLine={}
    for key,p in pairs(D.professions) do keyBySkillLine[p.id]=key end
  end
  return keyBySkillLine[skillLine]
end
CP.GuildProfessionKey=professionKey

local function shortName(name)
  if type(name)~="string" then return nil end
  local realm=safe(GetNormalizedRealmName) or safe(GetRealmName)
  local base,server=name:match("^([^%-]+)%-(.+)$")
  if base and realm and server:gsub("%s","")==realm:gsub("%s","") then return base end
  return name
end
CP.GuildShortName=shortName

-- Storage: account-wide, per guild, so every character of the account sees the same board.
function CP:GuildStore()
  local guild=safe(GetGuildInfo,"player")
  if type(guild)~="string" or guild=="" or not self.account then return nil end
  self.account.guilds=type(self.account.guilds)=="table" and self.account.guilds or {}
  local store=self.account.guilds[guild] or {members={}}
  store.members=type(store.members)=="table" and store.members or {}
  self.account.guilds[guild]=store
  return store,guild
end

function CP:GuildShare()
  local share=self.db and self.db.ui.guildShare
  return (share=="cooldowns" or share=="off") and share or "all"
end

-- Roster from the game ------------------------------------------------------------------------------------------
-- { {name, class, online, professions = { key = true }} } for every member with a crafting or gathering profession.
-- Read once every few seconds: a page asks for it for every card it draws.
local rosterCache,rosterAt
function CP:GuildRosterProfessions()
  local t=type(GetTime)=="function" and GetTime() or nil
  if rosterCache and t and rosterAt and t-rosterAt<10 then return rosterCache end
  local club=C_Club and safe(C_Club.GetGuildClubId)
  local out={}
  rosterCache,rosterAt=out,t
  if not club then return out end
  for _,member in ipairs(safe(C_Club.GetClubMembers,club) or {}) do
    local info=safe(C_Club.GetMemberInfo,club,member)
    if type(info)=="table" and info.name then
      local profs={}
      for _,id in ipairs({info.profession1ID,info.profession2ID}) do
        local key=type(id)=="number" and professionKey(id)
        if key then profs[key]=true end
      end
      local _,classFile=nil,nil
      if info.classID and C_CreatureInfo then
        local class=safe(C_CreatureInfo.GetClassInfo,info.classID)
        classFile=type(class)=="table" and class.classFile or nil
      end
      out[#out+1]={name=shortName(info.name),class=classFile,level=info.level,
        online=info.presence==1 or info.presence==2 or info.presence==4 or info.presence==5, -- 3 is offline, 4 away
        professions=profs,
        guid=info.guid}
    end
  end
  return out
end

-- Who knows a recipe, asked of the server ------------------------------------------------------------------------
-- Answers are kept per guild in the account data: { [recipeID] = {at, members = { {name, class} }} }.
local queue,pending,loose={},nil,{}
local scanTotal,scanTicks=0,0
-- Whether the server answers for a profession: true once an answer came, false after two questions in a row
-- went unanswered (Forever answers for Alchemy only at the moment). Unanswered questions are not "nobody".
local support,misses={},{}
-- when a recipe was last asked; one without an answer is not asked again before the same wait as an answer
local tried={}
-- the guild page redraws now and then while the scan runs, so its progress stays current
local function scanTick()
  scanTicks=scanTicks+1
  if scanTicks%10==0 then CP:MarkRenderStale() end
end
local function answerTable()
  local store=CP:GuildStore()
  if not store then return loose end
  store.answers=type(store.answers)=="table" and store.answers or {}
  -- 2.1.1: until then a question without an answer was kept as "nobody knows it"; those go and are asked again
  if store.answersVersion~=2 then
    for id,answer in pairs(store.answers) do
      if type(answer)~="table" or not answer.members or #answer.members==0 then store.answers[id]=nil end
    end
    store.answersVersion=2
  end
  return store.answers
end

-- the waiting questions of a profession the server does not answer for are dropped; they count as done
local function dropProfession(key)
  for i=#queue,1,-1 do
    if queue[i].key==key then table.remove(queue,i) end
  end
end

function CP:GuildSupport(key) return support[key] end

-- 2.1.2: the server finds a recipe in the guild's recipe masks only when the game data gives it a bit there
-- (SkillLineAbility.UniqueBit; the catalog marks those with guild = true). In WoW Forever that is true for the
-- older Alchemy recipes only. Recipes without one are never asked: the answer would not come.
function CP:GuildAskable(key,id)
  local catalog=self:RecipeVendorCatalog(key)
  local recipe=catalog and catalog.recipes[id]
  return recipe~=nil and recipe.guild==true and support[key]~=false
end
local askNext
-- One question at a time. A call while one is being sent only marks that another is due, so a timer that
-- fires at once (or an answer inside the call) cannot nest the calls ever deeper.
local running,again
local function nextQuery()
  if running then again=true;return end
  running=true
  repeat
    again=false
    askNext()
  until not again
  running=false
end

function askNext()
  if pending or not (C_GuildInfo and C_GuildInfo.QueryGuildMembersForRecipe) then return end
  local job,skillLine
  -- skip what cannot be asked (a loop: hundreds of skipped questions would overflow the stack)
  while #queue>0 do
    job=table.remove(queue,1)
    skillLine=D.professions[job.key] and support[job.key]~=false and D.professions[job.key].id
    if skillLine then break end
    job=nil
  end
  if not job then return end
  pending=job
  tried[job.id]=now()
  safe(C_GuildInfo.QueryGuildMembersForRecipe,skillLine,job.id)
  -- The server answers within a fraction of a second, also with "nobody" (an empty list). No answer at all
  -- means it does not answer for this profession: the recipe stays unknown and is not stored.
  if C_Timer then C_Timer.After(NO_ANSWER,function()
    if pending==job then
      pending=nil
      if support[job.key]~=true then
        misses[job.key]=(misses[job.key] or 0)+1
        if misses[job.key]>=2 then support[job.key]=false;dropProfession(job.key);CP:MarkRenderStale() end
      end
      if job.background then scanTick() else CP:MarkRenderStale() end
      nextQuery()
    end
  end) end
end

-- for /dump and diagnostics: questions waiting, the open one, answers kept
function CP:GuildQueueState()
  local n=0;for _ in pairs(answerTable()) do n=n+1 end
  return #queue,pending and pending.id,n
end

-- A recipe on screen goes to the front of the queue; the background scan waits behind it.
function CP:GuildAsk(key,id,background)
  if not IsInGuild or not safe(IsInGuild) then return end
  if not self:GuildAskable(key,id) then return end
  local known=answerTable()[id]
  local wait=background and SCAN_AGE or CACHE
  if known and now()-known.at<wait then return end
  if tried[id] and now()-tried[id]<wait then return end
  if support[key]==false then return end
  if pending and pending.id==id then return end
  for i,job in ipairs(queue) do
    if job.id==id then
      if not background and job.background then table.remove(queue,i);break end
      return
    end
  end
  local job={key=key,id=id,background=background,asked=now()}
  if background then queue[#queue+1]=job;scanTotal=scanTotal+1
  else
    local at=1
    while queue[at] and not queue[at].background do at=at+1 end
    table.insert(queue,at,job)
  end
  nextQuery()
end

-- Recipes worth knowing who has them: skill 200 and up and not from the trainer, and every specialization recipe.
function CP:GuildScanRecipes(key)
  local catalog=self:RecipeVendorCatalog(key)
  local out={}
  for id,recipe in pairs(catalog and catalog.recipes or {}) do
    if not recipe.unavailable then
      local trainer=true
      for _,source in ipairs(recipe.get or {}) do
        if source.kind~="trainer" and source.kind~="start" then trainer=false end
      end
      if recipe.guild and (recipe.spec or (recipe.learn or 0)>=200 and not trainer) then out[#out+1]=id end
    end
  end
  table.sort(out)
  return out
end

function CP:GuildScan(keys)
  for _,key in ipairs(keys) do
    for _,id in ipairs(self:GuildScanRecipes(key)) do self:GuildAsk(key,id,true) end
  end
end

-- the profession on screen is asked first among the waiting background questions
function CP:GuildScanFirst(key)
  local front,rest,background={},{},{}
  for _,job in ipairs(queue) do
    if not job.background then front[#front+1]=job
    elseif job.key==key then background[#background+1]=job
    else rest[#rest+1]=job end
  end
  for _,job in ipairs(rest) do background[#background+1]=job end
  for _,job in ipairs(background) do front[#front+1]=job end
  queue=front
end

-- done, total of the background scan in this session
function CP:GuildScanProgress()
  local left=0
  for _,job in ipairs(queue) do if job.background then left=left+1 end end
  if pending and pending.background then left=left+1 end
  if left==0 then scanTotal=0 end
  return scanTotal-left,scanTotal
end

-- "45 %" of the scan, or nil when nothing runs
function CP:GuildScanPercent()
  local done,total=self:GuildScanProgress()
  if total<=0 then return nil end
  return math.floor(done/total*100),done,total
end

-- the professions the server does (not) answer for, in that order of names
function CP:GuildSupportNames()
  local yes,no={},{}
  for _,key in ipairs(CP.EndgameProfessions or {}) do
    local name=CP.EndgameProfessionName and CP.EndgameProfessionName(key) or key
    local catalog=CP:RecipeVendorCatalog(key)
    local any=false
    for _,recipe in pairs(catalog and catalog.recipes or {}) do if recipe.guild then any=true;break end end
    if any and support[key]~=false then yes[#yes+1]=name else no[#no+1]=name end
  end
  return yes,no
end

function CP:GuildRecipeAnswer()
  local skillLine,recipeID,count=safe(GetGuildRecipeInfoPostQuery)
  if type(recipeID)~="number" then return end
  local key=type(skillLine)=="number" and professionKey(skillLine) or (pending and pending.id==recipeID and pending.key)
  if key then support[key]=true;misses[key]=0 end
  local names={}
  for i=1,count or 0 do
    local display,full,class,online=safe(GetGuildRecipeMember,i)
    names[#names+1]={name=shortName(full or display),class=class}
  end
  answerTable()[recipeID]={at=now(),members=names}
  local background=pending and pending.background
  if pending and pending.id==recipeID then pending=nil end
  if C_Timer then C_Timer.After(QUERY_GAP,nextQuery) end
  if not background or #names>0 then CP:MarkRenderStale() else scanTick() end
end

-- Everyone who can craft a recipe: CraftPilot members (with skill) and the server's answer.
function CP:GuildCrafters(key,id)
  local out,seen={},{}
  local store=self:GuildStore()
  local me=self.characterKey and self.characterKey:match("^[^%-]+")
  local present=self:GuildOnline()
  for name,m in pairs(store and store.members or {}) do
    local list=m.known and m.known[key]
    if list and list[id] and name~=me and self:StillInGuild(name) then
      seen[name]=true
      out[#out+1]={name=name,class=m.class,addon=true,skill=m.profs and m.profs[key],online=present[name]}
    end
  end
  local answer=answerTable()[id]
  local online=self:GuildOnline()
  for _,who in ipairs(answer and answer.members or {}) do
    if who.name and not seen[who.name] and who.name~=me then
      seen[who.name]=true
      out[#out+1]={name=who.name,class=who.class,online=online[who.name]}
    end
  end
  table.sort(out,function(a,b) return a.name<b.name end)
  return out,answer~=nil
end

-- name -> online, from the game's roster
local onlineCache,onlineFor
-- Former members stay in the saved data. Without a roster (not loaded yet) nobody is left out.
function CP:StillInGuild(name)
  local online=self:GuildOnline()
  return next(online)==nil or online[name]~=nil
end
function CP:GuildOnline()
  local roster=self:GuildRosterProfessions()
  if onlineFor==roster and onlineCache then return onlineCache end
  local out={}
  for _,r in ipairs(roster) do out[r.name]=r.online end
  onlineCache,onlineFor=out,roster
  return out
end

-- recipe -> profession and specialization, over every crafting profession
local recipeIndex
local function recipeInfo(id)
  if not recipeIndex then
    recipeIndex={}
    for _,key in ipairs(CP.EndgameProfessions or {}) do
      local catalog=CP:RecipeVendorCatalog(key)
      for rid,recipe in pairs(catalog and catalog.recipes or {}) do recipeIndex[rid]={key=key,recipe=recipe} end
    end
  end
  return recipeIndex[id]
end
CP.GuildRecipeInfo=recipeInfo

-- The specialization's name in the game's language, else the catalog's.
function CP:SpecName(spell,key)
  local name=C_Spell and safe(C_Spell.GetSpellName,spell)
  if not name then name=safe(GetSpellInfo,spell) end
  if type(name)=="string" and name~="" then return name end
  local catalog=key and self:Catalog(key)
  return catalog and catalog.specs and catalog.specs[spell] or ("#"..tostring(spell))
end

-- Everything known about one member: { key = {skill, estimated, spec, recipes = {id=true}, count} }.
-- Skill and specialization come from CraftPilot when the member has it; otherwise the skill is at least the
-- level of the highest recipe the server says they know, and a specialization recipe tells the specialization.
function CP:GuildMemberProfessions(name,rosterProfs)
  local store=self:GuildStore()
  local m=store and store.members[name]
  local out={}
  local function prof(key)
    out[key]=out[key] or {recipes={},count=0}
    return out[key]
  end
  for key in pairs(rosterProfs or {}) do prof(key) end
  for key,skill in pairs(m and m.profs or {}) do local p=prof(key);p.skill=skill end
  for key,spell in pairs(m and m.specs or {}) do prof(key).spec=spell end
  for key,set in pairs(m and m.known or {}) do
    local p=prof(key)
    for id in pairs(set) do if not p.recipes[id] then p.recipes[id]=true;p.count=p.count+1 end end
  end
  for id,answer in pairs(answerTable()) do
    for _,who in ipairs(answer.members or {}) do
      if who.name==name then
        local info=recipeInfo(id)
        if info then
          local p=prof(info.key)
          if not p.recipes[id] then p.recipes[id]=true;p.count=p.count+1 end
          if info.recipe.spec and not p.spec then p.spec=info.recipe.spec end
          if not p.skill then p.floor=math.max(p.floor or 0,info.recipe.learn or 0) end
        end
        break
      end
    end
  end
  for _,p in pairs(out) do
    if not p.skill and p.floor and p.floor>0 then p.skill,p.estimated=p.floor,true end
    p.floor=nil
  end
  return out
end

-- Cooldowns of guild members with CraftPilot: recipeID -> { {char, ready, left} }.
function CP:GuildCooldowns()
  local out={}
  local store=self:GuildStore()
  local t=now()
  local mine={}
  for key,c in pairs(self.account and self.account.characters or {}) do if c.name then mine[c.name]=true end end
  for name,m in pairs(store and store.members or {}) do
    if not mine[name] and self:StillInGuild(name) then
      for id,readyAt in pairs(m.cooldowns or {}) do
        out[id]=out[id] or {}
        table.insert(out[id],{char=name,ready=readyAt<=t,left=math.max(0,readyAt-t),seen=m.seen})
      end
    end
  end
  return out
end

-- Addon channel -------------------------------------------------------------------------------------------------
local outbox,sending={},false
local function flush()
  if #outbox==0 then sending=false;return end
  sending=true
  local msg=table.remove(outbox,1)
  safe(C_ChatInfo and C_ChatInfo.SendAddonMessage,PREFIX,msg,"GUILD")
  if C_Timer then C_Timer.After(SEND_GAP,flush) else sending=false end
end
local function send(msg)
  outbox[#outbox+1]=msg
  if not sending then flush() end
end

-- splits "a,b,c" lists over as many messages as needed: head .. "|" .. part .. "|" .. index .. "/" .. total
local function sendList(head,items)
  local parts,current={},""
  for _,item in ipairs(items) do
    local piece=(current=="" and "" or ",")..item
    if #head+#current+#piece+12>MAX then parts[#parts+1]=current;current=item
    else current=current..piece end
  end
  parts[#parts+1]=current
  for i,part in ipairs(parts) do send(head.."|"..i.."/"..#parts.."|"..part) end
end

local function b36(n)
  local digits,out="0123456789abcdefghijklmnopqrstuvwxyz",""
  n=math.floor(n)
  repeat local r=n%36;out=digits:sub(r+1,r+1)..out;n=math.floor(n/36) until n==0
  return out
end

local lastBroadcast,lastLists=0,0
function CP:GuildBroadcast(withLists)
  if self:GuildShare()=="off" or not safe(IsInGuild) or not self.db then return end
  local t=now()
  -- At most once a minute. What happens in between (a cooldown just used) goes out when the minute is over.
  if t-lastBroadcast<60 then
    self.broadcastLists=self.broadcastLists or withLists
    if not self.broadcastWaiting and C_Timer and type(C_Timer.After)=="function" then
      self.broadcastWaiting=true
      C_Timer.After(61-(t-lastBroadcast),function()
        local lists=CP.broadcastLists
        CP.broadcastWaiting,CP.broadcastLists=nil,nil
        CP:GuildBroadcast(lists)
      end)
    end
    return
  end
  lastBroadcast=t
  local entry=self.CurrentCharacter and self:CurrentCharacter()
  local _,class=safe(UnitClass,"player")
  local profs={}
  for key,p in pairs(entry and entry.professions or {}) do
    if D.professions[key] then
      local spec=""
      for _,s in ipairs(self.Specializations and self:Specializations(key) or {}) do if s.known then spec=":"..s.spec end end
      profs[#profs+1]=key..":"..(p.skill or 0)..spec
    end
  end
  table.sort(profs)
  send(table.concat({"H",tostring(self.version or ""),class or "",tostring(safe(UnitLevel,"player") or 0),table.concat(profs,",")},"|"))
  local cds={}
  for id,cd in pairs(entry and entry.cooldowns or {}) do cds[#cds+1]=id..":"..math.floor(cd.readyAt or 0) end
  table.sort(cds)
  if #cds>0 then sendList("C",cds) end
  if self:GuildShare()=="all" and (withLists or t-lastLists>3600) then
    lastLists=t
    for key,recipes in pairs(self.db.recipes or {}) do
      if D.professions[key] and self:OwnsProfession(key) then
        local ids={}
        for id,native in pairs(recipes) do if native.learned then ids[#ids+1]=b36(id) end end
        table.sort(ids)
        if #ids>0 then sendList("R|"..key,ids) end
      end
    end
  end
end

local function member(sender)
  local store=CP:GuildStore()
  if not store then return nil end
  local name=shortName(sender)
  local m=store.members[name] or {}
  store.members[name]=m
  m.seen=now()
  return m
end

-- incoming lists come in parts; a list is replaced once its last part arrived
local partial={}
local function receiveList(sender,kind,index,total,payload)
  local id=sender.."|"..kind
  local slot=partial[id]
  if index==1 or not slot then slot={parts={}};partial[id]=slot end
  slot.parts[index]=payload
  for i=1,total do if not slot.parts[i] then return nil end end
  partial[id]=nil
  return table.concat(slot.parts,",")
end

local lastReply=0
function CP:GuildReceive(msg,sender)
  if type(msg)~="string" or type(sender)~="string" then return end
  -- our own messages come back over the guild channel
  local me=safe(UnitName,"player")
  if me and (sender==me or sender:match("^[^%-]+")==me) then return end
  local kind=msg:sub(1,1)
  if kind=="H" then
    local _,version,class,level,profs=strsplit("|",msg)
    local m=member(sender);if not m then return end
    m.version,m.class,m.level,m.profs,m.specs=version,class~="" and class or m.class,tonumber(level),{},{}
    for entry in (profs or ""):gmatch("[^,]+") do
      local key,skill,spec=entry:match("^(%a+):(%d+):?(%d*)$")
      if key then
        m.profs[key]=tonumber(skill)
        if spec~="" then m.specs[key]=tonumber(spec) end
      end
    end
    -- someone just came online: answer once in a while, a little later, so not everyone sends at once
    local t=now()
    if t-lastReply>300 and C_Timer then
      lastReply=t
      C_Timer.After(3+math.random()*12,function() CP:GuildBroadcast(false) end)
    end
  elseif kind=="C" then
    local index,total,payload=msg:match("^C|(%d+)/(%d+)|(.*)$")
    if not index then return end
    local list=receiveList(sender,"C",tonumber(index),tonumber(total),payload)
    if not list then return end
    local m=member(sender);if not m then return end
    m.cooldowns={}
    for id,ready in list:gmatch("(%d+):(%d+)") do m.cooldowns[tonumber(id)]=tonumber(ready) end
  elseif kind=="R" then
    local key,index,total,payload=msg:match("^R|(%a+)|(%d+)/(%d+)|(.*)$")
    if not key or not D.professions[key] then return end
    local list=receiveList(sender,"R"..key,tonumber(index),tonumber(total),payload)
    if not list then return end
    local m=member(sender);if not m then return end
    m.known=type(m.known)=="table" and m.known or {}
    local set={}
    for code in list:gmatch("[%w]+") do local id=tonumber(code,36);if id then set[id]=true end end
    m.known[key]=set
  end
  self:MarkRenderStale()
end

function CP:MarkRenderStale()
  if self.renderTimer then return end
  if C_Timer then
    self.renderTimer=true
    C_Timer.After(1,function()
      CP.renderTimer=nil
      -- closed: drawn when it opens
      if CP.frame and not CP.frame:IsShown() then CP.renderStale=true elseif CP.Render then CP:Render() end
    end)
  end
end

local events=CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("GUILD_RECIPE_KNOWN_BY_MEMBERS")
events:SetScript("OnEvent",function(_,event,prefix,msg,channel,sender)
  if event=="PLAYER_LOGIN" then
    safe(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix,PREFIX)
    if C_Timer then
      C_Timer.After(20,function() CP:GuildBroadcast(true) end)
      -- the background scan starts by itself a little after login; it only asks what is older than a week
      C_Timer.After(90,function()
        if safe(IsInGuild) and not CP.guildScanned then CP.guildScanned=true;CP:GuildScan(CP.EndgameProfessions) end
      end)
    end
  elseif event=="CHAT_MSG_ADDON" then
    if prefix==PREFIX and channel=="GUILD" then CP:GuildReceive(msg,sender) end
  elseif event=="GUILD_RECIPE_KNOWN_BY_MEMBERS" then
    CP:GuildRecipeAnswer()
  end
end)

-- Page ---------------------------------------------------------------------------------------------------------
local SHARE_LABELS={all="Teilen: alles",cooldowns="Teilen: nur Cooldowns",off="Teilen: aus"}
local SHARE_NEXT={all="cooldowns",cooldowns="off",off="all"}

local function classColored(name,class)
  local c=class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c and c.colorStr then return "|c"..c.colorStr..name.."|r" end
  return name
end
CP.GuildNameColored=classColored

-- recipes of every crafting profession whose name or product matches the search
local function searchRecipes(self,query,limit)
  local out={}
  query=query:lower()
  for _,key in ipairs(CP.EndgameProfessions) do
    local catalog=self:RecipeVendorCatalog(key)
    for id,recipe in pairs(catalog and catalog.recipes or {}) do
      if not recipe.unavailable then
        local name=(recipe.name or ""):lower()
        local product=recipe.makes and self:ItemName(recipe.makes):lower() or ""
        if name:find(query,1,true) or product:find(query,1,true) then out[#out+1]={key=key,id=id,recipe=recipe} end
      end
    end
  end
  table.sort(out,function(a,b)
    if (a.recipe.quality or 0)~=(b.recipe.quality or 0) then return (a.recipe.quality or 0)>(b.recipe.quality or 0) end
    return (a.recipe.name or "")<(b.recipe.name or "")
  end)
  for i=#out,(limit or 20)+1,-1 do out[i]=nil end
  return out
end

local FILTER_ROWS={{false,"alchemy","blacksmithing","leatherworking","tailoring"},{"engineering","enchanting"}}
local SORTS={{"skillDesc","Skill hoch"},{"skillAsc","Skill niedrig"},{"name","Name"}}

local function profName(key) return CP.EndgameProfessionName and CP.EndgameProfessionName(key) or key end
local function shortProf(key) return D.professions[key] and D.professions[key].short or profName(key) end

local function skillText(p)
  if not p or not p.skill then return "|cff808080?|r" end
  if p.estimated then return "|cffa8a090"..L("ab ")..p.skill.."|r" end
  return "|cffffffff"..p.skill.."|r"
end

local function crafting(key)
  for _,k in ipairs(CP.EndgameProfessions or {}) do if k==key then return true end end
  return false
end

-- the order of a member's professions: the filtered one first, then crafting before gathering
local function orderedProfessions(info,filter)
  local keys={}
  for key in pairs(info) do keys[#keys+1]=key end
  table.sort(keys,function(a,b)
    if (a==filter)~=(b==filter) then return a==filter end
    local ca,cb=crafting(a),crafting(b)
    if ca~=cb then return ca end
    return profName(a)<profName(b)
  end)
  return keys
end

local function professionRows(self,info,filter)
  local rows={}
  for _,key in ipairs(orderedProfessions(info,filter)) do
    local p=info[key]
    local middle={}
    if p.spec then middle[#middle+1]="|cffffd200"..self:SpecName(p.spec,key).."|r" end
    if p.count>0 then middle[#middle+1]=string.format(L("%d Rezepte bekannt"),p.count) end
    rows[#rows+1]={"|cffd8c9a8"..profName(key).."|r",table.concat(middle,"  ·  "),skillText(p)}
  end
  return rows
end

local function cooldownRows(self,m)
  local rows,t={},now()
  for id,ready in pairs(m and m.cooldowns or {}) do
    local info=recipeInfo(id)
    local name=info and (info.recipe.makes and self:ItemName(info.recipe.makes) or info.recipe.name) or ("#"..id)
    rows[#rows+1]={"|cffa8a090"..L("Abklingzeit").."|r",name,ready<=t and ("|cff5fe08a"..L("bereit").."|r") or self:FormatDuration(ready-t)}
  end
  table.sort(rows,function(a,b) return a[2]<b[2] end)
  return rows
end

local function headerButtons(self)
  local share=self:GuildShare()
  local done,total=self:GuildScanProgress()
  local scan=total>0 and string.format(L("Suche %d %%"),math.floor(done/total*100)) or L("Gilde abfragen")
  return {{label=L(SHARE_LABELS[share]),action=function() CP.db.ui.guildShare=SHARE_NEXT[share];CP:GuildBroadcast(true);CP:Render() end},
    {label=scan,action=function() CP:GuildScan(CP.EndgameProfessions);CP:Render() end}}
end

-- One member's recipes as full cards: materials, tooltip and prices.
function CP:GuildMemberCards(name)
  local ui=self.db.ui
  local roster
  for _,r in ipairs(self:GuildRosterProfessions()) do if r.name==name then roster=r end end
  local info=self:GuildMemberProfessions(name,roster and roster.professions)
  local keys={}
  for _,key in ipairs(orderedProfessions(info,nil)) do
    if self:RecipeVendorCatalog(key) and (info[key].count>0 or self:GuildScanRecipes(key)[1]) then keys[#keys+1]=key end
  end
  local key=info[ui.guildMemberProf or ""] and ui.guildMemberProf or keys[1]
  local buttons={}
  for i=math.min(#keys,3),1,-1 do
    local k=keys[i]
    buttons[#buttons+1]={label=(k==key and "> " or "")..shortProf(k),action=function() CP.db.ui.guildMemberProf=k;CP.db.ui.guildMemberLimit=nil;CP:Render() end}
  end
  buttons[#buttons+1]={label=L("Zurück"),action=function() CP.db.ui.guildMember=nil;CP.db.ui.guildMemberProf=nil;CP.db.ui.guildQuery="";CP:ShowGuildSearch(true);CP:Render() end}
  local m=self:GuildStore() and self:GuildStore().members[name]
  local cards={{sectionHeader=true,title=classColored(name,(roster and roster.class) or (m and m.class)),buttons=buttons}}
  local rows=professionRows(self,info,key)
  for _,r in ipairs(cooldownRows(self,m)) do rows[#rows+1]=r end
  cards[#cards+1]={title=L("Berufe"),infoRows=rows,
    footer=m and ("CraftPilot "..(m.version or "")) or L("ohne CraftPilot: bekannt sind die Rezepte ab Skill 200, die man nicht beim Lehrer lernt, sobald die Gilde abgefragt ist"),
    icon="Interface\\Icons\\INV_Misc_GroupLooking",showMarket=false}
  if not key then return cards end
  if not m then self:GuildScan({key});self:GuildScanFirst(key) end
  local catalog=self:RecipeVendorCatalog(key)
  local query=(ui.guildQuery or ""):lower()
  local list={}
  for id in pairs(info[key] and info[key].recipes or {}) do
    local recipe=catalog and catalog.recipes[id]
    if recipe then
      local label=(recipe.makes and self:ItemName(recipe.makes) or recipe.name or ""):lower()
      if query=="" or label:find(query,1,true) or (recipe.name or ""):lower():find(query,1,true) then list[#list+1]={id=id,recipe=recipe} end
    end
  end
  table.sort(list,function(a,b)
    if (a.recipe.quality or 0)~=(b.recipe.quality or 0) then return (a.recipe.quality or 0)>(b.recipe.quality or 0) end
    if (a.recipe.learn or 0)~=(b.recipe.learn or 0) then return (a.recipe.learn or 0)>(b.recipe.learn or 0) end
    return (a.recipe.name or "")<(b.recipe.name or "")
  end)
  local limit=ui.guildMemberLimit or 25
  cards[#cards+1]={sectionHeader=true,title=string.format(L("%s · %d Rezepte"),profName(key),#list)}
  for i,row in ipairs(list) do
    if i>limit then
      cards[#cards+1]={title=string.format(L("%d weitere Rezepte"),#list-limit),buttons={{label=L("Mehr anzeigen"),action=function()
        CP.db.ui.guildMemberLimit=limit+25;CP:Render() end}},color="blue",showMarket=false}
      break
    end
    cards[#cards+1]=self.EndgameRecipeCard(self,key,row.id,row.recipe,nil,nil,{crafters=false})
  end
  if #list==0 then
    cards[#cards+1]={title=L("Noch keine Rezepte bekannt"),detail=L("Die Gilde wird gerade abgefragt. Die Liste füllt sich nach und nach."),color="blue",showMarket=false}
  end
  return cards
end

function CP:GuildCards()
  local cards={}
  local ui=self.db.ui
  cards[#cards+1]={sectionHeader=true,title=L("Berufe deiner Gilde"),buttons=headerButtons(self)}
  if not safe(IsInGuild) then
    cards[#cards+1]={title=L("Du bist in keiner Gilde"),detail=L("Hier stehen die Berufe, Rezepte und Abklingzeiten deiner Gildenmitglieder."),color="blue"}
    return cards
  end
  if ui.guildMember then
    local member=self:GuildMemberCards(ui.guildMember)
    return member
  end
  local query=self.db.ui.guildQuery or ""
  if query~="" then
    local found=searchRecipes(self,query,20)
    cards[#cards+1]={sectionHeader=true,title=string.format(L("Wer kann „%s“?"),query)}
    for _,row in ipairs(found) do
      self:GuildAsk(row.key,row.id)
      local crafters,asked=self:GuildCrafters(row.key,row.id)
      local names={}
      for _,c in ipairs(crafters) do names[#names+1]=classColored(c.name,c.class)..(c.skill and (" ("..c.skill..")") or "") end
      local own=(self.db.recipes[row.key] or {})[row.id]
      if own and own.learned then table.insert(names,1,L("du")) end
      local color=(row.recipe.quality or 0)>=4 and "|cffa335ee" or (row.recipe.quality or 0)==3 and "|cff0070dd" or ""
      cards[#cards+1]={title=color..(row.recipe.makes and self:ItemName(row.recipe.makes) or row.recipe.name)..(color~="" and "|r" or ""),
        detail=#names>0 and table.concat(names,", ") or (not self:GuildAskable(row.key,row.id) and L("Unbekannt: der Server meldet dieses Rezept nicht")
          or asked and L("Niemand in deiner Gilde") or L("Frage die Gilde …")),
        footer=(CP.EndgameProfessionName and CP.EndgameProfessionName(row.key) or row.key).."  ·  "..row.recipe.name,
        tooltipItem=row.recipe.makes,icon=D.professionIcons[row.key],showMarket=false}
    end
    if #found==0 then cards[#cards+1]={title=L("Kein Rezept gefunden"),detail=L("Suche nach dem Namen des Rezepts oder des hergestellten Gegenstands."),color="blue"} end
    return cards
  end

  -- the background scan runs once a session for the professions in the guild
  if not self.guildScanned then
    self.guildScanned=true
    self:GuildScan(CP.EndgameProfessions)
  end

  if not ui.guildHelpHidden then
    local percent,done,total=self:GuildScanPercent()
    local state=percent and string.format(L("Gerade läuft die Abfrage: %d %% (%d von %d Rezepten)."),percent,done,total)
      or L("Die Abfrage ist aktuell; sie läuft wieder, wenn Antworten älter als eine Woche sind.")
    local yes,no=self:GuildSupportNames()
    if #no>0 then
      state=state.."\n"..string.format(L("Der Server beantwortet die Frage zurzeit nur für: %s. Für %s sieht CraftPilot Rezepte nur von Mitgliedern mit CraftPilot."),
        #yes>0 and table.concat(yes,", ") or L("keinen Beruf"),table.concat(no,", "))
    end
    cards[#cards+1]={title=L("So entsteht die Gildenliste"),color="blue",showMarket=false,
      detail=L("Berufe und Online-Status kommen direkt aus der Gilde. Welche Rezepte jemand kann, fragt CraftPilot den Server Rezept für Rezept, etwa alle zwei Sekunden: die Rezepte ab Skill 200, die man nicht beim Lehrer lernt, und alle Spezialisierungs-Rezepte.")
        .."\n"..L("Das läuft im Hintergrund, auch bei geschlossenem Fenster, und startet kurz nach dem Einloggen. Die erste Runde dauert etwa eine halbe Stunde, danach gelten die Antworten eine Woche. Gespeichert werden nur Namen je Rezept, für die ganze Gilde etwa 50 KB.")
        .."\n"..L("Ohne CraftPilot ist der Skill eine Untergrenze aus dem höchsten bekannten Rezept. Mitglieder mit CraftPilot schicken genauen Skill, Spezialisierung, Abklingzeiten und ihre ganze Rezeptliste.")
        .."\n|cffffd200"..state.."|r",
      buttons={{label=L("Ausblenden"),action=function() CP.db.ui.guildHelpHidden=true;CP:Render() end}}}
  end

  local filter=ui.guildFilter
  local sort=ui.guildSort or "skillDesc"
  if filter then self:GuildScanFirst(filter) end
  for row,list in ipairs(FILTER_ROWS) do
    local buttons={}
    if row==2 then
      for i=#SORTS,1,-1 do
        local mode=SORTS[i]
        buttons[#buttons+1]={label=(sort==mode[1] and "> " or "")..L(mode[2]),action=function() CP.db.ui.guildSort=mode[1];CP:Render() end}
      end
    end
    for i=#list,1,-1 do
      local key=list[i]
      buttons[#buttons+1]={label=((filter or false)==key and "> " or "")..(key and shortProf(key) or L("Alle")),action=function()
        CP.db.ui.guildFilter=key or nil;CP:Render() end}
    end
    cards[#cards+1]={sectionHeader=true,title=row==1 and L("Beruf") or L("Sortieren"),buttons=buttons}
  end

  local store=self:GuildStore()
  local members=store and store.members or {}
  local rows={}
  for _,r in ipairs(self:GuildRosterProfessions()) do
    local info=self:GuildMemberProfessions(r.name,r.professions)
    if next(info) and (not filter or info[filter]) then
      local best
      for key,p in pairs(info) do
        if (not filter or key==filter) and p.skill then best=math.max(best or 0,p.skill) end
      end
      rows[#rows+1]={r=r,info=info,skill=best,m=members[r.name]}
    end
  end
  table.sort(rows,function(a,b)
    if sort~="name" then
      if (a.skill~=nil)~=(b.skill~=nil) then return a.skill~=nil end
      if a.skill and a.skill~=b.skill then
        if sort=="skillAsc" then return a.skill<b.skill end
        return a.skill>b.skill
      end
    end
    if a.r.online~=b.r.online then return a.r.online end
    return a.r.name<b.r.name
  end)
  local withAddon=0
  for _,row in ipairs(rows) do if row.m then withAddon=withAddon+1 end end
  cards[#cards+1]={sectionHeader=true,title=string.format(L("%d Mitglieder · %d mit CraftPilot"),#rows,withAddon)}
  for _,row in ipairs(rows) do
    local r,m=row.r,row.m
    local info=row.info
    local lines=professionRows(self,info,filter)
    for _,c in ipairs(cooldownRows(self,m)) do lines[#lines+1]=c end
    local foot=r.online and ("|cff5fe08a"..L("online").."|r") or ("|cff808080"..L("offline").."|r")
    foot=foot.."  ·  "..(m and ("CraftPilot "..(m.version or "")) or L("ohne CraftPilot"))
    local name=r.name
    cards[#cards+1]={title=classColored(r.name,r.class or (m and m.class)),infoRows=lines,footer=foot,grid=true,
      buttons={{label=L("Rezepte"),action=function() CP.db.ui.guildMember=name;CP.db.ui.guildMemberProf=filter or nil;CP.db.ui.guildQuery="";CP.db.ui.guildMemberLimit=nil;CP:Render() end}},
      icon="Interface\\Icons\\INV_Misc_GroupLooking",showMarket=false}
  end
  if #rows==0 then
    cards[#cards+1]={title=L("Niemand mit diesem Beruf"),detail=L("In deiner Gilde hat niemand diesen Beruf."),color="blue",showMarket=false}
  end
  return cards
end

-- the search field above the page, shown on the guild page only
function CP:ShowGuildSearch(show)
  local box=self.guildSearchBox
  if not box and show then
    local parent=_G.CraftPilotProMainFrame or UIParent
    box=CreateFrame("EditBox","CraftPilotProGuildSearch",parent,"InputBoxTemplate")
    box:SetSize(280,24);box:SetAutoFocus(false)
    box:SetPoint("TOPLEFT",parent,"TOPLEFT",24,-110)
    box.hint=box:CreateFontString(nil,"OVERLAY","GameFontDisableSmall")
    box.hint:SetPoint("LEFT",box,"LEFT",4,0)
    box.hint:SetText(L("Wer kann …? Rezept oder Gegenstand"))
    box:SetScript("OnTextChanged",function(field,user)
      field.hint:SetShown(field:GetText()=="")
      if not user then return end
      CP.db.ui.guildQuery=field:GetText()
      if CP.guildSearchTimer and CP.guildSearchTimer.Cancel then CP.guildSearchTimer:Cancel() end
      if C_Timer and C_Timer.NewTimer then CP.guildSearchTimer=C_Timer.NewTimer(.35,function() CP:Render() end) else CP:Render() end
    end)
    box:SetScript("OnEnterPressed",function(field) field:ClearFocus() end)
    box:SetScript("OnEscapePressed",function(field) field:SetText("");CP.db.ui.guildQuery="";field:ClearFocus();CP:Render() end)
    self.guildSearchBox=box
  end
  if not box then return end
  box:SetShown(show)
  box.hint:SetText(self.db.ui.guildMember and L("Rezepte filtern") or L("Wer kann …? Rezept oder Gegenstand"))
  if show and not (box.HasFocus and box:HasFocus()) then box:SetText(self.db.ui.guildQuery or "") end
end
