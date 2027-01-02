-- Full effects mode. The web game's engine (vanguard-engine/host.js) decides everything.
-- This file moves the real cards to match it and asks its questions with the native prompts.
-- proc_vanguard.lua hands over to it when VG_FULL is set. It never changes the normal mode.
Duel.LoadScript("vg_pool.lua")
if not VGDecks then Duel.LoadScript("vg_decks.lua") end
if not VGDecksFull then VGDecksFull={} pcall(Duel.LoadScript,"vg_decks_full.lua") end
local M,S,H,D,X,R,G,O=LOCATION_MZONE,LOCATION_SZONE,LOCATION_HAND,LOCATION_DECK,LOCATION_EXTRA,LOCATION_REMOVED,LOCATION_GRAVE,LOCATION_OVERLAY
local UP,DOWN=POS_FACEUP_ATTACK,POS_FACEDOWN_DEFENSE
local VG_G_SLOTS,VG_ACCEL,VG_ENERGY,VG_CHECK,VG_TEXT=210,211,212,213,214
local GENERATOR_ID=990390019
-- The Energy Generator is a real card once it lies in the crest zone. It needs an empty script, like the utility's own tokens.
if not c990390019 then
 c990390019={}
 setmetatable(c990390019,Card)
 c990390019.__tostring=Debug.CardToStringWrapper
 rawset(c990390019,"__index",c990390019)
 c990390019.initial_effect=function() end
end
local cpu=VG_CPU or {}
local C,W={},{} -- card and wanted place {player,location,sequence,position,power} by engine number
local active=0
local function code(c) return c:GetOriginalCode() end
local pileSwaps=0 -- deck <-> ride deck / G zone moves (should stay 0 at the start)
local function mv(c,p,l,s,pos) if (l==0x40 and c:IsLocation(0x01)) or (l==0x01 and c:IsLocation(0x40)) then pileSwaps=pileSwaps+1 end Duel.VgMove(c,p,l,s,pos) end
local function at(p,l,s) return Duel.GetFieldCard(p,l,s) end
local function list(g) local t={} if g then for c in aux.Next(g) do t[#t+1]=c end end return t end

-- Texts ---------------------------------------------------------------
local function text(p,id,s)
 Duel.Hint(VG_TEXT,p,(1<<56)|id)
 for i=1,#s,7 do
  local v=0
  for k=0,6 do v=v|((s:byte(i+k) or 0)<<(8*k)) end
  Duel.Hint(VG_TEXT,p,v)
 end
 Duel.Hint(VG_TEXT,p,2<<56)
 return id
end
-- One line for the fight log (client of 30 December 2026 or newer; older clients ignore it).
local function logline(s,card) for lp=0,(VG_ROOM and 1 or 0) do -- both fighters read the log in a room
 Duel.Hint(VG_TEXT,lp,(1<<56)|9399)
 for i=1,#s,7 do
  local v=0
  for k=0,6 do v=v|((s:byte(i+k) or 0)<<(8*k)) end
  Duel.Hint(VG_TEXT,lp,v)
 end
 Duel.Hint(VG_TEXT,lp,(3<<56)|(card or 0)) -- the card a click on the line shows
 end
end

-- Board ---------------------------------------------------------------
local function isAt(c,w)
 local h=c:GetOverlayTarget()
 if w[2]==O then return h~=nil and h:GetSequence()==w[3] and h:GetControler()==w[1] end
 if h or c:GetControler()~=w[1] or c:GetLocation()~=w[2] then return false end
 return (w[2]~=M and w[2]~=S) or c:GetSequence()==w[3]
end
-- To a pile. A unit on Accel circle 3 or later rests in the removed pile; the table is told its circle first.
local under={} -- Buddy Soul: the place each of those cards was last shown under
local pilePos={} -- which pile of the removed cards each card was last sent to (all four position bits and the pile bits)
local bornAt={} -- a crest made by an effect: the card that made it
local function toPile(c,w)
 if w[2]==R then pilePos[c]=w[4] end
 if bornAt[c] then
  local s=bornAt[c]
  bornAt[c]=nil
  local h=s:GetOverlayTarget() or s
  if h:GetLocation()~=0 then Duel.Hint(VG_ACCEL,w[1],(11<<56)|((h:GetControler()==w[1] and 1 or 0)<<48)|((h:GetLocation()&0xff)<<40)|((h:GetSequence()&0xff)<<32)) end
 end
 if w[2]==R and w[6] then Duel.Hint(VG_ACCEL,w[1],(3<<56)|(w[6]<<48)) end
 if w[2]==R and w[7] then Duel.Hint(VG_ACCEL,w[1],(10<<56)|(w[7]<<48)|(1<<47)) end
 under[c]=w[2]==R and w[7] or nil
 mv(c,w[1],w[2],0,w[4])
end
-- An empty circle to pass through: Accel or guardian for units, the check slot as a last resort.
local function free(p)
 for _,s in ipairs{0,4} do if not at(p,M,s) then return M,s end end
 for _,s in ipairs{4,0} do if not at(p,S,s) then return S,s end end
end
local function aside(c,p) local l,s=free(p) if l then mv(c,p,l,s,UP) return true end end
local function number(c) for i,x in pairs(C) do if x==c then return i end end end
local function spread(c) return list(c:GetOverlayGroup()) end
-- Everything under a card follows its own wanted place before the card itself moves.
local function empty(host,newHost)
 for _,u in ipairs(spread(host)) do if u~=newHost then
  local w=W[number(u)]
  if newHost and w[2]==O then mv(u,newHost:GetControler(),O,newHost:GetSequence(),UP)
  elseif w[2]==M or w[2]==S or w[2]==O then mv(u,w[1],G,0,UP)
  else toPile(u,w) end
 end end
end
local function changeHost(p,s)
 local old,new=at(p,M,s),nil
 for i,w in pairs(W) do if w[1]==p and w[2]==M and w[3]==s then new=C[i] end end
 if not old or old==new then return end
 if new then
  if #spread(new)>0 then empty(new) end
  if new:GetOverlayTarget() or not (new:IsLocation(M) and new:GetControler()==p and (new:GetSequence()==0 or new:GetSequence()==4)) then
   local spot
   for _,q in ipairs{0,4} do if not at(p,M,q) then spot=q break end end
   if not spot then local x=at(p,M,0) empty(x) aside(x,p) spot=0 end
   if s==2 then Duel.Hint(VG_ACCEL,p,(7<<56)|(spot<<48)) end -- a ride: the table shows it flying to the VC
   mv(new,p,M,spot,UP)
  elseif s==2 then Duel.Hint(VG_ACCEL,p,(7<<56)|(new:GetSequence()<<48)|1) end
  empty(old,new)
  local w=W[number(old)]
  if w[2]==O and w[3]==s then mv(old,p,O,new:GetSequence(),UP)
  elseif w[2]==M or w[2]==S or w[2]==O then aside(old,p)
  else toPile(old,w) end
  mv(new,p,M,s,UP)
 else empty(old) end
end
local shown,stale={},false -- power last given to each card; true when the screen has to read the units again
local function place(st)
 local todo={}
 for _,x in ipairs(st.c) do
  W[x[1]]={x[2],x[3],x[4],x[5],x[6],x[7],x[8]}
  if not isAt(C[x[1]],W[x[1]]) then todo[#todo+1]=x[1] end
 end
 if #todo>0 then for p=0,1 do changeHost(p,2) changeHost(p,4) end end
 local function pending(f)
  for _,i in ipairs(todo) do local w=W[i] if not isAt(C[i],w) then f(C[i],w) end end
 end
 -- What belongs to a unit (w[7]) comes after its unit, unless it still lies on a circle itself.
 pending(function(c,w) if w[2]~=M and w[2]~=S and w[2]~=O and not (w[7] and not c:IsLocation(M+S)) then
  if #spread(c)>0 then empty(c) end
  toPile(c,w)
 end end)
 for pass=1,8 do
  local left=false
  pending(function(c,w) if w[2]==M or w[2]==S then
   local o=at(w[1],w[2],w[3])
   if #spread(c)>0 then empty(c) end
   if not o then mv(c,w[1],w[2],w[3],w[4])
   else
    left=true
    if pass>1 then if #spread(o)>0 then empty(o) end aside(o,w[1]) end
   end
  end end)
  if not left then break end
 end
 pending(function(c,w) if w[7] and w[2]==R then if #spread(c)>0 then empty(c) end toPile(c,w) end end)
 pending(function(c,w) if w[2]==O and at(w[1],M,w[3]) then mv(c,w[1],O,w[3],UP) end end)
 for _,x in ipairs(st.c) do
  local c,w=C[x[1]],W[x[1]]
  local l=w[2]
  -- G zone cards turn face up and down in place (X), like damage (R).
  if (l==M or l==S or l==R or (l==X and (w[3]==1 or w[4]==1))) and isAt(c,w) then
   if c:GetPosition()~=(w[4]&15) or (l==R and pilePos[c] and pilePos[c]~=w[4]) then Duel.VgPosition(c,w[4]) end
   if l==R then pilePos[c]=w[4] end
   if l==R and under[c]~=w[7] then under[c]=w[7] Duel.Hint(VG_ACCEL,w[1],(10<<56)|((w[7] or 255)<<48)|((c:GetSequence()&0xfff)<<32)) end
   if l~=R then
    Duel.VgPower(c,w[5])
    if (l==M or l==S) and shown[x[1]]~=w[5] then stale=true end
    shown[x[1]]=(l==M or l==S) and w[5] or nil
   end
  end
 end
 if VG_CHECKED then for i,w in pairs(W) do if not isAt(C[i],w) then
  VG_CHECKED=VG_CHECKED+1
  if VG_CHECKED<6 then Debug.Message("MISPLACED "..code(C[i]).." wanted "..table.concat(w,",").." is "..C[i]:GetControler()..","..C[i]:GetLocation()..","..C[i]:GetSequence()) end
 end end end
end
local gSent={}
local function gzone(moved)
 for p=0,1 do
  local m=0
  local ride=0
  for i,w in pairs(W) do
   local c=C[i]
   if w[1]==p and w[2]==X and c:IsLocation(X) and c:GetControler()==p then
    if w[3]==1 then m=m|(1<<c:GetSequence()) else ride=ride|(1<<c:GetSequence()) end
   end
  end
  -- G units the engine has not named yet still belong to the G zone (no jumping to the ride deck and back).
  for _,c in ipairs(list(Duel.GetFieldGroup(p,X,0))) do
   local b=1<<c:GetSequence()
   if c:GetOriginalType()&0x40~=0 and ride&b==0 then m=m|b end
  end
  if gSent[p]~=m or (moved and m~=0) then gSent[p]=m Duel.Hint(VG_G_SLOTS,p,m) end
 end
end
-- Accel circles: how many, and for 3 and later their gift, unit, power and stand or rest. Both fighters get it.
local nacc={}
local function accel(p,t)
 nacc[p]=math.min(t[1],2)
 if t[1]>2 then Duel.Hint(VG_ACCEL,p,(5<<56)|(t[1]<<48)) end
 for k=2,#t do
  local x=t[k]
  local c=C[x[3]]
  local d=(1<<56)|(x[1]<<48)|(x[2]<<46)|(x[5]<<45)|(x[4]&0xffffffff)
  if c and c:IsLocation(R) and c:GetControler()==p then d=d|(1<<44)|((c:GetSequence()&0xfff)<<32) end
  Duel.Hint(VG_ACCEL,p,d)
 end
 Duel.Hint(VG_ACCEL,p,math.min(t[1],2)) -- last: older clients know only this one
end
-- Cards from the ride deck: a mark on them wherever they lie (hint kind 15: place * 4 + block of 48 cards, one bit per card).
-- Kind 17 in the same way: orders of the order zone that are at rest.
local rides,marksSent={},{[15]={},[17]={}}
local resting={}
local function sendMarks(kind,cards)
 local was=marksSent[kind]
 local now={}
 for _,i in ipairs(cards) do
  local c=C[i]
  local l,h=c:GetLocation(),c
  local z=l==H and 1 or l==M and 2 or l==S and 3 or l==G and 4 or l==R and 5 or nil
  if not z and l&O~=0 then h=c:GetOverlayTarget() if h and h:IsLocation(M) and h:GetSequence()==2 then z=6 end end
  if z then
   local s=c:GetSequence()
   local k=h:GetControler()*64+z*4+s//48
   local t=now[k] or {0,''}
   now[k]=t
   t[1]=t[1]|(1<<(s%48)) t[2]=t[2]..i..'@'..s..' '
  end
 end
 local sent={}
 for k,t in pairs(now) do if was[k]~=t[2] then sent[k//64]=true Duel.Hint(VG_ACCEL,k//64,(kind<<56)|((k%64)<<48)|t[1]) end end
 for k in pairs(was) do if not now[k] then sent[k//64]=true Duel.Hint(VG_ACCEL,k//64,(kind<<56)|((k%64)<<48)) end end
 marksSent[kind]={}
 for k,t in pairs(now) do marksSent[kind][k]=t[2] end
 for p in pairs(sent) do Duel.Hint(VG_ACCEL,p,nacc[p] or 0) end -- older programs read every hint as a number of circles
end
local fighting=false
local gb={-1,-1}
local function step(st)
 if st.su then Duel.Hint(VG_ACCEL,0,13<<56) for p=0,1 do Duel.Hint(VG_ACCEL,p,nacc[p] or 0) end end -- "Stand up, Vanguard!"
 if st.lg then for n,m in ipairs(st.lg) do logline(m,st.lc and st.lc[n]) end end
 if st.be and fighting then Duel.VgBattle(2) fighting=false end
 if st.t then active=st.t Duel.VgPhase(st.t,0) end
 -- Whose turn it is and the Generation Break of each fighter (older programs skip the kind).
 if st.gb then gb=st.gb end
 if st.t or st.gb then
  for p=0,1 do Duel.Hint(VG_ACCEL,p,(16<<56)|((gb[p+1]>=0 and gb[p+1]+1 or 0)<<48)|(active==p and 1 or 0)) end
  for p=0,1 do Duel.Hint(VG_ACCEL,p,nacc[p] or 0) end
 end
 if st.ph then Duel.VgPhase(active,st.ph) end
 -- An effect starts: the card's activation blip with its sound (30 frames), before anything moves.
 if st.fx then for _,x in ipairs(st.fx) do Duel.Hint(HINT_CARD,x[1],x[2]) end end
 -- A double-sided card (Neon Gyze): back up on its pile first, so the other side turns up on the way to its new place.
 for _,x in ipairs(st.fl or {}) do local c=C[x[1]] if c then if c:IsLocation(X) then Duel.VgPosition(c,8) end c:Recreate(x[2]) end end
 for _,x in ipairs(st.bo or {}) do if C[x[1]] and C[x[2]] then bornAt[C[x[1]]]=C[x[2]] end end
 place(st)
 for p=0,1 do
  if st['mk'..p] then
   for _,m in ipairs(st['mk'..p]) do Duel.Hint(VG_ACCEL,p,(6<<56)|(m[1]<<48)|m[2]) end
   nacc[p]=nacc[p] or 0
   if not st['ac'..p] then Duel.Hint(VG_ACCEL,p,nacc[p]) end -- older clients read every hint as a number of circles
  end
  if st['ac'..p] then accel(p,st['ac'..p]) end
  if st['ah'..p] then Duel.Hint(VG_ACCEL,p,(4<<56)|(st['ah'..p]<<48)) end
 end
 -- Critical, shield and (for orders standing as units) power of the units. Older programs do not know these kinds and skip them.
 if st.cr then
  for _,x in ipairs(st.cr) do
   local c,w=C[x[1]],W[x[1]]
   local l,spot=w and w[2]
   if l==M then spot=w[3] elseif l==S then spot=8+w[3] elseif l==R and w[6] then spot=64+w[6] end
   if spot and isAt(c,w) then
    Duel.Hint(VG_ACCEL,w[1],(9<<56)|(spot<<48)|((x[6] or 0)<<32)|x[4]) -- the power first: critical and shield make the numbers visible
    Duel.Hint(VG_ACCEL,w[1],(8<<56)|(spot<<48)|(math.min(x[2],255)<<40)|(x[5]<<32)|x[3])
   end
  end
  for p=0,1 do Duel.Hint(VG_ACCEL,p,nacc[p] or 0) end
 end
 -- Guardians: the shield of each, and the defence of the unit they stand for (older programs skip the kind).
 for p=0,1 do
  local t=st['gs'..p]
  if t then
   Duel.Hint(VG_ACCEL,p,(14<<56)|(255<<48)|((t[1] or 255)<<40)|(t[2] or 0))
   for n=3,#t do
    local c=C[t[n][1]]
    local h=c and c:GetOverlayTarget()
    if h and h:IsLocation(M) and h:GetSequence()==4 and h:GetControler()==p then Duel.Hint(VG_ACCEL,p,(14<<56)|((c:GetSequence()+1)<<48)|(t[n][3]<<32)|t[n][2])
    elseif c and isAt(c,{p,M,4,1}) then Duel.Hint(VG_ACCEL,p,(14<<56)|(t[n][3]<<32)|t[n][2]) end
   end
   for q=0,1 do Duel.Hint(VG_ACCEL,q,nacc[q] or 0) end
  end
 end
 -- The hover boxes: text 8500 + 128 * fighter + place for a unit, 8760 + fighter for the fighter (older programs skip these numbers).
 if st.wh then for lp=0,(VG_ROOM and 1 or 0) do for _,x in ipairs(st.wh) do text(lp,x[1],x[2]) end end end
 if stale and Duel.VgRefresh then Duel.VgRefresh(0,nacc[0] or 0) end
 stale=false
 gzone(#st.c>0)
 for _,i in ipairs(st.rd or {}) do rides[#rides+1]=i end
 sendMarks(15,rides)
 if st.oz then resting=st.oz end
 sendMarks(17,resting)
 -- Cards shown on their way to the hand (and every ticket or gift): face up for both fighters for 1.5 seconds, then the back again.
 if st.rv then
  for p=0,1 do
   local t={}
   for _,i in ipairs(st.rv) do if C[i] and C[i]:IsLocation(H) and C[i]:GetControler()==p then t[#t+1]=C[i] end end
   if #t>0 then Duel.ConfirmCards(1-p,Group.CreateGroup(table.unpack(t))) end
  end
 end
 -- A card revealed from the ride deck or the G zone: it turns over on the pile and back again, for both fighters.
 if st.rr then
  local t={}
  for _,i in ipairs(st.rr) do if C[i] and C[i]:IsLocation(X) then t[#t+1]=C[i] end end
  for p=0,(VG_ROOM and 1 or 0) do if #t>0 then Duel.ConfirmCards(p,Group.CreateGroup(table.unpack(t))) end end -- online each fighter gets their own; on one PC once is enough
 end
 -- Cards a skill reveals from the deck: the program's own window (a single card turns over on the deck), for both fighters.
 if st.lo then
  local t={}
  for _,i in ipairs(st.lo) do if C[i] and C[i]:IsLocation(D) then t[#t+1]=C[i] end end
  if #t>0 then for p=0,(VG_ROOM and 1 or 0) do Duel.ConfirmCards(p,Group.CreateGroup(table.unpack(t))) end end
 end
 if st.sh then for _,p in ipairs(st.sh) do Duel.ShuffleDeck(p) end end -- the shuffle animation (the engine has the real order)
 if st.en then for p=0,1 do if st.en[p+1]>=0 then Duel.Hint(VG_ENERGY,p,st.en[p+1]) end end end
 if st.ck then Duel.Hint(VG_CHECK,st.ck[1],st.ck[2]|((st.ck[3] or 0)<<32)) Duel.Hint(HINT_ZONE,st.ck[1],0) end
 if st.ba then
  local a,b=C[st.ba[1]],C[st.ba[2]]
  if a:IsOnField() and b:IsOnField() then Duel.VgBattle(0,a,b) Duel.VgBattle(1) fighting=true end
 end
 for p=0,1 do
  local n=0
  for _,w in pairs(W) do if w[1]==p and w[2]==R and (w[4]==1 or w[4]==8) then n=n+1 end end
  if Duel.GetLP(p)~=math.max(0,6-n) then Duel.SetLP(p,math.max(0,6-n)) end
 end
end
-- New engine cards take a matching unused card, or become a token.
local spare={}
-- A card that is in both the deck and the ride deck (same number) must be matched to the copy that
-- already lies where the engine wants it; otherwise the copies swap places when the fight starts.
local function bind(cards,steps)
 local want={}
 for _,st in ipairs(steps or {}) do for _,x in ipairs(st.c or {}) do if not want[x[1]] then want[x[1]]=x[3] end end end
 for _,x in ipairs(cards) do
  local n=x[1]
  local t=spare[x[2]][n]
  if t and #t>0 then
   local k=#t
   local inX=want[#C+1]==X
   for j=#t,1,-1 do if t[j]:IsLocation(X)==inX then k=j break end end
   C[#C+1]=table.remove(t,k)
  else C[#C+1]=Duel.CreateToken(x[2],n) end
 end
end

-- Questions -----------------------------------------------------------
local function select(p,idx,hint,min,max)
 local cards={}
 for _,i in ipairs(idx) do cards[#cards+1]=C[i] end
 Duel.Hint(HINT_SELECTMSG,p,hint)
 return list(Group.CreateGroup(table.unpack(cards)):Select(p,min,max,nil))
end
local function option(p,title,labels)
 local ids={}
 for i,s in ipairs(labels) do ids[i]=type(s)=="number" and s or text(p,9000+i,s) end
 Duel.Hint(HINT_SELECTMSG,p,type(title)=="number" and title or text(p,9000,title))
 return 1+Duel.SelectOption(p,false,table.unpack(ids))
end
local function onTable(i) local c=C[i] return c and (c:IsLocation(H) or ((c:IsLocation(M) or c:IsLocation(S)) and not c:GetOverlayTarget()) or (c:IsLocation(R) and W[i] and W[i][6])) end
local function fieldBit(k) if k==9 then return 1<<5 end return 1<<(k<5 and k or k+3) end -- 0 = Accel left, 9 = Accel right
local function circle(p,keys,title,must) -- must: no way out, so the vanguard is not lit as "cancel"
 -- Accel circles 3 and later (keys 10+) stand in their own window. The question is an option list; the
 -- hints before it tell the game which circle each option is, so it is answered on the board or in that window.
 local more={}
 for n,k in ipairs(keys) do if k>=10 then more[#more+1]=n end end
 if #more>0 then
  local names={[0]="Accel circle 1","Front left","Vanguard","Front right",[6]="Back left",[7]="Back center",[8]="Back right",[9]="Accel circle 2"}
  local labels={}
  local function link(o,place) Duel.Hint(VG_ACCEL,p,(2<<56)|((o-1)<<8)|place) end
  for n,k in ipairs(keys) do
   labels[n]=k>=10 and "Accel circle "..(k-7) or names[k] or "Circle"
   if k>=10 then link(n,64+k-7) else link(n,k==9 and 5 or k<5 and k or k+3) end
  end
  if not must then labels[#labels+1]="Cancel" link(#labels,2) link(#labels,255) end
  local o=option(p,title or 8440,labels)
  if not must and o==#labels then return nil end
  return o
 end
 local mask=must and 0 or fieldBit(2) -- the vanguard cancels
 for _,k in ipairs(keys) do if k<10 then mask=mask|fieldBit(k) end end
 Duel.Hint(HINT_SELECTMSG,p,title or 8440)
 local got=Duel.SelectFieldZone(p,1,M|S,0,(~mask)&0xffffffff)
 for n,k in ipairs(keys) do if k<10 and got==fieldBit(k) then return n end end
end
local function view(q) if q.cv then Duel.Hint(VG_TEXT,q.p,(9<<56)|q.cv) end return q.cv end -- the card the question is about, above the buttons
local function choose(q)
 if q.z then
  for _=1,20 do local k=circle(q.p,q.z,text(q.p,9000,q.t),true) if k then return {k} end end
  return {1}
 end
 local seen,plain={},true
 for _,x in ipairs(q.i) do
  if x[1]==0 or seen[x[1]] or not C[x[1]]:GetLocation() or C[x[1]]:GetLocation()==0 then plain=false end
  seen[x[1]]=true
 end
 if plain then
  local idx={}
  for _,x in ipairs(q.i) do idx[#idx+1]=x[1] end
  local r={}
  for _,c in ipairs(select(q.p,idx,text(q.p,9000,q.t),q.min,q.max)) do
   for n,x in ipairs(q.i) do if C[x[1]]==c then r[#r+1]=n end end
  end
  return r
 end
 local r,left={},{}
 for n in ipairs(q.i) do left[#left+1]=n end
 while #r<q.max and #left>0 do
  local names={}
  for k,n in ipairs(left) do names[k]=q.i[n][2] end
  if #r>=q.min then names[#names+1]=#r>0 and "That is all" or "No, choose nothing" end
  view(q)
  local k=option(q.p,q.t,names)
  if not left[k] then break end
  r[#r+1]=table.remove(left,k)
 end
 return r
end
local function ride(q)
 -- Click the card itself (hand, or the ride deck pile); finishing without a card means no ride.
 local idx,seen,plain={},{},true
 for _,x in ipairs(q.i) do
  if x[1]==0 or seen[x[1]] or not C[x[1]] then plain=false else seen[x[1]]=true idx[#idx+1]=x[1] end
 end
 if plain and #idx>0 then
  local c=select(q.p,idx,8011,0,1)[1]
  if not c then return {0} end
  for n,x in ipairs(q.i) do if C[x[1]]==c then return {n} end end
  return {0}
 end
 local label={8015}
 for _,x in ipairs(q.i) do label[#label+1]=x[2] end
 return {option(q.p,8011,label)-1}
end
-- Cards with something to do are clicked where they are: hand, circles, crest zone; the drop, damage zone, soul, bind zone,
-- order zone and G zone light up and offer View / Activate. The vanguard opens its own menu; what belongs to no zone of the
-- board is listed there too. Finishing without a card (right click) asks first, then ends the phase.
local function onCrest(i) local w=W[i] return w and w[2]==R and w[4]&0x80~=0 and C[i]:IsLocation(R) end
local function inZone(i,p,vc)
 if onTable(i) or onCrest(i) then return true end
 local c,w=C[i],W[i]
 if not c or not w or w[1]~=p then return false end
 return c:IsLocation(G) or c:IsLocation(R) or c:IsLocation(X) or (vc and c:GetOverlayTarget()==vc)
end
-- Cards that cannot be used now and the reason; a click on one shows it. Every reason is sent once.
local function blocked(p,l,clear)
 if clear then Duel.Hint(VG_TEXT,p,8<<56) end
 local id,n={},0
 for _,x in ipairs(l or {}) do
  local c=C[x[1]]
  if c and (id[x[2]] or n<8) then
   if not id[x[2]] then n=n+1 id[x[2]]=text(p,9380+n,x[2]) end
   Duel.Hint(VG_TEXT,p,(8<<56)|((c:GetLocation()&0xff)<<40)|((c:GetSequence()&0xff)<<32)|id[x[2]])
  end
 end
end
local function main(q)
 local p=q.p
 local vc=at(p,M,2)
 while true do
  local of,idx={},{}
  local other={}
  for n,x in ipairs(q.i) do
   if x[1]~=0 and inZone(x[1],p,vc) and C[x[1]]~=vc then
    if not of[x[1]] then of[x[1]]={} idx[#idx+1]=x[1] end
    table.insert(of[x[1]],n)
   else other[#other+1]=n end
  end
  idx[#idx+1]=number(vc)
  blocked(p,q.bl,true)
  local c=select(p,idx,8444,0,1)[1]
  if not c and Duel.SelectYesNo(p,text(p,9000,q.e or "Go to the battle phase?")) then return {0} end
  local n
  if not c then -- keep playing
  elseif c==vc then
   local label={}
   for k,m in ipairs(other) do label[k]=q.i[m][2] end
   label[#label+1]=8020 label[#label+1]=8090
   local k=option(p,8445,label)
   if k==#label-1 then return {0} end
   n=other[k]
  else
   local t=of[number(c)]
   n=t[1]
   if #t>1 or q.i[n].o then -- an order is never played by one click
    local label={}
    for k,m in ipairs(t) do label[k]=q.i[m][2] end
    label[#label+1]=8090
    n=t[option(p,8445,label)]
   end
  end
  if n then
   if not q.i[n].w then return {n} end
   local k=circle(p,q.i[n].w)
   if k then return {n,k} end
  end
 end
end
local function battle(q)
 while true do
  local idx={}
  for _,x in ipairs(q.i) do idx[#idx+1]=x[1] end
  local a=select(q.p,idx,8446,0,1)[1]
  if not a then return {0} end
  for n,x in ipairs(q.i) do if C[x[1]]==a then
   -- The boost comes first, then the target. Leaving the target question starts over.
   local boost,to=0,x.w
   for j,b in ipairs(x.b or {}) do
    if Duel.SelectYesNo(q.p,text(q.p,9000,b[1])) then
     boost=j
     if b.v>0 then to={x.w[b.v]} end -- this one only boosts attacks on the vanguard
     break
    end
   end
   local t=select(q.p,to,8447,0,1)[1]
   if t then for k,i in ipairs(x.w) do if C[i]==t then return {n,k,boost} end end end
  end end
 end
end
local function guard(q)
 local idx={}
 for _,x in ipairs(q.i) do idx[#idx+1]=x[1] end
 -- Numbers for the guard panel (client of 30 December 2026 or newer; older clients end an unknown text with them).
 if q.atk then
  Duel.Hint(VG_TEXT,q.p,(4<<56)|(q.drv<<48)|(q.crit<<40)|q.atk)
  Duel.Hint(VG_TEXT,q.p,(5<<56)|(q.gc<<48)|(q.nh<<47)|q.def)
  for n,k in ipairs(q.mt or {}) do
   if k>=0 and k<64 then Duel.Hint(VG_TEXT,q.p,(10<<56)|((n==q.mn and 1 or 0)<<16)|(n<<8)|(k>=10 and 64+k-7 or k==9 and 5 or k>=6 and k+3 or k)) end
  end
  for _,x in ipairs(q.i) do
   local c=C[x[1]]
   Duel.Hint(VG_TEXT,q.p,(6<<56)|(x.f<<48)|((c:GetLocation()&0xff)<<40)|((c:GetSequence()&0xff)<<32)|math.min(x.s,0x7fffffff))
   if x.b>0 then Duel.Hint(VG_TEXT,q.p,(7<<56)|x.b) end
  end
  blocked(q.p,q.bl)
 end
 local r={}
 for _,c in ipairs(select(q.p,idx,text(q.p,9000,q.t),0,#idx)) do
  for n,x in ipairs(q.i) do if C[x[1]]==c then r[#r+1]=n end end
 end
 return r
end
local ask={choose=choose,ride=ride,main=main,battle=battle,guard=guard,
 confirm=function(q) if view(q) then return {option(q.p,q.t,{"Yes","No"})==1 and 1 or 0} end return {Duel.SelectYesNo(q.p,text(q.p,9000,q.t)) and 1 or 0} end}

-- Fight ---------------------------------------------------------------
local starter={}
-- No format menu: the fighter picks one of the decks saved in the Decks screen; the engine reads the format off
-- the deck's cards and runs that format's rules. The CPU gets a deck of the same format.
local function savedMenu()
 local ok,s=pcall(Duel.VgLink,"decks")
 local r=ok and s and load("return "..s,"decks","t",{})
 r=r and r()
 local all={}
 for _,d in ipairs(r and r.decks or {}) do all[#all+1]={name=d.n,fmt=d.f,main=d.m,extra=d.x,starter=0} end
 for _,d in ipairs(VGDecksFull) do all[#all+1]={name=d.name,fmt="Premium",main=d.main,extra=d.extra,starter=d.starter} end
 if #all==0 then return false end
 local fmt
 for p=0,1 do
  local ids,ds={},{}
  for _,d in ipairs(all) do if (not fmt or d.fmt==fmt) and #ids<300 then
   ids[#ids+1]=text(0,9000+#ids+1,(p==0 and "["..d.fmt.."] " or "")..d.name) ds[#ds+1]=d
  end end
  Duel.Hint(HINT_SELECTMSG,0,8008+p)
  local d=ds[1+Duel.SelectOption(0,false,table.unpack(ids))]
  fmt=d.fmt
  starter[p]=d.starter
  for _,n in ipairs(d.main) do Debug.AddCard(n,p,p,D,0,DOWN) end
  for _,n in ipairs(d.extra) do Debug.AddCard(n,p,p,X,0,DOWN) end
 end
 Debug.ReloadFieldEnd()
 return true
end
local function menu()
 cpu[1]=not VG_TWO -- the test runner can answer for both fighters
 if VG_AUTO then -- a test fight without anyone at the screen: both decks given, both fighters play by themselves
  cpu[0]=not VG_HAND cpu[1]=true -- VG_HAND: the test hand of the program clicks for the first fighter
  for p=0,1 do
   local d=VG_AUTO[p+1]
   starter[p]=d.starter
   for _,n in ipairs(d.main) do Debug.AddCard(n,p,p,D,0,DOWN) end
   for _,n in ipairs(d.extra) do Debug.AddCard(n,p,p,X,0,DOWN) end
  end
  Debug.ReloadFieldEnd()
  return
 end
 if not VG_CHECKED and savedMenu() then return end -- the test runner keeps the numbered deck menu below
 for p=0,1 do
  local fmt
  if p==0 then fmt=8310+Duel.SelectOption(0,false,8310,8311,8312) VG_FORMAT=fmt else fmt=VG_FORMAT end
  local ids,ds={},{}
  for i,d in ipairs(VGDecks) do if i<=12 and fmt==(i<=6 and 8310 or i<=10 and 8311 or 8312) then ids[#ids+1]=8400+i ds[#ds+1]=d end end
  -- The extra decks carry their own names, sent as prompt texts (no strings.conf entry needed).
  if fmt==8312 then for _,d in ipairs(VGDecksFull) do ids[#ids+1]=text(0,9000+#ids+1,d.name) ds[#ds+1]=d end end
  Duel.Hint(HINT_SELECTMSG,0,8008+p)
  local d=ds[1+Duel.SelectOption(0,false,table.unpack(ids))]
  starter[p]=d.starter
  for _,n in ipairs(d.main) do Debug.AddCard(n,p,p,D,0,DOWN) end
  for _,n in ipairs(d.extra) do Debug.AddCard(n,p,p,X,0,DOWN) end
 end
 Debug.ReloadFieldEnd()
end
local function problem(why)
 text(0,9000,why)
 Duel.Hint(HINT_MESSAGE,0,9000)
 Duel.Win(2,0xe3)
end
local function play()
 local room=not VG_MENU
 VG_ROOM=room
 if VG_MENU then menu()
 else
  -- Room fight: the decks are already on the table; an "[AI]" fighter is played by the rules engine.
  cpu[0]=Duel.IsDuelType(0x4000000000) cpu[1]=Duel.IsDuelType(0x8000000000)
 end
 -- Mark the G units at once, so the G zone never shows in the ride deck first (type bit 0x40 = G unit).
 for p=0,1 do
  local m=0
  for _,c in ipairs(list(Duel.GetFieldGroup(p,X,0))) do if c:GetOriginalType()&0x40~=0 then m=m|(1<<c:GetSequence()) end end
  if m~=0 then gSent[p]=m Duel.Hint(VG_G_SLOTS,p,m) end
 end
 -- First vanguard: a deck without a ride deck (V Premium, Premium) starts with the first grade 0 normal unit of the
 -- deck list (Edis, 2026-12-30: no question before the fight). The client loads a room's list from the end, so there
 -- the first card has the highest place; a deck of the solo menu is laid down from the start.
 for p=0,1 do if not starter[p] or starter[p]==0 then
  local hasRide,best=false,nil
  for _,c in ipairs(list(Duel.GetFieldGroup(p,X,0))) do if c:GetOriginalType()&0x40==0 and c:GetOriginalLevel()&0xff==0 then hasRide=true end end
  if not hasRide then
   for _,c in ipairs(list(Duel.GetFieldGroup(p,D,0))) do
    if c:GetOriginalType()&0x1001==1 and c:GetOriginalLevel()&0xff==0 then
     local s=c:GetSequence()
     if not best or (room and s>best:GetSequence()) or (not room and s<best:GetSequence()) then best=c end
    end
   end
   if best then starter[p]=code(best) end
  end
 end end
 local line="init "..Duel.GetRandomNumber(1,0x7fffffff).." "..(cpu[0] and 1 or 0).." "..(cpu[1] and 1 or 0).." "..(room and 1 or 0)
 for p=0,1 do
  local part={[D]={},[X]={}}
  spare[p]={}
  for _,c in ipairs(list(Duel.GetFieldGroup(p,D|X,0))) do
   local n=code(c)
   table.insert(part[c:GetLocation()],n)
   spare[p][n]=spare[p][n] or {}
   table.insert(spare[p][n],c)
  end
  line=line.."|"..table.concat(part[D]," ").."|"..table.concat(part[X]," ")
 end
 line=line.."|"..(starter[0] or 0).."|"..(starter[1] or 0)
 for p=0,1 do Duel.SetLP(p,6) end
 while true do
  local s,late=Duel.VgLink(line)
  local r=s and load("return "..s,"engine","t",{})
  r=r and r()
  if late then problem("The rules engine did not answer in time, so a card skill may be stuck. The fight ends as a draw.") return end
  if not r then problem("The rules engine stopped. See vanguard-engine/engine.log.") return end
  bind(r.cards,r.steps)
  for _,st in ipairs(r.steps) do step(st) end
  if r.hold then Duel.VgLink("hold") return end -- showcase.js only: the board stands still (the engine never answers)
  if r.err then problem(r.err) return end
  if r.over then
   if VG_CHECKED then Debug.Message("RESULT cards "..#C.." misplaced "..VG_CHECKED.." pileswaps "..pileSwaps) end
   Duel.Win(r.over,0xe0) return
  end
  if not r.q then problem("The rules engine sent no question. The fight ends as a draw.") return end
  -- Looking at cards of the deck: all of them in the program's own window, only for the fighter who looks.
  if r.q.lk then
   local t={}
   for _,i in ipairs(r.q.lk) do if C[i] and C[i]:IsLocation(D) then t[#t+1]=C[i] end end
   if #t>0 then Duel.ConfirmCards(r.q.p,Group.CreateGroup(table.unpack(t))) end
  end
  if r.q.mu then Duel.Hint(VG_ACCEL,1,12<<56) Duel.Hint(VG_ACCEL,1,nacc[1] or 0) end -- the other one may pick already
  line="a "..table.concat(ask[r.q.k](r.q)," ")
 end
end
local startup=Effect.GlobalEffect()
startup:SetType(EFFECT_TYPE_FIELD|EFFECT_TYPE_CONTINUOUS)
startup:SetCode(EVENT_STARTUP)
startup:SetOperation(play)
Duel.RegisterEffect(startup,0)
