-- 2.1.5: clearing a plan in the new window, items held by projects and raid stock, projects next to empty plans,
-- letters to twinks, learned wishes and the profession that stays picked.
local CP=...
local db=CP.db
local saved={ui=db.ui,view=db.view,plans=db.plans,req=CP.PlanRequirements,keep=CP.KeepList,count=CP.RawItemCount,bank=CP.BankCount,
  need=CP.ReservationOrder,catalog=CP.RecipeVendorCatalog,account=CP.account,key=CP.characterKey,detect=CP.DetectProfession,
  wishlist=CP.Wishlist,recipes=db.recipes,order=db.reservationOrder,captured=CP.capturedProfession,path=CP.CheapestPath,profs=db.professions}
local ui={};for k,v in pairs(db.ui) do ui[k]=v end
db.ui=ui

-- "Plan leeren" asks and then clears, also in the new window.
ui.layout="wow"
CP:OpenArea("skill","crafts")
CP.pendingPlanClear=db.view;CP:Render()
assert(CP.pendingPlanClear==db.view,"The question survives the redraw")
CP:OpenArea("goals","projects");assert(CP.pendingPlanClear==nil,"and is gone on another page")

-- "Plan öffnen" of a profession shows that plan, not the projects page opened before.
CP:OpenReservationPlan("project");assert(ui.area=="goals")
CP:OpenReservationPlan("engineering");assert(ui.area=="skill" and ui.planPage=="crafts" and db.view=="engineering")

-- Projects, raid stock and camping hold their items like a profession plan does.
db.plans={engineering={start=1,target=20,crafts={[1]=1}}}
CP.PlanRequirements=function(_,owner)
  return ({engineering={[500]=2},project={[500]=3,[501]=1},raid={[502]=10},camping={[503]=4}})[owner] or {},0,{}
end
CP.KeepList=function(_,owner) assert(owner=="engineering","Only professions have later steps");return {} end
CP.reservedCache=nil
local reserved=CP:ReservedItems()
assert(reserved[500].need==5 and reserved[501].kind=="plan" and reserved[502].raid and reserved[503].need==4)
CP.RecipeVendorCatalog=function() return {recipes={[9]={makes=502},[10]={makes=501}}} end
local have={[500]=1,[501]=1,[502]=10,[503]=0}
CP.RawItemCount=function(_,id) return have[id] or 0 end
CP.BankCount=function(_,id) return id==500 and 9 or 0,true,false end
db.recipes={}
assert(#CP:Leftovers("engineering")==0,"The raid stock is not for sale")
have[502]=12;assert(CP:Leftovers("engineering")[1].count==2,"Only what is beyond it")
local pick=CP:BankPickups();assert(#pick==1 and pick[1].id==500 and pick[1].count==4,"Bank panel for all plans")

-- A letter that was sent is no longer missing on the twink.
CP.account={characters={me={name="Ich Selbst",realm="R",faction="Horde"},alt={name="Zweit Held",realm="R",faction="Horde",needs={[500]=10,[501]=1}}}}
CP.characterKey="me"
local current=CP.CurrentCharacter;CP.CurrentCharacter=function() return CP.account.characters.me end
GetSendMailItem=function(i) if i==1 then return "Bar",500,1,4 elseif i==2 then return "Rod",501,1,1 end end
CP:NoteLetter("Zweit Held");CP:LetterSent()
local needs=CP.account.characters.alt.needs
assert(needs[500]==6 and needs[501]==nil,"Sent items leave the list")
CP:NoteLetter("Jemand Fremdes");CP:LetterSent();assert(needs[500]==6)
GetSendMailItem=nil;CP.CurrentCharacter=current

-- A learned recipe is no wish any more.
CP.Wishlist=function(_,key) local all={engineering={[9]=true,[10]=true}};return key and all[key] or all end
CP.RecipeVendorCatalog=function() return {recipes={[9]={item=700},[10]={item=701}}} end
db.recipes={engineering={[9]={learned=true}}}
CP.wishItems=nil
local wished=CP:WishedRecipeItems();assert(wished[700]==nil and wished[701],"No alarm for a known recipe")
CP.wishItems=nil;CP.wishIndex=nil

-- A skill goal counts although someone looked at the plan page, which leaves an empty plan behind.
db.professions={engineering={skill=10,cap=75}}
CP.CheapestPath=function() return {quantities={[600]=7}} end
CP.PlanRequirements=saved.req
db.projects={{id=1,steps={}}}
CP:AddProjectSkill(db.projects[1],"engineering",75);CP:AddProjectSkill(db.projects[1],"engineering",75)
assert(#db.projects[1].steps==1,"The same goal only once")
db.plans={engineering={start=10,target=35,crafts={}}};CP:InvalidateReservations()
assert(CP:ProjectRequirements()[600]==7,"An empty plan does not swallow the goal")
db.plans.engineering.autoRoute={materials={}};CP:InvalidateReservations()
assert(CP:ProjectRequirements()[600]==nil,"A real plan counts the materials itself")
db.plans.engineering.autoRoute.target=35;CP:InvalidateReservations()
assert(CP:ProjectRequirements()[600]==7,"A plan that ends earlier leaves the rest to the goal")
db.projects=nil

-- An open profession window does not pull the view back.
db.professions=saved.profs
CP.DetectProfession=function() return "engineering",{skillLevel=10,maxSkillLevel=75} end
db.view="cooking";CP.capturedProfession=nil
CP:CaptureProfession();assert(db.view=="engineering","Opening the window switches")
db.view="cooking";CP:CaptureProfession();assert(db.view=="cooking","An update of the same window does not")

CP.PlanRequirements,CP.KeepList,CP.RawItemCount,CP.BankCount,CP.RecipeVendorCatalog,CP.account,CP.characterKey,CP.DetectProfession,CP.Wishlist,
  CP.CheapestPath,CP.capturedProfession=saved.req,saved.keep,saved.count,saved.bank,saved.catalog,saved.account,saved.key,saved.detect,
  saved.wishlist,saved.path,saved.captured
db.ui,db.view,db.plans,db.recipes,db.reservationOrder,db.professions=saved.ui,saved.view,saved.plans,saved.recipes,saved.order,saved.profs
CP.reservedCache=nil;CP:InvalidateReservations()
print("PASS: 2.1.5 plan clearing in the new window, reservations of projects and raid stock, letters, wishes and picked profession")
