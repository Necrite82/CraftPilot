-- The mailbox count: what is counted, what is no longer there, what is on its way, and how old the number is.
local CP=...
local globals={"GetInboxNumItems","GetInboxHeaderInfo","GetInboxItem","GetSendMailItem","GetSendMailCOD","time","ATTACHMENTS_MAX_RECEIVE"}
local keep={account=CP.account,key=CP.characterKey,render=CP.Render,raw=CP.RawItemCount,bank=CP.BankCount,alts=CP.db.ui.includeAlts,only=CP.onlyRealm}
for _,name in ipairs(globals) do keep[name]=_G[name] end
CP.Render=function() end
CP.db.ui.includeAlts=true

local DAY=86400
local clock=1794140000
time=function() return clock end
ATTACHMENTS_MAX_RECEIVE=16
-- letters: {items={{id,count,currency}...}, days=, cod=}
local inbox,hidden,me,twink={},0
GetInboxNumItems=function() return #inbox,#inbox+hidden end
GetInboxHeaderInfo=function(i) local m=inbox[i];if m then return "icon","paper",m.from or "Someone","Subject",0,m.cod or 0,m.days or 30,#m.items end end
GetInboxItem=function(i,j) local a=inbox[i] and inbox[i].items[j];if a then return "Item",a[1],"icon",a[2],1,true,a[3] or false end end
local function event(name) CP.MailEvents:GetScript("OnEvent")(CP.MailEvents,name) end
local function scene()
  clock=1794140000;inbox,hidden={},0
  me={name="Hilda",realm="",faction="Horde",class="MAGE",bags={},bank={}}
  twink={name="Nimue",realm="",faction="Horde",class="ROGUE",bags={},bank={},mail={},mailScanned=clock-3600,updated=clock-3600}
  CP.account={characters={["Hilda-"]=me,["Nimue-"]=twink}};CP.characterKey="Hilda-"
  CP.altIndex,CP.onlyRealm,CP.letter,CP.mailOpen=nil,nil,nil,nil
  CP:InvalidateReservations()
end
local function own(id) CP:InvalidateReservations();return (CP:OwnMail(id)) end
local function atTwink(id) CP.altIndex=nil;CP:InvalidateReservations();return CP:AltReachable(id) end
local function open() event("MAIL_SHOW");event("MAIL_INBOX_UPDATE") end
local function send(name,items,cod)
  GetSendMailItem=function(i) local a=items[i];if a then return "Item",a[1],"icon",a[2],1 end end
  GetSendMailCOD=function() return cod or 0 end
  CP:NoteLetter(name);event("MAIL_SEND_SUCCESS");GetSendMailItem=nil
end

local failed={}
local function case(name,fn) scene();local ok,problem=pcall(fn);if not ok then failed[#failed+1]=name.." ("..tostring(problem):gsub("^.-:%d+: ","")..")" end end
local function same(got,want,what) if got~=want then error((what or "count").." is "..tostring(got).." instead of "..tostring(want),0) end end

case("several attachments, cash on delivery stays out",function()
  inbox={{items={{2840,10},{2840,5},{2589,3}}},{items={{2840,20}},cod=500}};open()
  same(own(2840),15);same(own(2589),3)
end)
case("a currency attachment is no item",function()
  inbox={{items={{2840,4,true},{2589,3}}}};open()
  same(own(2840),0);same(own(2589),3)
end)
case("an empty inbox reported away from the mailbox",function()
  inbox={{items={{2840,10}}}};open();event("MAIL_CLOSED")
  inbox={};event("MAIL_INBOX_UPDATE")
  same(own(2840),10)
end)
case("last attachment taken, mailbox closed at once",function()
  inbox={{items={{2840,10}}}};open()
  CP:NoteTaken(1,1);event("MAIL_CLOSED")
  same(own(2840),0)
end)
case("bags full, nothing was taken",function()
  inbox={{items={{2840,10}}}};open()
  CP:NoteTaken(1,1);event("MAIL_FAILED");event("MAIL_CLOSED")
  same(own(2840),10)
end)
case("letter to a twink written with first and last name",function()
  send("Nimue Nightwhisper",{{2840,7}});same(atTwink(2840),7)
end)
case("letter to a twink while the client names the realm",function()
  me.realm="Forever";send("Nimue",{{2840,7}});same(atTwink(2840),7)
end)
case("a letter sent for money is not a gift",function()
  send("Nimue",{{2840,7}},900);same(atTwink(2840),0)
end)
case("something on its way does not make the last visit younger",function()
  send("Nimue",{{2840,7}})
  same(twink.mailScanned,clock-3600,"last visit")
  CP:AddMail(me,2589,4);same(own(2589),4)
  same(select(2,CP:OwnMail(2589)),false,"known without a visit")
end)
case("each letter runs out on its own day",function()
  inbox={{items={{2840,10}},days=2.5},{items={{2840,3}},days=29}};open()
  clock=clock+3*DAY;same(own(2840),3)
  clock=clock+27*DAY;same(own(2840),0)
end)
case("a new letter does not keep old ones alive",function()
  twink.mail={[2840]=10};twink.mailScanned=clock-29*DAY
  send("Nimue",{{2840,7}});clock=clock+2*DAY
  same(atTwink(2840),7)
end)
case("bought a minute ago, not in the inbox yet",function()
  CP:AddMail(me,2840,20);inbox={{items={{2589,1}}}};open()
  same(own(2840),20)
  inbox={{items={{2589,1}}},{items={{2840,20}}}};event("MAIL_INBOX_UPDATE");same(own(2840),20,"arrived")
  inbox={{items={{2589,1}}}};event("MAIL_INBOX_UPDATE");same(own(2840),0,"taken out")
end)
case("a purchase that never shows up",function()
  CP:AddMail(me,2840,20);clock=clock+2*3600;open();same(own(2840),0)
end)
case("more letters than the client shows",function()
  inbox={{items={{2840,10}}}};hidden=12;open()
  same((CP:MailState(me) or {}).more,12,"hidden letters")
  hidden=0;event("MAIL_INBOX_UPDATE");same(CP:MailState(me).more,0,"hidden letters")
end)
case("plans notice what is on its way",function()
  local before=CP.stockStamp or 0;send("Nimue",{{2840,7}})
  assert((CP.stockStamp or 0)>before,"stock stamp unchanged")
end)
case("damaged saved letters",function()
  me.mailEnds={{at="x",items={[2840]=3}},7,{at=clock+DAY,items="no"}};me.mailPending={{items={[2840]="y"}},false};me.mailMore="many"
  CraftPilotProAccountDB=CP.account;CP:InitializeAlts();CP.characterKey="Hilda-"
  same(own(2840),0)
end)

CP.account,CP.characterKey,CP.Render,CP.RawItemCount,CP.BankCount,CP.db.ui.includeAlts,CP.onlyRealm=keep.account,keep.key,keep.render,keep.raw,keep.bank,keep.alts,keep.only
CraftPilotProAccountDB=keep.account
for _,name in ipairs(globals) do _G[name]=keep[name] end
CP.altIndex,CP.letter,CP.mailOpen=nil,nil,nil;CP:InvalidateReservations()
assert(#failed==0,"Mailbox stock: "..#failed.." wrong:\n  "..table.concat(failed,"\n  "))
print("PASS: mailbox stock: attachments, letters that run out or are on their way, names with a last name, age of the count")
