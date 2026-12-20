-- 2.1.5, second review: goals that shrink with the stock, letters, the purse within one click, hidden basket items
-- during a calculation, the panel of the shopping round and leaving a field by a click.
local CP=...
local db=CP.db
local names={"ReservedItems","RawItemCount","BankCount","Say","ItemName","Render","RoundRemaining","ShowRoundPanel","RaidStock","CompanionNotice",
  "ShowBuybackHelper","ReservationOrder","PlanShortfall","costWindow","mailPacking","shopRound","merchantCounts"}
local saved={};for _,n in ipairs(names) do saved[n]=rawget(CP,n) end
local globals={"GetNumBuybackItems","GetBuybackItemLink","GetBuybackItemInfo","GetSendMailItem","GetSendMailItemLink","ClickSendMailItemButton","C_Container",
  "BuyMerchantItem","GetMoney","GetCurrentKeyBoardFocus","IsShiftKeyDown","SendMailNameEditBox","SendMailFrame","C_Timer","IsMouseButtonDown"}
local world={};for _,n in ipairs(globals) do world[n]=_G[n] end
local projects,list,hidden,marks=db.projects,db.manualShopping,db.basketHidden,db.ui.itemMarks
db.projects=nil;db.ui.itemMarks=nil
local said={};CP.Say=function(_,t) said[#said+1]=t end
CP.ItemName=function(_,id) return "Item "..id end

-- five potions wanted for the raid, all five sold: the reservation shrinks with them, the goal does not
local bags=5
CP.RaidStock=function() return {[700]={count=5}} end
CP.ReservedItems=function() return bags>0 and {[700]={kind="plan",need=math.min(bags,5),raid=true}} or {} end
CP.RawItemCount=function(_,id) return id==700 and bags or id==701 and 200 or 0 end
assert(CP:ReservedShort(700,1) and not CP:ReservedShort(700,0))
local sold;CP.CompanionNotice=function(_,t) sold=t end;CP.ShowBuybackHelper=function() end
GetNumBuybackItems=function() return 1 end
GetBuybackItemLink=function() return "item:700" end
GetBuybackItemInfo=function() return "x",nil,1,5-bags end
CP.merchantCounts,CP.merchantBuyback,CP.merchantReserved={[700]=5},{},{[700]={need=5,raid=true}}
bags=0;CP:CheckSoldReserved()
assert(sold and sold:find("5× Item 700",1,true),"Selling the last one is noticed, too")

-- plenty is left: no warning for a letter with twenty of two hundred
CP.ReservedItems=function() return {[701]={kind="plan",need=5}} end
assert(not CP:WarnReserved("mail",701,20) and CP:WarnReserved("mail",701,198))

-- one purse for one click
local bought=0
BuyMerchantItem=function() bought=bought+1 end
GetMoney=function() return 100 end
local offer={index=1,stack=1,count=1,purchases=1,cost=60,name="Phiole"}
assert(CP:BuyMerchantOffer(offer,0) and not CP:BuyMerchantOffer(offer,60) and bought==1)

-- a letter is packed once
SendMailNameEditBox,SendMailFrame={GetText=function() return "" end},nil
GetSendMailItem=function(i) if i==1 then return "Bar",702,1,20 end end
GetSendMailItemLink=nil
ClickSendMailItemButton=function() error("nothing more to attach") end
C_Container={GetContainerItemInfo=function() end,GetContainerNumSlots=function() return 0 end}
CP.mailPacking=nil
assert(CP:AttachMailItems({{id=702,count=20}}),"All twenty are in the letter already")

-- taken off the basket and calculated again: it stays off
CP.ReservationOrder=function() return {"engineering"} end
CP.PlanShortfall=function() return {} end
db.manualShopping={};CP:BasketHidden()[703]=true
CP.routeBuildJob={key="engineering"};CP:Basket();assert(CP:BasketHidden()[703],"Nothing is forgotten in the middle of a calculation")
CP.routeBuildJob=nil;CP:Basket();assert(not CP:BasketHidden()[703])

-- X on the round panel
local shown=0;CP.ShowRoundPanel=function() shown=shown+1 end
CP.RoundRemaining=function() return 3 end
CP.shopRound={index=1,items={{id=1,name="x"}}}
CP:CheckRound();CP.roundHidden=true;CP:CheckRound();assert(shown==1,"Closed means closed");CP.roundHidden=nil

-- a click elsewhere ends typing; the redraw waits for the click
local drawn,focused,committed=0,true,false
CP.Render=saved.Render
local redraw=CP.Redraw;CP.Redraw=function() drawn=drawn+1 end
local window={GetParent=function() end};CP.costWindow=window
local box;box={GetParent=function() return window end,IsMouseOver=function() return false end,HasFocus=function() return focused end,
  GetText=function() return "50" end,GetCursorPosition=function() return 2 end,IsVisible=function() return true end,SetFocus=function() focused=true end,
  SetText=function() end,ClearFocus=function() focused=false;committed=true;CP:Render() end}
GetCurrentKeyBoardFocus=function() return focused and box or nil end
IsShiftKeyDown=function() return true end
assert(not CP:LeaveField() and focused,"Shift-click links an item into the field")
IsShiftKeyDown=function() return false end;IsMouseButtonDown=nil
local later={};C_Timer={After=function(_,fn) later[#later+1]=fn end}
assert(CP:LeaveField() and committed and not focused and drawn==0,"The number is taken over, the buttons stay put")
CP:Render();assert(drawn==1);later[1]();assert(drawn==1,"The click has drawn already")
CP.Redraw=redraw

for _,n in ipairs(names) do CP[n]=saved[n] end
for _,n in ipairs(globals) do _G[n]=world[n] end
CP.merchantCounts,CP.merchantBuyback,CP.merchantReserved=nil,nil,nil
db.projects,db.manualShopping,db.basketHidden,db.ui.itemMarks=projects,list,hidden,marks
CP:InvalidateReservations()
print("PASS: 2.1.5 second review: goals, letters, purse, hidden items, round panel and leaving a field")
