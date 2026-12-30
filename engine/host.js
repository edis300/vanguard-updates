// Runs the web game's engine for VangPro 2. Speaks one line in, one line out with proc_vglink.lua.
// In:  "init seed cpu0 cpu1|main ids|extra ids|main ids|extra ids"  then  "a n n n" (answer to the last question)
// Out: a Lua table: {cards={{code,player}..new ones},steps={..},q={..}} or {..,over=winner(0,1,2)}
'use strict';
const fs=require('fs'),path=require('path'),rl=require('readline');
const err=m=>{try{fs.appendFileSync(path.join(process.cwd(),'vanguard-engine','engine.log'),new Date().toISOString()+' '+m+'\n')}catch(e){}};
console.log=console.warn=console.info=()=>{};console.error=(...a)=>err(a.map(x=>x&&x.stack||String(x)).join(' ').slice(0,1500));
process.on('unhandledRejection',e=>err('rejection '+(e&&e.stack||e)));
global.window=global;window.__FORMAT='Standard';window.__HEADLESS=true;const mem={};
global.localStorage={getItem:k=>mem[k]??null,setItem:(k,v)=>mem[k]=v,removeItem:k=>delete mem[k]};
global.document={addEventListener(){},querySelector(){return null},querySelectorAll(){return[]},getElementById(){return null}};
// The engine file is built for one format; its first line fixes it. Start it again for V Premium / Premium fights (boot), so the format rules are the right ones.
const SRC=fs.readFileSync(path.join(__dirname,'app.js'),'utf8').replace(/^\uFEFF?window\.__FORMAT='[^']*';/,'');
let Game,loadDB,SET,defaultDecks,DB,D,FMT='';
const boot=f=>{if(f===FMT)return;FMT=f;window.__FORMAT=f;(0,eval)(SRC);({Game,loadDB,SET,defaultDecks,DB,D}=window.VG);SET.speed=0;SET.manual=false;loadDB()};boot('Standard');
const MAP=JSON.parse(fs.readFileSync(path.join(__dirname,'cards.json'),'utf8')),SLUG=new Map(MAP.map(r=>[r[0],r[1]])),NUM=new Map(MAP.map(r=>[r[1],r[0]]));
const GEN=990390019;
const S=v=>'"'+String(v??'').replace(/[\u{1F000}-\u{1FAFF}\u2600-\u27BF\u270A-\u270C\uFE0F]\s?/gu,'').replace(/<[^>]*>/g,m=>/^<\/?[a-z]+[ >]/i.test(m)&&/^<\/?(b|i|br|span|div|p)\b/i.test(m)?'':m).replace(/[\\"]/g,'\\$&').replace(/[\r\n]+/g,' ').slice(0,300)+'"';
let g,out={cards:[],steps:[]},answer=null,prev=new Map(),lt=0,lp='',missing=new Set(),lastBattle=null,lastReveal=null,acc=null;
const idx=new Map(),byIdx=[];
const send=q=>{let s='{cards={'+out.cards.map(c=>'{'+c+'}').join(',')+'},steps={'+out.steps.join(',')+'}'+(q?','+q:'')+'}';out={cards:[],steps:[]};process.stdout.write(s+'\n')};
const ask=q=>new Promise(r=>{snap();answer=r;send('q='+q)});
const MZ={FL:[4,1],VC:[4,2],FR:[4,3],BL:[8,1],BC:[8,2],BR:[8,3]},AZ={A1:[4,0],A2:[4,5]};
// Test switch: a file vanguard-engine/cheat-stride.txt starts both fighters on a grade 3 vanguard with two more grade 3 in hand (to try Stride at once). Delete the file for normal fights.
const CHEAT=fs.existsSync(path.join(process.cwd(),'vanguard-engine','cheat-stride.txt'));
function cheat(){try{for(const p of g.P){const pick=f=>{const i=p.deck.findIndex(f);return i>=0?p.deck.splice(i,1)[0]:null};const v=pick(x=>D(x).grade===3&&D(x).type==='normal');if(v){const o=p.circles.VC.u;v.pi=p.i;p.circles.VC.u=v;if(o)p.soul.push(o)}for(let k=0;k<4;k++){const h=pick(x=>D(x).grade===3);if(h)p.hand.push(h)}}}catch(e){console.error(e)}}
let logQ=[];let stage=2; // 0 = before rock-paper-scissors is settled, 1 = hands dealt and mulligan, 2 = vanguards face up
const PH={draw:1,ride:2,main:4,battle:8,end:512};
function reg(x,p){if(!x||!x.id||x.id==='hidden')return 0;const n=NUM.get(x.id);if(!n){if(!missing.has(x.id)){missing.add(x.id);err('no VangPro 2 card for '+x.id)}return 0}
 let i=idx.get(x.uid);if(!i||byIdx[i].n!==n){i=byIdx.length||1;byIdx[0]=0;byIdx[i]={x,n};idx.set(x.uid,i);out.cards.push([n,p])}else byIdx[i].x=x;return i}
function snap(){if(!g)return;const now=new Map();
 const put=(x,p,loc,seq,pos,pw)=>{const i=reg(x,p);if(i)now.set(i,[p,loc,seq,pos,pw||0])};
 for(const p of g.P){const i=p.i;for(const x of p.deck)put(x,i,1,0,8);for(const x of p.hand)put(x,i,stage?2:1,0,8);for(const x of p.drop)put(x,i,16,0,1);
  for(const x of p.damage)put(x,i,32,0,x.faceUp===false?8:1);for(const x of p.bind)put(x,i,32,0,17);
  for(const z of['removed','bfg','crestZone','automod','monBox','farm','garden','prisoned','scouted','docked','regress','attached','arms'])for(const x of p[z]||[])if(x&&x.id&&NUM.get(x.id)!==GEN)put(x,i,32,0,4);
  for(const x of p.rideDeck||[])if(x&&NUM.get(x.id)!==GEN)put(x,i,64,0,8);for(const x of p.gzone||[])put(x,i,64,1,x.faceUp?1:8);
  for(const x of p.soul)put(x,i,128,2,1);p.gc.forEach((x,k)=>put(x,i,k?128:4,4,1));
  const oz=(p.orderZone||[]).filter(x=>x&&NUM.has(x.id));oz.forEach((x,k)=>put(x,i,k===oz.length-1?8:32,0,k===oz.length-1?1:4));
  {const na=Math.min(2,Object.keys(p.circles).filter(k=>!MZ[k]).length);if((p.__ac||0)<na){p.__ac=na;acc=i+2*na}}for(const k in p.circles){const c=p.circles[k];if(!MZ[k]){if(c.u)put(c.u,i,...(AZ[k]?[...AZ[k],c.u.rested?4:1,pw(c.u)]:[32,0,4]));continue}if(c.u)put(c.u,i,...MZ[k],stage<2&&k==='VC'?2:c.u.rested?4:1,pw(c.u));for(const m of[c.mate,c.music,c.lock,c.veil])if(m&&m.id)put(m,i,32,0,4)}
  const v=p.circles.VC.u;for(const x of(v&&v.heart)||[])if(x&&x.id)put(x,i,128,2,1)}
 const rv=g.reveal;if(rv&&rv.card){const i=reg(rv.card,rv.p.i);if(i&&!(now.get(i)&&[4,8].includes(now.get(i)[1])))now.set(i,[rv.p.i,8,4,1,0])}
 const c=[];for(const[k,v]of now){const o=prev.get(k);if(!o||o.join()!==v.join())c.push(k+','+v.join())}
 for(const[k,v]of prev)if(!now.has(k)){const w=[v[0],32,0,4,0];now.set(k,w);if(v.join()!==w.join())c.push(k+','+w.join())}
 let st='';if(acc!==null){st+='ac='+acc+',';acc=null}if(g.turnNo!==lt&&g.turnP){lt=g.turnNo;st+='t='+g.turnP.i+',';lp=''}if(g.phase!==lp&&PH[g.phase]){lp=g.phase;st+='ph='+PH[lp]+','}
 const hasGen=p=>!!(p.rideCrest&&NUM.get(p.rideCrest.id)===GEN);const e=g.P.map(p=>p.energy??-1).join()+','+g.P.map(p=>(p.crestZone||[]).some(x=>NUM.get(x.id)===GEN)?1:0).join();if(snap.e!==e){snap.e=e;const[a,b,x,y]=e.split(',').map(Number);st+=`en={${x?a+1:hasGen(g.P[0])?0:-1},${y?b+1:hasGen(g.P[1])?0:-1}},`} // -1 = this deck has no Energy Generator: show nothing
 const b=g.battle&&g.battle.A&&g.battle.T?g.battle:null;if(b!==lastBattle){if(lastBattle)st+='be=1,';lastBattle=b;if(b){const A=reg(b.A,0),T=reg(b.T,0);if(A&&T)st+=`ba={${A},${T}},`}}
 if(rv!==lastReveal){lastReveal=rv;if(rv&&rv.card)st+=`ck={${rv.p.i},${NUM.get(rv.card.id)||0}},`}
 if(logQ.length){st+='lg={'+logQ.map(S).join(',')+'},';logQ=[]}
 if(st||c.length)out.steps.push('{'+st+'c={'+c.map(x=>'{'+x+'}').join(',')+'}}');prev=now}
const pw=u=>{try{return Math.max(0,Math.min(g.eff(u).power|0,2e9))}catch(e){return 0}};
// The prompt bar shows about sixty letters.
const short=t=>{t=String(t);if(t.length<=62)return t;const c=t.split(/(?<=[.!?:]) |\s*\(/)[0];return c.length>7&&c.length<=62?c:t.slice(0,59).replace(/\s+\S*$/,'')+'...'};
const name=x=>x&&D(x)?D(x).name:'?';
// ---- questions. Every option carries the card it belongs to (0 = none) and a label.
const io={
 choose:async(p,o)=>{if(!o.items.length)return[];if(p.isAI){let r=o.ai?o.ai(o.items):o.items.slice(0,Math.max(o.min??1,0)).map(x=>x.value);if(!Array.isArray(r))r=[r];return r.filter(v=>v!==undefined)}const min=Math.min(o.min??1,o.items.length),max=Math.min(o.max??1,o.items.length);snap();
  const it=o.items.map(x=>{const i=x.card?reg(x.card,x.card.pi??p.i):0;return`{${i},${S(x.label||name(x.card))}}`});
   // One of the fighter's own circles: let them click the circle instead of reading a list.
   let z='';if(min===1&&max===1&&o.items.every(x=>!x.card&&typeof x.value==='string'&&KEY[x.value]&&x.value!=='VC')){const fits=q=>o.items.every(x=>{const u=q.circles[x.value]&&q.circles[x.value].u;return u?String(x.label||'').includes(name(u)):/\(open\)|^[A-Z]{2}$/.test(String(x.label||''))});
    if(fits(p)&&!(fits(p.opp)&&/opponent/i.test(String(o.title||'')+String(o.text||''))))z=`z={${o.items.map(x=>KEY[x.value]).join(',')}},`}
  const r=await ask(`{k="choose",p=${p.i},t=${S(short(o.title||o.text||'Choose'))},min=${min},max=${max},${z}i={${it.join(',')}}}`);
  const s=[...new Set(r.map(n=>n-1).filter(n=>n>=0&&n<o.items.length))].slice(0,max);for(let i=0;s.length<min&&i<o.items.length;i++)if(!s.includes(i))s.push(i);return s.map(n=>o.items[n].value).filter(v=>v!==undefined)},
 confirm:async(p,t,ai)=>p.isAI?ai===undefined||!!ai:(await ask(`{k="confirm",p=${p.i},t=${S(t)}}`))[0]===1,
 manual:async()=>{},
 phase:async(p,ph)=>{if(p.isAI)return;for(let n=0;n<400&&!g.over;n++){const A=actions(p,ph);
  if(!A.length&&ph!=='main')return;
  const r=await ask(`{k="${ph}",p=${p.i},i={${A.map(a=>`{${a.c?reg(a.c,p.i):0},${S(a.l)}${a.w?',w={'+a.w.map(k=>typeof k==='string'?KEY[k]??-1:k).join(',')+'}':''}}`).join(',')}}}`);
  const a=A[(r[0]||0)-1];if(!a)return;g.busy=true;try{const done=await a.f(a.w?a.w[(r[1]||1)-1]:undefined);await(g.flushQ&&g.flushQ())
   ;if(done==='end')return}catch(e){console.error(e)}finally{g.busy=false}}},
 guard:async o=>{if(o.isAI)return null;const it=[];for(const c of o.hand){const d=D(c);if((d.shield>0||d.sentinel||d.gcTicket||d.order==='blitz')&&(d.type==='order'||g.canGuardWith(o,c)!==false))it.push({c,o:d.type==='order',s:d.type==='order'?0:sh(c)})}
  for(const k of Object.keys(o.circles))if(g.canInterceptU(o,k))it.push({c:o.circles[k].u,k,s:g.eff(o.circles[k].u).shield||0});if(!it.length)return null;
  const need=g.atkPower()-g.defPower();const r=await ask(`{k="guard",p=${o.i},need=${need},t=${S(name(g.battle.A)+' attacks: '+g.atkPower()+' against '+g.defPower())},i={${it.map(x=>`{${reg(x.c,o.i)},${S(name(x.c))},s=${x.s}}`).join(',')}}}`);
  const s=r.map(n=>it[n-1]).filter(Boolean);return s.length?{hand:s.filter(x=>!x.o&&!x.k).map(x=>x.c),orders:s.filter(x=>x.o).map(x=>x.c),intercept:s.filter(x=>x.k).map(x=>x.k)}:null}
};
const sh=c=>{try{return g.gcShield(c)||0}catch(e){return D(c).shield||0}};
const KEY={FL:1,VC:2,FR:3,BL:6,BC:7,BR:8,A1:0,A2:9,A3:10,A4:11,A5:12,A6:13,A7:14,A8:15,A9:16}/* A3 and later have no circle on the board: the table picks them from a menu (key - 7 = circle number) */,FRONT=['FL','VC','FR'],BACK=['BL','BC','BR'],COL={FL:0,VC:1,FR:2,BL:0,BC:1,BR:2};
const keyOf=k=>KEY[k]??0;
function actions(p,ph){const A=[];const add=(c,l,f,w)=>A.push({c,l,f,w});
 if(ph==='ride'){const n=g.rideDeckNext(p);if(n&&p.hand.length&&!p.rodeThisTurn)add(n,'Ride '+name(n)+' from the ride deck',async()=>(await g.rideFromDeck(p))?'end':0);
  for(const c of p.hand)if(g.canRide(p,c))add(c,'Ride '+name(c),async()=>{await g.ride(p,c);return'end'});return A}
 if(ph==='battle'){for(const k of Object.keys(p.circles))if(p.circles[k].u&&g.canAttack(p,k)){const T=g.targets(p,k);if(T.length)A.push({c:p.circles[k].u,l:'Attack',w:T.map(t=>reg(p.opp.circles[t].u,p.opp.i)),f:async v=>{const t=T.find(t=>reg(p.opp.circles[t].u,p.opp.i)===v)||T[0];await g.attack(p,k,t)}})}return A}
 const act=(c,z,f)=>{for(const a of g.actsOf(p,c,z)||[]){const used=a.once&&p.actsUsed[c.uid+'|'+a.label];let ok=!used;if(ok&&a.can)try{ok=!!g.actCanU(c,()=>a.can(g.ctx(p,c,z)))}catch(e){ok=false}if(ok)add(c,'ACT: '+a.label,()=>g.useAct(p,c,f||z,a))}};
 for(const c of[...p.hand]){const d=D(c);if(g.callable(p,c)){const w=g.rcKeys(p).filter(k=>g.canCallTo(p,c,k));if(w.length)add(c,'Call '+name(c),k=>g.uiCall(p,c,k),w)}
  if(g.canXOD&&g.canXOD(p,c))add(c,'X-overDress '+name(c),()=>g.uiCall(p,c,null,'xod'));if(g.odKeys){const w=g.odKeys(p,c);if(w.length)add(c,'overDress '+name(c),k=>g.uiCall(p,c,k,'od'),w)}
  if((d.type==='order'||g.bfPlayable(c))&&d.order!=='blitz'&&g.canPlayOrder(p,c))add(c,'Play '+name(c),()=>g.playOrder(p,c));
  if(d.dualis&&DB.cards[d.dualis]&&DB.cards[d.dualis].order!=='blitz')add(c,'Play as order: '+DB.cards[d.dualis].name,()=>g.playDualis(p,c));act(c,'hand')}
 for(const c of[...p.drop]){const d=D(c);if(d.type==='order'&&(c.__playDrop===g.turnNo||(window.VG.hooksOf(d)||{}).dropPlay)&&g.canPlayOrder(p,c))add(c,'Play '+name(c)+' from drop',()=>g.playOrder(p,c));act(c,'drop')}
 for(const k of Object.keys(p.circles)){const u=p.circles[k].u;if(!u)continue;act(u,k==='VC'?'VC':k,'field');if(k!=='VC'&&COL[k]!==undefined){const o=k[0]==='B'?FRONT[COL[k]]:BACK[COL[k]];if(o!=='VC'&&!p.circles[o].lock&&!p.circles[k].lock&&!u.noMove)add(u,'Move '+name(u),()=>g.uiMove(p,k,o))}}
 for(const z of['soul','damage','bind','orderZone','crestZone','gzone','rideDeck','automod'])for(const c of[...(p[z]||[])])if(c&&c.id)act(c,z);
 if(p.rideCrest)act(p.rideCrest,'crestZone');
 try{if(g.canFreePrison(p))add(null,'Free your imprisoned cards',()=>g.freePrison(p))}catch(e){}try{if(g.canMbSwap(p))add(null,'Swap with the Monster Box',()=>g.mbSwap(p))}catch(e){}
 return A}
function deck(main,extra,start){const cards={},gzone={},ride=[];let fmt='';for(const n of main){const s=SLUG.get(n);if(!s)throw Error('unknown card '+n);cards[s]=(cards[s]||0)+1}
 for(const n of extra){const s=SLUG.get(n);if(!s)continue;if(DB.cards[s].gunit)gzone[s]=(gzone[s]||0)+1;else ride[DB.cards[s].grade]=s}
 const c0=DB.cards[SLUG.get(main[0])];const F=[...new Set(main.map(n=>DB.cards[SLUG.get(n)].format))];fmt=F.includes('Premium')?'Premium':F.includes('V Premium')?'V Premium':'Standard';
 const dk={name:'Deck',format:fmt,clan:c0.clan,cards,gdeck:gzone};if(fmt==='Standard'){if([0,1,2,3].some(i=>!ride[i]))throw Error('A Standard deck needs four ride units (grade 0 to 3) in the extra deck.');dk.ride=ride;dk.rideDeck=ride;dk.starter=ride[0];dk.crest=SLUG.get(GEN)||'energy-generator'}
 else{if(ride[0])cards[ride[0]]=(cards[ride[0]]||0)+1;const G0=Object.keys(cards).filter(s=>DB.cards[s].grade===0&&DB.cards[s].type==='normal');let st=SLUG.get(start)||ride[0]||G0.find(s=>/rode upon|Forerunner|rides this unit/i.test(DB.cards[s].text||''))||G0.find(s=>cards[s]===1)||G0[0];if(!st)throw Error('This deck has no grade 0 starter.');dk.starter=st}return dk}
async function init(l){const f=l.split('|');const[seed,c0,c1,fst]=f[0].split(' ').slice(1).map(Number);let sd=(seed>>>0)||1;Math.random=()=>{sd=(sd+0x6D2B79F5)|0;let t=Math.imul(sd^sd>>>15,1|sd);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296};
 const n=s=>(s||'').split(' ').filter(Boolean).map(Number);const mk=()=>[deck(n(f[1]),n(f[2]),+f[5]),deck(n(f[3]),n(f[4]),+f[6])];let dks=mk();
 {const F=dks.map(d=>d.format),w=F.includes('Premium')?'Premium':F.includes('V Premium')?'V Premium':'Standard';if(w!==FMT){boot(w);dks=mk()}}
 g=new Game(dks,['Player 1',c1?'Vanguard CPU':'Player 2'],[!!c0,!!c1],{io,ui:()=>snap(),log:()=>{}});window.__G=g;stage=fst?1:0;g.firstMode=fst?'me':'rps';/* a room already settled who goes first: fighter 0 */{const L=g.log.bind(g);g.log=(m,...r)=>{if(m&&logQ.length<40)logQ.push(String(m).replace(/<[^>]*>/g,'').slice(0,160));if(/ chooses to go (first|second)\.$/.test(m))stage=Math.max(stage,1);if(/ goes first\.$/.test(m)){stage=2;if(CHEAT)cheat()}return L(m,...r)}}if(process.env.VGPICK)global.__g=g;
 try{await g.start()}catch(e){console.error(e);send('err='+S(e.message));return}
 snap();const w=g.over&&g.over.winner?g.over.winner.i:2;send('over='+w+',why='+S(g.over&&g.over.why)+',log='+(g.logs||[]).length)}
// "decks": the fighter's saved decks (deck/*.ydk made in the Decks screen) whose cards are all Vanguard cards, each with
// the format its cards belong to (Premium > V Premium > Standard), so the game needs no format menu.
function saved(){const dir=path.join(process.cwd(),'deck');const L=[];let files=[];try{files=fs.readdirSync(dir).filter(f=>/\.ydk$/i.test(f)).sort()}catch(e){}
 for(const f of files){try{const m=[],x=[];let z=null;for(const ln of fs.readFileSync(path.join(dir,f),'utf8').split(/\r?\n/)){const t=ln.trim();if(t==='#main')z=m;else if(t==='#extra')z=x;else if(t[0]==='!')z=null;else if(z&&/^\d+$/.test(t))z.push(+t)}
   if(!m.length||![...m,...x].every(n=>SLUG.has(n)&&DB.cards[SLUG.get(n)]))continue;const F=new Set([...m,...x].map(n=>DB.cards[SLUG.get(n)].format));
   L.push('{n='+S(f.replace(/\.ydk$/i,'').slice(0,60))+',f="'+(F.has('Premium')?'Premium':F.has('V Premium')?'V Premium':'Standard')+'",m={'+m.join(',')+'},x={'+x.join(',')+'}}')}catch(e){console.error(e)}}
 process.stdout.write('{decks={'+L.join(',')+'}}\n')}
rl.createInterface({input:process.stdin}).on('line',l=>{try{if(l==='decks')saved();else if(l.startsWith('init '))init(l).catch(e=>{console.error(e);send('err='+S(e.message))});else if(l.startsWith('a')&&answer){const f=answer;answer=null;f(l.split(' ').slice(1).map(Number))}}catch(e){console.error(e);send('err='+S(e.message))}}).on('close',()=>process.exit(0));
