-- ProjectIgnis Vanguard. Loaded only by the native DUEL_VANGUARD startup processor.
-- Circles: M1 M2 M3 (VC in M2), S1 S2 S3. M0 doubles as Accel.
-- M4 shows guardians, S4 shows checks and S0 stages the current order.
-- These public layout hints carry slot numbers only, never hidden card IDs.
local VG_G_SLOTS,VG_ACQUIRED_ACCEL,VG_ENERGY=210,211,212
local VG_CHECK,GENERATOR_ID=213,990390019
-- Each fight uses real OCG cards and emits standard EDOPro messages.
-- Full effects mode is a separate controller. See proc_vglink.lua.
-- Rooms (LAN + AI, online) have no menu script: they always use full effects. The old Solo entry (VG_MENU without VG_FULL) keeps the old rules.
if VG_FULL or not VG_MENU then Duel.LoadScript("proc_vglink.lua") return end
Duel.LoadScript("vg_pool.lua")
if not VGDecks then Duel.LoadScript("vg_decks.lua") end
local M,S,H,D,X,R,G,O=LOCATION_MZONE,LOCATION_SZONE,LOCATION_HAND,LOCATION_DECK,LOCATION_EXTRA,LOCATION_REMOVED,LOCATION_GRAVE,LOCATION_OVERLAY
local UP,REST,DOWN=POS_FACEUP_ATTACK,POS_FACEUP_DEFENSE,POS_FACEDOWN_DEFENSE
local move,position=Duel.VgMove,Duel.VgPosition
local P={[0]={},[1]={}}
local printed,plus,critical,excluded,used={},{},{},{},{}
local turn,active,first,ended=0,0,0,false
local cpu=VG_CPU or {}
local function code(c) return c:GetOriginalCode() end
-- HINT_CARD is public and recorded. Only announce the source of a resolving
-- ability, never its hidden costs or targets. Passive power checks stay silent.
local function activate(c)
 Duel.Hint(HINT_CARD,1,c==GENERATOR_ID and GENERATOR_ID or code(c))
end
local function grade(c) return c:GetOriginalLevel() & 255 end
local function info(c) return VGCards[code(c)] end
local function has(c,bit) return c and info(c)[2]&bit~=0 end
local function trig(c) return c:GetOriginalAttribute() end
local function normal(c) return not has(c,257) and trig(c)==64 end
local function field(p,loc,k) return Duel.GetFieldCard(p,loc,k) end
local function vc(p) return field(p,M,2) end
local function hand(p) return Duel.GetFieldGroupCount(p,H,0) end
local function top(p) return Duel.GetDecktopGroup(p,1):GetFirst() end
local function list(group)
 local t={}
 if not group then return t end
 for c in aux.Next(group) do t[#t+1]=c end
 return t
end
local function zone(p,loc) return list(Duel.GetFieldGroup(p,loc,0)) end
local function filter(t,pred)
 local a={}
 for _,v in ipairs(t) do if pred(v) then a[#a+1]=v end end
 return a
end
local function units(p)
 return filter(zone(p,M|S),function(c)
  return c:GetSequence()~=4 and not (c:IsLocation(S) and c:GetSequence()==0)
 end)
end
local function soul(p) return filter(list(vc(p):GetOverlayGroup()),function(c) return c~=P[p].heart end) end
local function damage(p) return filter(zone(p,R),function(c) return not excluded[c] end) end
-- Removed cards are public. The engine shares this pile with damage and Bind.
local function removeFaceUp(p,c)
 excluded[c]=true
 move(c,p,R,0,POS_FACEUP_DEFENSE)
end
local function face(p,up) return filter(damage(p),function(c) return c:IsFaceup()==up end) end
local function at(p,k) return field(p,k<5 and M or S,k%5) end
local function index(c) return c:GetSequence()+(c:IsLocation(S) and 5 or 0) end
local function say(p,id) if not cpu[p] then Duel.Hint(HINT_MESSAGE,p,id) end end
local function ask(p,id,default)
 if cpu[p] then return default==true end
 return Duel.SelectYesNo(p,id)
end
local function options(p,title,items,default)
 if #items==1 then return items[1] end
 if cpu[p] then return default or items[1] end
 Duel.Hint(HINT_SELECTMSG,p,title)
 return items[1+Duel.SelectOption(p,false,table.unpack(items))]
end
local function choose(p,t,id,min,max,score)
 min=min or 1
 max=math.min(max or 1,#t)
 if max==0 then return {} end
 min=math.min(min,max)
 if cpu[p] then
  if score then table.sort(t,function(a,b) return score(a)>score(b) end) end
  local a={}
  for i=1,math.max(min,1) do a[i]=t[i] end
  return a
 end
 if min==#t then return t end
 Duel.Hint(HINT_SELECTMSG,p,id)
 return list(Group.CreateGroup(table.unpack(t)):Select(p,min,max,nil))
end
local function pick(p,t,id,score) return choose(p,t,id,1,1,score)[1] end
local function finish(w,why)
 if not ended then ended=true Duel.Win(w,why) end
end
local function check()
 if ended then return true end
 local loss={}
 for p=0,1 do
  if #damage(p)>=6 then loss[p]=0xe0
  elseif Duel.GetFieldGroupCount(p,D,0)==0 then loss[p]=0xe1 end
 end
 if loss[0] or loss[1] then finish(loss[0] and loss[1] and 2 or loss[0] and 1 or 0,loss[0] or loss[1]) end
 return ended
end
local function draw(p,n)
 n=math.min(n or 1,Duel.GetFieldGroupCount(p,D,0))
 if n>0 then Duel.Draw(p,n,REASON_RULE) end
end
local function reset(c)
 plus[c],critical[c],used[c]=nil,nil,nil
 Duel.VgPower(c,printed[c])
end
local function drop(p,c) reset(c) move(c,p,G,0,UP) end
-- Keter Sanctuary trial deck. Temporary continuous effects are evaluated
-- from the current circle layout, including changes within the battle phase.
local function threes(p)
 return filter(units(p),function(c) return grade(c)==3 end)
end
local function rear(p,n)
 return filter(units(p),function(c) return c~=vc(p) and (not n or code(c)==n) end)
end
local function rooks(c)
 local p=c:GetControler()
 return code(c)==930613958 and active==p and vc(p)~=c and #threes(p)>=3
end
local function canBoost(c) return has(c,32) or rooks(c) end
local function revealGradeThree(p,n,id)
 local cards=filter(zone(p,H),function(x) return grade(x)==3 end)
 if #cards<n or not ask(p,id,true) then return false end
 local reveal=choose(p,cards,8422,n,n)
 Duel.ConfirmCards(1-p,Group.CreateGroup(table.unpack(reveal)))
 return true
end
local function power(c)
 local p=c:GetControler()
 local k=index(c)
 local front=k<5
 local bonus=front and p==active and ((P[p].persona or 0)+(P[p].force[k] or 0)) or 0
 if p==active and grade(c)==3 and code(vc(p))==924222925 then bonus=bonus+2000 end
 if rooks(c) then bonus=bonus+5000 end
 if k==2 and P[p].stride then bonus=bonus+printed[P[p].heart] end
 return printed[c]+(plus[c] or 0)+bonus
end
local function refresh(p) for _,c in ipairs(units(p)) do Duel.VgPower(c,power(c)) end end
local function add(c,v)
 plus[c]=(plus[c] or 0)+v
 Duel.VgPower(c,power(c))
end
local function discardScore(c)
 return (has(c,512) and -90 or 0)+(trig(c)==64 and grade(c)*5 or -15)
end
local function discard(p,id)
 local c=pick(p,zone(p,H),id or 8014,discardScore)
 if c then drop(p,c) end
end
local function cb(p,n)
 local t=face(p,true)
 if #t<n then return false end
 for _,c in ipairs(choose(p,t,8065,n,n)) do position(c,DOWN) end
 return true
end
local function sb(p,brun)
 local t=filter(soul(p),function(c) return not brun or has(c,16384) end)
 local c=pick(p,t,8066)
 if c then drop(p,c) return true end
end
local function spaces(p)
 local a={1,3,7,6,8}
 if P[p].accel then a[#a+1]=0 end
 return a
end
-- The native field mask uses bits 0..4 for the front row, 8..12 for the back.
-- SelectFieldZone includes occupied circles, so the same click works for a
-- normal call, a call over a unit, and a swap. No auto-placement preference
-- is applied by the client to MSG_SELECT_DISFIELD.
local function fieldBit(k) return 1 << (k<5 and k or k+3) end
local function circle(p,keys,hint)
 local mask=0
 for _,k in ipairs(keys) do mask=mask|fieldBit(k) end
 Duel.Hint(HINT_SELECTMSG,p,hint)
 local selected=Duel.SelectFieldZone(p,1,M|S,0,(~mask)&0xffffffff)
 for _,k in ipairs(keys) do if selected==fieldBit(k) then return k end end
 error("Unexpected Vanguard circle")
end
local opposite={[1]=6,[6]=1,[3]=8,[8]=3}
local function switchRows(p,c)
 local src=index(c)
 local dst=opposite[src]
 if not dst or at(p,src)~=c then return end
 if circle(p,{src,dst},8442)==src then return end
 local other=at(p,dst)
 local pos=c:GetPosition()
 -- Reserve the guardian slot only for a full column. Moving is not a call.
 if other then
  move(other,p,M,4,other:GetPosition())
 end
 move(c,p,dst<5 and M or S,dst%5,pos)
 if other then move(other,p,src<5 and M or S,src%5,other:GetPosition()) end
 refresh(p)
end
local function call(p,c,skip,fromHand)
 local ks=filter(spaces(p),function(k) return k~=skip end)
 local open=filter(ks,function(k) return not at(p,k) end)
 local k
 if cpu[p] then
  if #open==0 then return nil end
  k=open[1]
  if has(c,32) then for _,i in ipairs({7,6,8}) do if i~=skip and not at(p,i) then k=i break end end end
 else
  if fromHand then ks[#ks+1]=2 end
  k=circle(p,ks,fromHand and 8440 or 8441)
  if k==2 then return end
 end
 if at(p,k) then drop(p,at(p,k)) end
 move(c,p,k<5 and M or S,k%5,UP)
 refresh(p)
 if code(c)==900001003 and has(vc(p),6144) and #face(p,true)>0 then
  local t=filter(zone(p,G),function(x) return has(x,4096) and code(x)~=code(c) and grade(x)<=grade(vc(p)) end)
  if #t>0 and ask(p,8067,true) and cb(p,1) then
   activate(c)
   call(p,pick(p,t,8068,grade))
  end
 end
 return k
end
local function rideEffects(p,c,old)
 if grade(old)==0 and has(old,1024) and p~=first then activate(old) draw(p) end
 if code(c)==930613958 and code(old)==989260394 and revealGradeThree(p,2,8420) then
  activate(old)
  local x=top(p)
  if x then
   Duel.ConfirmDecktop(p,1)
   if has(x,256) then drop(p,x) else call(p,x) end
  end
 elseif code(c)==924222925 and code(old)==930613958 and revealGradeThree(p,3,8421) then
  activate(old)
  draw(p)
 elseif code(c)==900002003 and code(old)==900002004 and #soul(p)>0 and ask(p,8060,true) and sb(p) then
  activate(c)
  local x=top(p)
  if x then
   if not cpu[p] then Duel.ConfirmCards(p,x) end
   if ask(p,8061,trig(x)~=64) then move(x,p,D,1,DOWN) end
   draw(p)
  end
 elseif code(c)==900002002 and code(old)==900002003 then
  activate(c)
  local x=top(p)
  if x then
   Duel.ConfirmDecktop(p,1)
   if grade(x)<=2 and normal(x) and has(x,6144) then call(p,x)
   elseif ask(p,8062,trig(x)==64) then move(x,p,O,2,UP) end
  end
 elseif code(c)==900002001 and #face(p,true)>=2 then
  local can=filter(soul(p),function(x) return has(x,16384) end)
  if #can>0 and ask(p,8063,true) and cb(p,2) and sb(p,true) then
   activate(c)
   local seen=list(Duel.GetDecktopGroup(p,7))
   if #seen>0 and not cpu[p] then Duel.ConfirmCards(p,Group.CreateGroup(table.unpack(seen))) end
   local k
   for _,race in ipairs({2048,4096}) do
    local t=filter(seen,function(x) return x:IsLocation(D) and has(x,race) end)
    local x=choose(p,t,race==2048 and 8069 or 8070,0,1,grade)[1]
    if x then k=call(p,x,k) end
   end
   local rest=filter(seen,function(x) return x:IsLocation(D) end)
   while #rest>0 do move(table.remove(rest,Duel.GetRandomNumber(1,#rest)),p,D,1,DOWN) end
  end
 end
end
-- Standard always brings a separate mandatory generator with its ride line.
-- Zero means it is still in the ride deck. Values 1..11 mean 0..10 on crest.
local function setEnergy(p,n)
 local s=P[p]
 if not s.generator then return end
 s.energy=math.min(10,math.max(0,n))
 Duel.Hint(VG_ENERGY,p,1+s.energy)
end
local function ride(p,c)
 local old=vc(p)
 local fromHand=c:IsLocation(H)
 local persona=fromHand and has(c,8) and has(old,8) and info(old)[4]==info(c)[4]
 local tmp=P[p].accel and 4 or 0
 move(c,p,M,tmp,UP)
 for _,x in ipairs(soul(p)) do move(x,p,O,tmp,UP) end
 reset(old)
 move(old,p,O,tmp,UP)
 move(c,p,M,2,UP)
 if persona then P[p].persona=10000 draw(p) end
 local gift=info(c)[3]
 if gift=='force' then
  local k=cpu[p] and 2 or circle(p,{2,1,3},8080)
  P[p].force[k]=(P[p].force[k] or 0)+10000
 elseif gift=='protect' then P[p].protect=P[p].protect+1 say(p,8081)
 elseif gift=='accel' and not P[p].accel then
  P[p].accel=true P[p].force[0]=10000
  Duel.Hint(VG_ACQUIRED_ACCEL,p,1)
  say(p,8082)
 end
 if P[p].generator and P[p].energy==nil then
  activate(GENERATOR_ID)
  setEnergy(p,p~=first and 3 or 0)
 end
 refresh(p)
 rideEffects(p,c,old)
end
local function rideStep(p)
 local gradeNow=grade(vc(p))
 local rd=filter(zone(p,X),function(x) return not has(x,1) and grade(x)==gradeNow+1 end)
 local choices=filter(zone(p,H),function(x) return not has(x,257) and (grade(x)==gradeNow+1 or grade(x)==gradeNow) end)
 local opts={}
 if #rd>0 and hand(p)>0 then opts[#opts+1]=8012 end
 if #choices>0 then opts[#opts+1]=8013 end
 opts[#opts+1]=8015
 local best=filter(choices,function(x) return grade(x)>gradeNow or (gradeNow>=3 and has(x,8) and info(x)[4]==info(vc(p))[4]) end)
 local act=options(p,8011,opts,opts[1]==8012 and 8012 or #best>0 and 8013 or 8015)
 if act==8012 then discard(p) ride(p,rd[1])
 elseif act==8013 then ride(p,pick(p,cpu[p] and best or choices,8016,grade)) end
end
local function stride(p,startGrade)
 local deck=filter(zone(p,X),function(x) return has(x,1) and not has(x,2) and not used[x] and grade(x)==4 end)
 if #deck==0 or grade(vc(p))<3 or (grade(vc(1-p))<3 and startGrade<3) then return end
 local cards=filter(zone(p,H),function(x) return grade(x)>0 end)
 local total=0
 for _,x in ipairs(cards) do total=total+grade(x) end
 if total<3 or not ask(p,8083,true) then return end
 local strideCard=pick(p,deck,8084)
 local cost=0
 while cost<3 do
  local c=pick(p,filter(zone(p,H),function(x) return grade(x)>0 end),8085,grade)
  cost=cost+grade(c)
  drop(p,c)
 end
 local old=vc(p)
 move(strideCard,p,M,4,UP)
 for _,x in ipairs(soul(p)) do move(x,p,O,4,UP) end
 move(old,p,O,4,UP)
 move(strideCard,p,M,2,UP)
 P[p].stride=strideCard P[p].heart=old
 refresh(p)
end
local function unstride(p)
 local g=P[p].stride
 if not g then return end
 local h=P[p].heart
 move(h,p,M,4,UP)
 for _,x in ipairs(soul(p)) do move(x,p,O,4,UP) end
 reset(g) used[g]=true
 move(g,p,X,0,UP)
 move(h,p,M,2,UP)
 P[p].stride=nil P[p].heart=nil
end
-- Bind is a separate, public pile. Bit 4 distinguishes bound cards from
-- permanent removal and damage in the native shared storage location.
local BOUND=UP | 0x10
local function manualBind(p)
 local pile=filter(zone(p,R),function(c) return excluded[c]=="bind" end)
 local from={[8472]=zone(p,H),[8473]=zone(p,G),[8474]=rear(p)}
 local opts={}
 for k=8472,8474 do if #from[k]>0 then opts[#opts+1]=k end end
 if #pile>0 then opts[#opts+1]=8475 opts[#opts+1]=8476 end
 opts[#opts+1]=8090
 local act=options(p,8471,opts)
 if act==8090 then return end
 if from[act] then
  local c=pick(p,from[act],act)
  reset(c)
  excluded[c]="bind"
  move(c,p,R,0,BOUND)
 else
  local c=pick(p,pile,act)
  excluded[c]=nil
  if act==8475 then move(c,p,H,0,DOWN) else drop(p,c) end
 end
end
local function manual(p)
 local a={8091,8092,8093}
 if #face(p,true)>0 then a[#a+1]=8094 end
 if #face(p,false)>0 then a[#a+1]=8095 end
 if #soul(p)>0 then a[#a+1]=8096 end
 if #zone(p,G)>0 then a[#a+1]=8097 end
 if hand(p)>0 then a[#a+1]=8098 end
 if #units(p)>1 then a[#a+1]=8099 end
 a[#a+1]=8471
 a[#a+1]=8090
 local act=options(p,8029,a)
 if act==8471 then manualBind(p)
 elseif act==8091 then draw(p)
 elseif act==8092 then move(top(p),p,O,2,UP)
 elseif act==8093 then
  local c=pick(p,units(p),8116)
  local v=options(p,8115,{8110,8111,8112,8113,8114})
  if v==8114 then critical[c]=(critical[c] or 0)+1 else add(c,({1000,2000,5000,10000})[v-8109]) end
 elseif act==8094 then cb(p,1)
 elseif act==8095 then position(pick(p,face(p,false),8054),UP)
 elseif act==8096 then sb(p)
 elseif act==8097 then move(pick(p,zone(p,G),8097),p,H,0,DOWN)
 elseif act==8098 then discard(p)
 elseif act==8099 then drop(p,pick(p,filter(units(p),function(c) return c~=vc(p) end),8099)) end
end
local function skills(p)
 local a={}
 for _,c in ipairs(rear(p)) do
  local n=code(c)
  if (n==989260394 and grade(vc(p))==3 and #face(p,true)>0 and not P[p].acted[c])
     or (n==978167515 and #threes(p)>(grade(vc(p))==3 and 2 or 1))
     or (n==982802590 and #soul(p)>=2) then a[#a+1]=c end
 end
 return a
end
local function useRearSkill(p,acts)
 local c=pick(p,acts,8424)
 local n=code(c)
 if n==989260394 then
  if cb(p,1) then activate(c) P[p].acted[c]=true add(vc(p),5000) end
 elseif n==978167515 then
  activate(c)
  reset(c) move(c,p,O,2,UP)
  local t=filter(rear(p),function(x) return grade(x)==3 end)
  add(pick(p,t,8045),10000)
 elseif n==982802590 and sb(p) and sb(p) then activate(c) add(c,5000) end
 refresh(p)
end
local function playOrder(p,c)
 P[p].order=true
 move(c,p,S,0,UP)
 activate(c)
 if code(c)==976092478 then
  cb(p,2) draw(p,2)
  if not check() then add(pick(p,units(p),8425),5000) end
  drop(p,c)
 else drop(p,c) say(p,8079) end
end
-- Keep field and hand selections in the native arena. The only optional
-- action list in the main phase is opened explicitly by selecting the VC.
local function fieldAction(p,cards,orders)
 local choices={vc(p)}
 for _,c in ipairs(cards) do choices[#choices+1]=c end
 for _,c in ipairs(orders) do choices[#choices+1]=c end
 for _,c in ipairs(rear(p)) do
  if opposite[index(c)] then choices[#choices+1]=c end
 end
 local s=P[p]
 local hint=turn==1 and 8443 or (s.energy and 8460+s.energy or 8444)
 local c=choose(p,choices,hint,0,1)[1]
 if not c then return "advance" end
 if c==vc(p) then return "skills" end
 if c:IsLocation(H) then
  if has(c,256) then playOrder(p,c) else call(p,c,nil,true) end
 else switchRows(p,c) end
 return "field"
end
local function main(p)
 local s=P[p]
 local actDone=false
 while not check() do
  local cards=filter(zone(p,H),function(c) return not has(c,257) and grade(c)<=grade(vc(p)) end)
  local orders=filter(zone(p,H),function(c)
   return not s.order and has(c,256) and grade(c)<=grade(vc(p)) and (code(c)~=976092478 or #face(p,true)>=2)
  end)
  local skill=code(vc(p))==900002001 and not actDone and grade(vc(1-p))>=3 and #soul(p)>0
  local energy=s.energy and s.energy>=7 and s.generatorDrawTurn~=turn
  local act
  if cpu[p] then
   local ai
   local open=filter(spaces(p),function(k) return not at(p,k) end)
   local needFront=not at(p,1) or not at(p,3)
   if #open>0 and hand(p)>1 then
    for _,c in ipairs(cards) do
     if normal(c) and not has(c,512) and (needFront or has(c,32)) and
      (not ai or (needFront and printed[c]>printed[ai])) then ai=c end
    end
   end
   local order=filter(orders,function(c) return code(c)==976092478 end)[1]
   if ai then call(p,ai)
   elseif order then playOrder(p,order)
   elseif skill then act=8064
   elseif energy then act=8024
   else return end
  else
   local action=fieldAction(p,cards,orders)
   if action=="advance" then return end
   if action=="skills" then
    local opts={}
    if skill then opts[#opts+1]=8064 end
    if #skills(p)>0 then opts[#opts+1]=8423 end
    if energy then opts[#opts+1]=8024 end
    opts[#opts+1]=8029
    opts[#opts+1]=turn==1 and 8027 or 8020
    opts[#opts+1]=8090
    act=options(p,s.energy and 8350+s.energy or 8445,opts)
   end
  end
  if act==8020 or act==8027 then return
  elseif act==8064 then
   actDone=true sb(p)
   activate(vc(p))
   local t=filter(units(p),function(c) return has(c,6144) end)
   for _,c in ipairs(choose(p,t,8071,2,2,function(x) return printed[x] end)) do add(c,5000) end
  elseif act==8024 and energy then
   s.generatorDrawTurn=turn
   activate(GENERATOR_ID)
   setEnergy(p,s.energy-7)
   draw(p)
  elseif act==8423 then useRearSkill(p,skills(p))
  elseif act==8029 then manual(p) end
 end
end

local function trigger(p,c,drive,source)
 local t=trig(c)
 if t==64 then return false end
 local amount=(info(c)[1]=='P' and not has(c,32768)) and 5000 or 10000
 local function best(x)
  if drive then return (x==source and 60 or x:IsPosition(UP) and 45 or 0)+(x:IsLocation(M) and 15 or 0) end
  return x==vc(p) and 100 or 0
 end
 local function target(id) return pick(p,units(p),id,best) end
 if t==1 then
  local x=target(8046)
  critical[x]=(critical[x] or 0)+1
 elseif t==2 then draw(p)
 elseif t==4 then
  for _,x in ipairs(zone(p,M)) do if x:GetSequence()~=4 then add(x,amount) end end
  return false
 elseif t==8 and #damage(p)>=#damage(1-p) and #damage(p)>0 then
  drop(p,pick(p,damage(p),8047,function(x) return x:IsFaceup() and 0 or 1 end))
 elseif t==16 then
  local x=pick(p,filter(units(p),function(u) return u~=vc(p) and u:IsPosition(REST) end),8048)
  if x then position(x,UP) end
 elseif t==32 then
  removeFaceUp(p,c) draw(p)
  if drive then
   add(target(8049),100000000)
   if code(c)==900002011 or code(c)==964429282 then add(target(8049),100000000) end
  else
   add(target(8045),10000)
   local t2=face(p,false)
   if #t2>0 then position(pick(p,t2,8054),UP) end
   P[p].overshield=P[p].overshield+1 say(p,8055)
  end
  return true
 end
 add(target(amount==5000 and 8056 or 8045),amount)
 return false
end
local function reveal(p,drive,attacker)
 local c=top(p)
 if not c then check() return end
 move(c,p,S,4,UP)
 if trig(c)==64 then Duel.Hint(VG_CHECK,p,code(c)) else activate(c) end
 if drive and grade(c)==3 then P[p].checkedThree=true end
 if not trigger(p,c,drive,attacker) then
  if drive then move(c,p,H,0,DOWN)
  else move(c,p,R,0,UP) end
 end
 Duel.SetLP(p,6-#damage(p))
 check()
end
local function shield(p,c)
 local n=c:GetTextDefense()
 if code(c)==961058418 and #threes(p)>=3 then n=n+5000 end
 if code(c)==953159202 and has(vc(p),131072) then n=n+5000 end
 if code(c)==900002006 and grade(vc(p))>=3 and has(vc(p),6144) then n=n+5000 end
 return n
end
-- M4 is one guardian group per player. Additional cards use M4's materials,
-- never the vanguard's soul. Detach them in reverse order before the host.
local function placeGuardian(p,group,c)
 move(c,p,#group==0 and M or O,4,UP)
 group[#group+1]=c
end
local function perfectGuard(p,c,t)
 local n=code(c)
 if n==933237932 and t~=vc(p) then return false end
 if n==980116769 and info(t)[5]~=info(c)[5] then return false end
 -- Conditional sentinels count the hand after the entire call.
 if has(c,65536) then
  activate(c)
  if hand(p)>=2 then discard(p) end
  return true
 end
 local cost=filter(zone(p,H),function(x) return n~=980116769 or info(x)[5]==info(c)[5] end)
 if #cost==0 or not ask(p,8042,true) then return false end
 drop(p,pick(p,cost,8014,discardScore))
 activate(c)
 if n==933237932 and #filter(zone(p,G),function(x) return code(x)==n end)>0 then
  local x=pick(p,face(p,false),8054)
  if x then position(x,UP) end
 end
 return true
end
local function guardBonus(p,c,t)
 local n=code(c)
 if n==917568995 and hand(p)>0 and ask(p,8477,false) then
  move(pick(p,zone(p,H),8478,discardScore),p,O,2,UP)
  activate(c)
  return 5000*(#soul(p)//3)
 elseif n==921688636 then
  local costs={}
  if #soul(p)>0 then costs[#costs+1]=8479 end
  if (P[p].energy or 0)>=2 then costs[#costs+1]=8480 end
  if #costs>0 then
   costs[#costs+1]=8481
   local cost=options(p,8482,costs)
   if cost==8481 then return 0 end
   if cost==8479 then sb(p) else setEnergy(p,P[p].energy-2) end
   activate(c)
   local opp=grade(vc(1-p))
   return (grade(vc(p))<opp or opp>=3) and 15000 or 10000
  end
 elseif n==973305460 then
  local spare,gb={},false
  for _,x in ipairs(zone(p,X)) do
   if has(x,1) and used[x] then gb=true end
   if has(x,2) and not used[x] then spare[#spare+1]=x end
  end
  local open=#spaces(p)-#rear(p)
  if gb and #spare>0 and open>0 and ask(p,8483,true) then
   local x=pick(p,spare,8484)
   used[x]=true position(x,UP)
   activate(c)
   return 5000*open
  end
 elseif n==980972997 and not cpu[p] then
  -- Equip gauges are not yet tracked.
  local r=filter(rear(p),function(x) return x~=t end)
  local cost=choose(p,r,8485,0,#r)
  if #cost>0 then
   for _,x in ipairs(cost) do drop(p,x) end
   activate(c)
   return 10000*#cost
  end
 end
 return 0
end
local function finishGuard(p,group)
 local retired={}
 for i=#group,1,-1 do
  local c=group[i]
  if has(c,2) then
   used[c]=true move(c,p,X,0,UP)
  elseif P[p].fmt=="D" and (has(c,4) or trig(c)==32) then
   reset(c)
   removeFaceUp(p,c)
  else
   drop(p,c)
   retired[#retired+1]=c
  end
 end
 -- Retirement AUTOs see the completed cleanup, including other guardians.
 for _,c in ipairs(retired) do
  local n=code(c)
  if (n==917865843 or n==982155959 or (n==953159202 and has(vc(p),131072))) and ask(p,8486,true) then
   activate(c)
   move(c,p,O,2,UP)
  end
 end
end
local function guards(p,t,atk,crit,two,group)
 local s=P[p]
 local need=atk-power(t)+1
 local risk=#damage(p)+crit
 local defend=need>0 and (risk>=5 or (risk>=3 and need<=10000))
 if s.overshield>0 and ask(p,8057,defend) then s.overshield=s.overshield-1 return 0,true end
 if s.protect>0 and hand(p)>0 and ask(p,8058,defend and risk>=5) then s.protect=s.protect-1 discard(p) return 0,true end
 local total,pg=0,false
 if grade(vc(p))>=3 and grade(vc(1-p))>=3 then
  local gs=filter(zone(p,X),function(c) return has(c,2) and not used[c] end)
  local spent=filter(zone(p,X),function(c) return has(c,2) and used[c] end)
  local heals=filter(zone(p,H),function(c) return trig(c)==8 end)
  if #spent<4 and #gs>0 and #heals>0 and ask(p,8086,defend and need>=10000) then
   local g=pick(p,gs,8087)
   drop(p,pick(p,heals,8088))
   placeGuardian(p,group,g)
   total=total+shield(p,g)+guardBonus(p,g,t)
  end
 end
 local candidates=filter(zone(p,H),function(c) return not has(c,257) and (shield(p,c)>0 or has(c,512) or two) end)
 local intercepts=filter(zone(p,M),function(c) return c:GetSequence()~=4 and c~=t and c~=vc(p) and has(c,64) end)
 local chosen={}
 if cpu[p] then
  if not defend then return total,false end
  local n=need-total
  if n>15000 and not two then
   for _,c in ipairs(candidates) do
    if has(c,512) and (has(c,65536) or hand(p)>1) and (code(c)~=933237932 or t==vc(p)) then
     chosen={c} n=0 break
    end
   end
  end
  for _,c in ipairs(intercepts) do if n>0 then chosen[#chosen+1]=c n=n-shield(p,c) end end
  table.sort(candidates,function(a,b) return shield(p,a)>shield(p,b) end)
  local hcount=0
  for _,c in ipairs(candidates) do
   if n>0 and shield(p,c)>0 then chosen[#chosen+1]=c hcount=hcount+1 n=n-shield(p,c) end
  end
  if n>0 or two and hcount==1 then chosen={} end
 else
  for _,x in ipairs(intercepts) do candidates[#candidates+1]=x end
  if #candidates>0 then
   if two then say(p,8072) end
   local delta=math.floor((need-total-1)/1000)+1
   local hint=delta<=0 and 8040 or delta>100 and 8041 or 8200+delta
   repeat
    chosen=choose(p,candidates,hint,0,#candidates)
    if not two or #filter(chosen,function(c) return c:IsLocation(H) end)~=1 then break end
    say(p,8072)
   until false
  end
 end
 -- Complete a simultaneous call before resolving its placement effects.
 for _,c in ipairs(chosen) do placeGuardian(p,group,c) end
 for _,c in ipairs(chosen) do
  total=total+shield(p,c)+guardBonus(p,c,t)
  if has(c,512) and not pg then pg=perfectGuard(p,c,t) end
 end
 return total,pg
end
local function attack(p,a,t)
 local q=1-p
 local k=index(a)
 local boost=k>0 and k<=3 and field(p,S,k) or nil
 local bonus,two,bounce=0,false,false
 position(a,REST)
 P[p].checkedThree=nil
 if code(a)==963528699 and a~=vc(p) and #face(p,true)>0 and ask(p,8426,true) and cb(p,1) then
  activate(a)
  bonus=bonus+5000
 end
 if boost and canBoost(boost) and boost:IsPosition(UP) and ask(p,8033,true) then
  position(boost,REST)
  if code(boost)==950788172 then activate(boost) add(boost,2000) end
  if a~=vc(p) and code(a)==900002005 and has(boost,4096) then activate(a) bonus=bonus+5000 end
  if code(boost)==900001003 and has(a,16384) then activate(boost) bonus=bonus+5000 end
  if a~=vc(p) and grade(vc(p))>=3 and (has(vc(p),4096) or code(vc(p))==code(a)) and #face(p,true)>0 then
   if code(boost)==900002008 and code(a)==900002005 and ask(p,8073,true) then
    two=cb(p,1)
    if two then activate(boost) end
   elseif code(boost)==900002009 and code(a)==900002006 and ask(p,8074,true) and cb(p,1) then
    activate(boost)
    add(boost,5000) bounce=true
   end
  end
 else boost=nil end
 local function ap() return power(a)+(boost and power(boost) or 0)+bonus end
 Duel.VgPower(a,ap())
 Duel.VgBattle(0,a,t)
 Duel.VgBattle(1)
 local group={}
 local def,pg=guards(q,t,ap(),1+(critical[a] or 0),two,group)
 Duel.VgPower(t,power(t)+def)
 if a==vc(p) then
  for i=1,has(a,16) and 3 or has(a,128) and 2 or 1 do
   reveal(p,true,a)
   if ended then return end
  end
 end
 Duel.VgPower(a,ap())
 if not pg and ap()>=power(t)+def then
  if t==vc(q) then
   for i=1,(has(a,8192) and 0 or 1)+(critical[a] or 0) do
    reveal(q,false)
    if ended then return end
   end
  else drop(q,t) end
 end
 -- Keep every guardian on GC through drive, hit and damage resolution.
 refresh(p) refresh(q)
 Duel.VgBattle(2)
 finishGuard(q,group)
 if boost and code(boost)==917568995 and ask(p,8487,false) then
  local back=ask(p,8488,true)
  activate(boost)
  for i=1,back and 1 or 2 do
   local c=top(p)
   if c then move(c,p,O,2,UP) end
   if check() then return end
  end
  if back then reset(boost) move(boost,p,H,0,DOWN) end
 end
 if bounce then reset(a) move(a,p,H,0,DOWN) end
 if code(vc(p))==924222925 and P[p].checkedThree and not P[p].acted[vc(p)] and hand(p)>0 then
  local t=rear(p)
  if #t>0 and ask(p,8427,true) then
   P[p].acted[vc(p)]=true
   discard(p)
   activate(vc(p))
   local c=pick(p,t,8428,function(x) return (x:IsLocation(M) and 50000 or 0)+(x:IsPosition(REST) and 100000 or 0)+printed[x] end)
   if c:IsPosition(REST) then position(c,UP) end
   add(c,10000)
  end
 end
 refresh(p) refresh(q)
end
local function battle(p)
 while not ended do
  local ready=filter(zone(p,M),function(c) return c:IsPosition(UP) end)
  if #ready==0 then return end
  local a=choose(p,ready,8446,0,1,function(c)
   if code(vc(p))==924222925 and #ready==#zone(p,M) then return c==vc(p) and 0 or 1 end
   return c==vc(p) and 1 or 0
  end)[1]
  if not a then return end
  local t=choose(p,zone(1-p,M),8447,0,1,function(c) return c==vc(1-p) and 1 or 0 end)[1]
  if t then attack(p,a,t) end
 end
end
-- Match the whole list because the deck editor may move ride cards into the main deck.
local function preset(cards)
 for _,d in ipairs(VGDecks) do
  if #cards==#d.main+#d.extra then
   local count={}
   for _,n in ipairs(d.main) do count[n]=(count[n] or 0)+1 end
   for _,n in ipairs(d.extra) do count[n]=(count[n] or 0)+1 end
   local same=true
   for _,c in ipairs(cards) do
    local n=code(c)
    if not count[n] or count[n]==0 then same=false break end
    count[n]=count[n]-1
   end
   if same then return d end
  end
 end
end
local function prepare(p)
 local all=zone(p,D|X)
 local formats,copies,rd,byType={},{},{},{}
 local triggers,heals,sentinels,ots,gs=0,0,0,0,0
 for _,c in ipairs(all) do
  local m=info(c)
  if not m then return 8320 end
  formats[m[1]]=true
  printed[c]=c:GetTextAttack()
  copies[m[4]]=(copies[m[4]] or 0)+1
  if copies[m[4]]>m[6] then return 8321 end
  if has(c,1) then gs=gs+1
  elseif trig(c)~=64 then
   triggers=triggers+1
   byType[trig(c)]=(byType[trig(c)] or 0)+1
   if trig(c)==8 then heals=heals+1 elseif trig(c)==32 then ots=ots+1 end
  end
  if has(c,4) then sentinels=sentinels+1 end
 end
 local fmt=formats.P and "P" or formats.V and "V" or "D"
 if #all-gs~=(fmt=="D" and 54 or 50) or gs>16 or (fmt=="V" and gs>0) then return 8322 end
 if triggers~=16 or heals>4 or ots>1 or sentinels>4 then return 8323 end
 if fmt=="D" and math.max(byType[1] or 0,byType[2] or 0,byType[4] or 0)>8 then return 8325 end
 P[p]={force={},protect=0,overshield=0,fmt=fmt,generator=fmt=="D"}
 local d=preset(all)
 for _,c in ipairs(all) do
  if has(c,1) then
   -- During a merged deck test the face-down attack marker routes a
   -- recovered G unit directly to its side of the board.
   if not c:IsLocation(X) then move(c,p,X,0,POS_FACEDOWN_ATTACK) end
  elseif c:IsLocation(X) then
   local g=grade(c)
   if fmt~="D" or rd[g] or g>3 or not normal(c) then return 8324 end
   rd[g]=c
  end
 end
 local starter
 if fmt=="D" then
  for g=0,3 do
   if not rd[g] then
    local t=filter(zone(p,D),function(c)
     return normal(c) and grade(c)==g and (not d or code(c)==d.extra[g+1])
    end)
    if #t==0 then return 8324 end
    rd[g]=d and t[1] or pick(p,t,8004+g)
    move(rd[g],p,X,0,DOWN)
   end
  end
  starter=rd[0]
 else
  local t=filter(zone(p,D),function(c) return grade(c)==0 and not has(c,256) and (not d or code(c)==d.starter) end)
  if #t==0 then return 8324 end
  starter=pick(p,t,8004,function(c) return normal(c) and 1 or 0 end)
 end
 -- The core keeps both reserves in X. Tag the G units after deck recovery,
 -- before the starter leaves. These tags follow the cards through stride.
 local gSlots=0
 for _,c in ipairs(zone(p,X)) do
  if has(c,1) then gSlots=gSlots | (1 << c:GetSequence()) end
 end
 Duel.Hint(VG_G_SLOTS,p,gSlots)
 if P[p].generator then Duel.Hint(VG_ENERGY,p,0) end
 move(starter,p,M,2,UP)
 Duel.SetLP(p,6)
 Duel.ShuffleDeck(p)
 return nil
end
local function mulligan(p)
 draw(p,5)
 local repl={}
 if cpu[p] then
  local kept={}
  for _,c in ipairs(zone(p,H)) do
   local g=grade(c)
   if trig(c)~=64 or (kept[g] and not has(c,512)) or g>3 then repl[#repl+1]=c
   else kept[g]=true end
  end
 else repl=choose(p,zone(p,H),8002,0,5) end
 if #repl>0 then
  for _,c in ipairs(repl) do move(c,p,D,1,DOWN) end
  draw(p,#repl)
  Duel.ShuffleDeck(p)
 end
end
local function menu()
 cpu[1]=true
 local fmt=options(0,8003,{8310,8311,8312})
 local choices={}
 for i,d in ipairs(VGDecks) do
  if fmt==(i<=6 and 8310 or i<=10 and 8311 or 8312) then choices[#choices+1]=8400+i end
 end
 for p=0,1 do
  local d=VGDecks[options(0,8008+p,choices)-8400]
  for _,n in ipairs(d.main) do Debug.AddCard(n,p,p,D,0,DOWN) end
  for _,n in ipairs(d.extra) do Debug.AddCard(n,p,p,X,0,DOWN) end
 end
 Debug.ReloadFieldEnd()
end
local function play()
 if VG_MENU then menu()
 elseif Duel.IsDuelType(DUEL_ATTACK_FIRST_TURN) or #zone(1,D|X)==0 then
  cpu[1]=true
  if #zone(1,D|X)==0 then
   for _,c in ipairs(zone(0,D|X)) do Debug.AddCard(code(c),1,1,c:GetLocation(),0,DOWN) end
   Debug.ReloadFieldEnd()
  end
 end
 for p=0,1 do
  local err=prepare(p)
  if err then say(0,err) finish(2,0xe3) return end
 end
 if cpu[1] then first=ask(0,8001,true) and 0 or 1 end
 mulligan(first) mulligan(1-first)
 active=first
 while not check() do
  local p=active
  turn=turn+1
  P[p].acted={}
  Duel.VgPhase(p,0)
  for _,c in ipairs(units(p)) do if c:IsPosition(REST) then position(c,UP) end end
  refresh(p)
  Duel.VgPhase(p,PHASE_DRAW)
  draw(p)
  if check() then break end
  Duel.VgPhase(p,PHASE_STANDBY)
  -- The crest must already be in play when the ride phase begins.
  if P[p].energy~=nil then
   activate(GENERATOR_ID)
   setEnergy(p,P[p].energy+3)
  end
  local g=grade(vc(p))
  rideStep(p)
  if check() then break end
  stride(p,g)
  Duel.VgPhase(p,PHASE_MAIN1)
  main(p)
  if check() then break end
  if turn>1 then
   Duel.VgPhase(p,PHASE_BATTLE_START)
   battle(p)
   if check() then break end
  end
  Duel.VgPhase(p,PHASE_END)
  unstride(p)
  P[p].order=nil P[p].persona=nil
  plus,critical={},{}
  active=1-p
  refresh(0) refresh(1)
 end
end
local startup=Effect.GlobalEffect()
startup:SetType(EFFECT_TYPE_FIELD|EFFECT_TYPE_CONTINUOUS)
startup:SetCode(EVENT_STARTUP)
startup:SetOperation(play)
Duel.RegisterEffect(startup,0)
