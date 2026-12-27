-- 2.1.5: the stock of bags, bank, mailbox and twinks survives logouts, shows up everywhere, and plans follow you.
local CP=...
local db=CP.db
local saved={account=CP.account,key=CP.characterKey,container=C_Container,enum=Enum,item=C_Item,timer=C_Timer,precise=GetTimePreciseSec,
  open=CP.bankIsOpen,bank=db.bank,include=db.includeBank,plans=db.plans,profs=db.professions,recipes=db.recipes,order=CP.ReservationOrder,
  build=CP.GenerateAutomaticRoute,say=CP.Say,render=CP.Render,time=time,age=db.ui.altMaxAge,fp=db.planFingerprints,print=CP.PlanFingerprint,
  alts=db.ui.includeAlts,getTime=GetTime}
local today=2000000000
time=function() return today end
GetTime=nil
db.ui.altMaxAge=nil;db.ui.includeAlts=true;db.includeBank=true
local bags={[0]={{itemID=1,stackCount=7}},[6]={{itemID=1,stackCount=20}},[14]={{itemID=2,stackCount=3}},[-1]={{itemID=9,stackCount=1}},[5]={}}
local slotsReadable=true
C_Container={GetContainerNumSlots=function(bag) return slotsReadable and bags[bag] and 16 or 0 end,
  GetContainerItemInfo=function(bag,slot) return bags[bag] and bags[bag][slot] end}
Enum=setmetatable({BagIndex={Keyring=-1,ReagentBag=5,CharacterBankTab_1=6,CharacterBankTab_2=7,CharacterBankTab_3=8,CharacterBankTab_4=9,
  CharacterBankTab_5=10,CharacterBankTab_6=11,CharacterBankTab_7=12,CharacterBankTab_8=13,CharacterBankTab_9=14}},{__index=saved.enum or {}})
C_Item={GetItemCount=function(id,bank) local n=0;for _,s in ipairs(bags[0]) do if s.itemID==id then n=n+s.stackCount end end;return n end,
  GetItemNameByID=function(id) return "Item "..id end}
CP.account={characters={me={name="Ich",realm="R",faction="Horde",bags={},bank={}},
  alt={name="Nimue",realm="R",faction="Horde",bags={[1]=4},bank={[1]=5},mail={[1]=6},updated=today-30*86400,mailScanned=today-86400}}}
CP.characterKey="me";CP.altIndex=nil
local me,alt=CP.account.characters.me,CP.account.characters.alt

-- logging out and reloading hand out empty bags: the last good stock stays
CP:SnapshotCharacterBags();assert(me.bags[1]==7)
local full=bags[0];bags[0]={}
CP:SnapshotCharacterBags(true);assert(me.bags[1]==7,"Empty bags at logout are not believed")
slotsReadable=false;CP:SnapshotCharacterBags();assert(me.bags[1]==7,"nor unreadable ones")
slotsReadable=true;CP:SnapshotCharacterBags();assert(me.bags[1]==nil,"Really empty while playing")
bags[0]=full;CP:SnapshotCharacterBags()

-- all nine bank tabs, without the key ring and the reagent bag
CP.bankIsOpen=true;CP:SnapshotCharacterBank();CP.bankIsOpen=false
assert(me.bank[1]==20 and me.bank[2]==3 and me.bank[9]==nil,"Every bank tab counts")
db.bank={items={}}
local n,live,known=CP:BankCount(2);assert(n==3 and not live and known,"Known without an open profession window")
n,live,known=CP:BankCount(77);assert(n==0 and known,"Read and not there is zero, not a question mark")

-- own mailbox and a twink nobody played for a month
me.mailScanned=today;CP:AddMail(me,1,10)
CP:InvalidateReservations()
local total,bag,bank,_,_,alts,mail=CP:ItemAvailability(1)
assert(bag==7 and bank==20 and mail==10 and alts==15 and total==52,"Bags, bank, mailbox and twink add up, got "..total)
local stock=CP:StockOf(1)
assert(stock.total==52 and stock.alts[1].name=="Nimue" and stock.alts[1].reachable)
alt.mailScanned=today-40*86400;CP.altIndex=nil;CP:InvalidateReservations()
assert(select(6,CP:ItemAvailability(1))==9,"Month-old letters have been returned")
alt.mailScanned=today;CP.altIndex=nil;CP:InvalidateReservations()

-- the tooltip: place left, amount right
CP.IsCraftItem,saved.craft=function() return true end,CP.IsCraftItem
db.plans={};CP.tooltipCache=nil
local rows={}
for _,l in ipairs(CP:TooltipLines(1)) do rows[l[1]]=l[5] end
assert(rows.Tasche=="7" and rows.Bank=="20" and rows.Briefkasten=="10","Three places")
assert(rows["Nimue (Tasche, Bank, Briefkasten) · vor 30 Tagen"]=="15","The twink with the places and the age")
me.mailScanned,me.mailPending=nil,nil;CP.tooltipCache=nil
for _,l in ipairs(CP:TooltipLines(1)) do rows[l[1]]=l[5] end
assert(rows.Briefkasten=="?","A mailbox never opened is unknown")
CP.IsCraftItem=saved.craft

-- a letter to a twink stays visible on the way
local current=CP.CurrentCharacter
GetSendMailItem=function(i) if i==1 then return "Bar",1,1,4 end end
CP:NoteLetter("Nimue");CP:LetterSent();GetSendMailItem=nil
CP.altIndex=nil;assert(CP:AltStock(1)[1].mail==10,"The twink gets it right away")

-- plans follow the skill: 141 to 165 becomes 150 to 165
local timers={}
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
local tick=0;GetTimePreciseSec=function() tick=tick+.001;return tick end
local function run() for _=1,50 do local fn=table.remove(timers,1);if not fn then return end;fn() end end
CP.ReservationOrder=function() return {"leatherworking"} end
local built
CP.GenerateAutomaticRoute=function(_,key,first,last) built={key,first,last};return {plannerVersion=CP.RoutePlannerVersion,first=first,target=last,reached=last,steps={},materials={},ownedMaterials={}} end
local said={};CP.Say=function(_,t) said[#said+1]=t end
CP.Render=function() end
local extra=0;CP.PlanFingerprint=function(_,owner) return "p"..(db.professions.leatherworking.skill)..":"..extra end
db.professions={leatherworking={skill=150,cap=225}};db.recipes={leatherworking={[555]={learned=true}}};db.planFingerprints={}
db.plans={leatherworking={start=141,target=165,autoMode=true,autoRoute={first=141,materials={},ownedMaterials={},steps={}},crafts={}}}
CP:StampPlan("leatherworking")
CP:FollowPlansSoon();CP:FollowPlansSoon();run()
assert(built and built[2]==150 and db.plans.leatherworking.start==150 and db.plans.leatherworking.autoRoute.first==150,"The route starts at your skill")
built=nil;CP:FollowPlansSoon();run();assert(built==nil,"Nothing changed, nothing is calculated")
extra=1;CP:FollowPlansSoon();run();assert(built and built[2]==150,"Used materials: calculated again, without a click")
built=nil;InCombatLockdown=function() return true end;extra=2
CP:FollowPlans();assert(built==nil and #timers==1,"Not in combat");InCombatLockdown=nil;run();assert(built,"but afterwards")
db.professions.leatherworking.skill=165;CP:FollowPlansSoon();run()
assert(not db.plans.leatherworking.autoMode and said[#said]:find("165 erreicht",1,true),"The finished plan says so")
-- a range set by hand is kept until the skill grows
db.plans={};CP:SetPlanRange("leatherworking",100,200)
assert(CP:PlanFor("leatherworking").start==100)
db.professions.leatherworking.skill=166;assert(CP:PlanFor("leatherworking").start==166)

CP.account,CP.characterKey,C_Container,Enum,C_Item,C_Timer,GetTimePreciseSec,CP.bankIsOpen,db.bank,db.includeBank,db.plans,db.professions,db.recipes,
  CP.ReservationOrder,CP.GenerateAutomaticRoute,CP.Say,CP.Render,time,db.ui.altMaxAge,db.planFingerprints,CP.PlanFingerprint,db.ui.includeAlts,GetTime=
  saved.account,saved.key,saved.container,saved.enum,saved.item,saved.timer,saved.precise,saved.open,saved.bank,saved.include,saved.plans,
  saved.profs,saved.recipes,saved.order,saved.build,saved.say,saved.render,saved.time,saved.age,saved.fp,saved.print,saved.alts,saved.getTime
CP.altIndex=nil;CP.followToken=nil;CP.followFailed=nil;CP:InvalidateReservations()
print("PASS: 2.1.5 stock of bags, bank, mailbox and twinks, tidy tooltip and plans that follow you")
