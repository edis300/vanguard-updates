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
// Some skills call a token by its short name (token-evil-decoy) while its card is listed as token-evil-decoy-token.
for(const[k,n]of[...NUM])if(/^token-.+-token$/.test(k)&&!NUM.has(k.slice(0,-6)))NUM.set(k.slice(0,-6),n);
const GEN=990390019;
const S=v=>'"'+String(v??'').replace(/[\u{1F000}-\u{1FAFF}\u2600-\u2669\u2670-\u27BF\u270A-\u270C\uFE0F]\s?/gu,'').replace(/<[^>]*>/g,m=>/^<\/?[a-z]+[ >]/i.test(m)&&/^<\/?(b|i|br|span|div|p)\b/i.test(m)?'':m).replace(/[\\"]/g,'\\$&').replace(/[\r\n]+/g,' ').slice(0,300)+'"';
let g,out={cards:[],steps:[]},answer=null,prev=new Map(),lt=0,lp='',missing=new Set(),lastBattle=null,lastReveal=null;
// Accel circles in number order: [key, number].
const accels=p=>Object.keys(p.circles).map(k=>[k,+(/^A(\d+)$/.exec(k)||[])[1]]).filter(x=>x[1]).sort((a,b)=>a[1]-b[1]);
// Markers per circle for the board: place (bit of the board, or 64 + number of an Accel circle) -> six bits per kind.
const MARKS=['accel1','accel2','force1','force2','protect2','dragontree','veil','xnet'],SPOT={FL:1,VC:2,FR:3,BL:9,BC:10,BR:11,A1:0,A2:5};
const marks=p=>{const r={};for(const k in p.circles){const at=SPOT[k]??(/^A\d+$/.test(k)?64+ +k.slice(1):-1),m=[].concat(p.circles[k].m||[]);if(at<0||!m.length)continue;let v=0;MARKS.forEach((t,i)=>{v+=Math.min(63,m.filter(x=>x===t).length)*2**(6*i)});if(v)r[at]=v}return r};
const idx=new Map(),byIdx=[];/* registered cards */
const send=q=>{let s='{cards={'+out.cards.map(c=>'{'+c+'}').join(',')+'},steps={'+out.steps.join(',')+'}'+(q?','+q:'')+'}';out={cards:[],steps:[]};process.stdout.write(s+'\n')};
// Cards being looked at: off the engine's deck for a moment. They stay face down in the deck on the table; the fighter who is asked
// sees all of them in the program's own window first (lk), cards a skill reveals are shown to both (lo).
let settled=false,limbo=[],lkSeen='';
const looks=q=>{const m=/^\{k="(?:choose|confirm)",p=(\d)/.exec(q);if(!m||!limbo.length)return q;const p=+m[1],s=limbo.join();if(s===lkSeen)return q;
 const own=limbo.every(k=>prev.get(k)[0]===p),asked=[...q.matchAll(/\{(\d+),"/g)].some(x=>limbo.includes(+x[1]));if(!own&&!asked)return q;lkSeen=s;return q.replace(',',',lk={'+s+'},')};
const ask=q=>new Promise(r=>{settled=!/^\{k="(choose|confirm)"/.test(q);snap();settled=false;q=looks(q);came=[];told=[];drew=false;answer=r;send('q='+q)});
const MZ={FL:[4,1],VC:[4,2],FR:[4,3],BL:[8,1],BC:[8,2],BR:[8,3]},AZ={A1:[4,0],A2:[4,5]};
// Test switch: a file vanguard-engine/cheat-stride.txt starts both fighters on a grade 3 vanguard with two more grade 3 in hand (to try Stride at once). Delete the file for normal fights.
const CHEAT=process.env.VG_CHEAT||(()=>{try{return fs.readFileSync(path.join(process.cwd(),'vanguard-engine','cheat-stride.txt'),'utf8')||' '}catch(e){return ''}})();
function cheat(){try{for(const p of g.P){const pick=f=>{const i=p.deck.findIndex(f);return i>=0?p.deck.splice(i,1)[0]:null};const v=pick(x=>D(x).grade===3&&D(x).type==='normal');if(v){const o=p.circles.VC.u;v.pi=p.i;p.circles.VC.u=v;if(o)p.soul.push(o)}for(let k=0;k<4;k++){const h=pick(x=>D(x).grade===3);if(h)p.hand.push(h)}const ac=+(/accel (\d+)/.exec(CHEAT)||[])[1]||0;/* "accel 4" in the file: four Accel II circles, a rested unit on the fourth */for(let k=1;k<=ac;k++){p.accel=k;p.circles['A'+k]={u:null,m:[/mix/.test(CHEAT)&&k%2?'accel1':'accel2']};if(k===4){const u=pick(x=>D(x).grade===1&&D(x).type==='normal');if(u){u.rested=true;p.circles.A4.u=u}}}if(/units/.test(CHEAT)){/* two orders standing as units, a rear-guard with one more critical */const put=(k,id,a)=>{const x=window.VG.inst(id);x.pi=p.i;if(a)x.__asUnit=a;p.circles[k].u=x;return x};put('FR','mobile-fortress-of-obliteration-freischutz-maximum',{power:23000,crit:1});put('BR','camera-chan',{power:5000,crit:1});const u=pick(x=>D(x).grade===2&&D(x).type==='normal');if(u){u.pi=p.i;p.circles.FL.u=u;u.mods.push({power:5000,crit:1,dur:'fight'})}}if(/zones/.test(CHEAT)){/* garden, locked card, veil, gauge and energy at once */const t=window.VG.inst('token-blodeuwedd-garden');t.pi=p.i;p.orderZone.push(t);const n=()=>{const x=p.deck.shift();x.pi=p.i;return x};p.garden=[n(),n(),n()];p.bfg=[n(),n()];p.circles.BL.lock=n();const v=n();v.faceDown=true;p.circles.BR.veil=v;p.energy=9}if(/battleride/.test(CHEAT)){/* a Reguregnus on (VC), another one in the drop, two rear-guards, damage and energy: ride from the drop in battle */const n=()=>{const x=p.deck.shift();x.pi=p.i;return x},w=id=>{const x=pick(y=>y.id===id)||window.VG.inst(id);x.pi=p.i;return x};p.circles.VC.u=w('deeplands-reguregnus');for(const k of['FL','FR','BC'])p.circles[k].u=n();p.drop.push(w('deeplands-reguregnus-athanasios'),n(),n());for(let k=0;k<3;k++){const x=n();x.faceUp=true;p.damage.push(x)}p.energy=9}if(/marks/.test(CHEAT)){const c=p.circles;c.VC.m.push('force1','force1');c.FL.m.push('force2');c.FR.m.push('force1','force2','force2');c.BL.m.push('protect2','protect2');c.BC.m.push('dragontree');c.BR.m.push('xnet');if(c.A3)c.A3.m.push('force1','force1')}}}catch(e){console.error(e)}}
// The activation blip: every ability, [ACT] and order shows its card once, at the moment it really does something
// (a declined "you may" stays silent). Sent as fx={card number,...} in the step that carries the first change.
let fxQ=[];const fxS=[];const fxHit=e=>{if(e&&!e.hit){e.hit=true;const n=e.x&&NUM.get(e.x.id);if(n)fxQ.push([e.p.i,n])}};
function blips(){const wrap=(k,f)=>{const o=g[k];if(typeof o==='function')g[k]=function(...a){return f(o.bind(g),a)}};
 const run=async(p,x,now,go)=>{snap();const e={p,x};if(now)fxHit(e);fxS.push(e);try{return await go()}finally{snap();if(e.said)fxHit(e);const i=fxS.indexOf(e);if(i>=0)fxS.splice(i,1);if(fxQ.length)snap()}};
 wrap('runEntry',(o,a)=>run(a[0].p,a[0].u,false,()=>o(...a)));wrap('useAct1',(o,a)=>run(a[0],a[1],false,()=>o(...a)));
 wrap('playOrder',(o,a)=>run(a[0],a[1],false,()=>o(...a)))}
// Reveals: a card that came into a hand and is named by a log line as revealed or put into the hand is shown to both fighters.
// A drawn card is never shown. Tickets and gifts always are. Kept until the next question, because the line can follow the move.
let came=[],told=[],drew=false;const TICKET=/^ticket-|^(gift-protect-1|god-hand|persona-shield)$/;
// The cards a log line names, in order: from the cards of this fight, longest names first.
const names=new Map();let named=1;
function inLine(m,l){for(;named<byIdx.length;named++){const c=byIdx[named];if(c)names.set(D(c.x).name,c.x.id)}for(const c of l||[])if(NUM.has(c.id))names.set(c.n,c.id);if(!names.tk){names.tk=1;for(const id of NUM.keys())if(TICKET.test(id)&&DB.cards[id]&&!names.has(D({id}).name))names.set(D({id}).name,id)}
 const r=[];let t=m;for(const nm of[...names.keys()].filter(x=>x&&t.includes(x)).sort((a,b)=>b.length-a.length)){let i;while((i=t.indexOf(nm))>=0){r.push([i,names.get(nm)]);t=t.slice(0,i)+'\u0001'.repeat(nm.length)+t.slice(i+nm.length)}}
 return r.sort((a,b)=>a[0]-b[0])}
function tell(m,l){const at=inLine(m,l),n=at.map(x=>x[1]);const skill=/\[(AUTO|ACT|CONT)\]/.test(m)/* a skill's own text only says what will happen */,lead=skill?null:/\breveals?\b/i.exec(m);let i=0;if(lead)i=Math.max(0,at.findIndex(x=>x[0]>lead.index));
 if(n.length&&!skill){const hand=/\b(reveals?|puts?|put|goes|returns?|adds?|added|takes?)\b.*\bhand\b/i.test(m)&&!/from (the |their |your )?hand\b/i.test(m);if(hand||lead)told.push({ids:n.slice(lead?i:0),hand,own:!!lead&&/\bfrom (the |their |your )?hand\b|\(hand\)/i.test(m)})}
 return{main:NUM.get(n[i])||0,more:lead&&n.length-i>1?n.slice(i):[]}}
function shown(now){const r=[],at2=i=>now.get(i)&&now.get(i)[1]===2;for(const c of came)if(!c.done&&TICKET.test(c.x.id)&&at2(c.i)){c.done=true;r.push(c.i)}
 if(logQ.some(q=>/\bdraws?\b/i.test(q.m)))drew=true;for(const t of told)for(const id of t.ids.splice(0)){let c=came.find(c=>!c.done&&c.x.id===id&&at2(c.i)&&(t.hand||!drew));if(c){c.done=true;r.push(c.i);continue}
  if(t.own){for(const p of g.P){const x=p.hand.find(x=>x.id===id);if(x){const i=reg(x,p.i);if(i&&at2(i)&&!r.includes(i))r.push(i);break}}}else(t.wait=t.wait||[]).push(id)}
 told=told.filter(t=>(t.ids=t.wait||[],t.wait=null,t.ids.length));return r}
let logQ=[];let stage=2; // 0 = before rock-paper-scissors is settled, 1 = hands dealt and mulligan, 2 = vanguards face up
const prison=p=>(p.orderZone||[]).find(x=>x&&!x.faceDown&&NUM.has(x.id)&&D(x).otag==='Prison');
const PH={draw:1,ride:2,main:4,battle:8,end:512};
function reg(x,p){if(!x||!x.id||x.id==='hidden')return 0;const n=NUM.get(x.id);if(!n){if(!missing.has(x.id)){missing.add(x.id);err('no VangPro 2 card for '+x.id)}return 0}
 let i=idx.get(x.uid);if(!i||byIdx[i].n!==n){i=byIdx.length||1;byIdx[0]=0;byIdx[i]={x,n};idx.set(x.uid,i);out.cards.push([n,p])}else byIdx[i].x=x;return i}
function snap(){if(!g)return;const now=new Map();
 const put=(x,p,loc,seq,pos,pw,no)=>{const i=reg(x,p);if(i)now.set(i,no?[p,loc,seq,pos,0,no]:[p,loc,seq,pos,pw||0])};
 for(const p of g.P){const i=p.i;for(const x of p.deck)put(x,i,1,0,8);for(const x of p.hand)put(x,i,stage?2:1,0,8);for(const x of p.drop)put(x,i,16,0,1);
  for(const x of p.damage)put(x,i,32,0,x.faceUp===false?8:1);for(const x of p.bind)put(x,i,32,0,17);/* position bits: vanguard_layout.h. 132 crest zone (the crests can be clicked there), 146 face-down gauge beside it, 116 a pile that belongs to an order: engaged, stationed, scouted cards, gauges; 2 face down */
  for(const x of p.crestZone||[])if(x&&x.id)put(x,i,32,0,132);for(const z of['bfg','astralG'])for(const x of p[z]||[])if(x&&x.id)put(x,i,32,0,146);
  for(const z of['garden','scouted','docked','regress','automod','farm','monBox'])for(const x of p[z]||[])if(x&&x.id)put(x,i,32,0,116);
  for(const z of['removed','attached','arms','cmCards'/* bound cards used as Crimson Moon markers */])for(const x of p[z]||[])if(x&&x.id&&NUM.get(x.id)!==GEN)put(x,i,32,0,4);
  for(const x of p.rideDeck||[])if(x&&NUM.get(x.id)!==GEN)put(x,i,64,0,8);for(const x of p.gzone||[])put(x,i,64,1,x.faceUp?1:8);for(const x of p.gyze||[])put(x,i,64,1,1);/* Neon Gyze lies face up in the G zone after the ride */
  for(const x of p.soul)put(x,i,128,2,1);p.gc.forEach((x,k)=>put(x,i,k?128:4,4,1));
  /* the order zone: top card on the circle (a Prison first), the older ones under it (36), imprisoned cards beside it (100) */const oz=(p.orderZone||[]).filter(x=>x&&NUM.has(x.id));const jail=prison(p);if(jail)oz.push(...oz.splice(oz.indexOf(jail),1));oz.forEach((x,k)=>put(x,i,k===oz.length-1?8:32,0,k===oz.length-1?1:36));for(const x of p.prisoned||[])if(x&&x.id)put(x,i,32,0,oz.length?100:4);
  for(const k in p.circles){const c=p.circles[k];if(!MZ[k]){if(c.u)put(c.u,i,...(AZ[k]?[...AZ[k],c.u.rested?4:1,pw(c.u)]:[32,0,4,0,+k.slice(1)||0]));continue}if(c.u)put(c.u,i,...MZ[k],stage<2&&k==='VC'?2:c.u.rested?4:1,pw(c.u));for(const m of[c.mate,c.music])if(m&&m.id)put(m,i,32,0,4);for(const x of(c.u&&c.u.gauge)||[])if(x&&x.id)put(x,i,32,0,146);/* divine and equip gauges: face down in the gauge pile */if(c.lock&&c.lock.id)put(c.lock,i,...(c.u?[32,0]:MZ[k]),2);if(c.veil&&c.veil.id)put(c.veil,i,32,0,2)}
  const v=p.circles.VC.u;for(const x of(v&&v.heart)||[])if(x&&x.id)put(x,i,128,2,1)}
 const rv=g.reveal;if(rv&&rv.card){const i=reg(rv.card,rv.p.i);if(i&&!now.has(i))now.set(i,[rv.p.i,8,4,1,0])}/* in the check zone only until the engine has put the card somewhere (rescue, damage outside a battle) */
 const c=[];for(const[k,v]of now){const o=prev.get(k);if(!o||o.join()!==v.join())c.push(k+','+v.join())}
 limbo=[];if(!settled&&g.turnNo===lt&&stage===2)for(const[k,v]of prev)if(v[1]===1&&!now.has(k)){now.set(k,v);limbo.push(k)}
 const lo=[];if(limbo.length)for(const q of logQ)if(/\breveals?\b/i.test(q.m)&&!/\[(AUTO|ACT|CONT)\]/.test(q.m))for(const[,id]of inLine(q.m)){const k=limbo.find(k=>byIdx[k].x.id===id&&!lo.includes(k));if(k)lo.push(k)}if(lo.length===limbo.length&&lo.length)lkSeen=limbo.join();if(!limbo.length)lkSeen='';
 for(const[k,v]of prev)if(!now.has(k)){const w=[v[0],32,0,4,0];now.set(k,w);if(v.join()!==w.join())c.push(k+','+w.join())}
 for(const[k,v]of now){const o=prev.get(k);if(stage===2&&v[1]===2&&(!o||o[1]===1||o[1]===64)&&prev.size)came.push({i:k,x:byIdx[k].x})}const rvl=shown(now);
 if(c.length&&fxS.length)fxHit(fxS[fxS.length-1]);let st='';if(fxQ.length){st+='fx={'+fxQ.map(x=>`{${x}}`).join(',')+'},';fxQ=[]}for(const p of g.P){const mk=marks(p),old=p.__mk||{},ch=[];for(const k of new Set([...Object.keys(old),...Object.keys(mk)]))if(old[k]!==mk[k])ch.push(`{${k},${mk[k]||0}}`);p.__mk=mk;if(ch.length)st+=`mk${p.i}={${ch.join(',')}},`}
 for(const p of g.P){const l=accels(p),n=l.length?l[l.length-1][1]:0;const s=n+l.map(([k,no])=>{const c=p.circles[k],m=[].concat(c.m||[]);if(no<3)return'';return`,{${no},${m.includes('accel1')?1:m.includes('accel2')?2:0},${c.u?reg(c.u,p.i):0},${c.u?pw(c.u):0},${c.u&&c.u.rested?1:0}}`}).join('');if((p.__ac||'0')!==s){p.__ac=s;st+=`ac${p.i}={${s}},`}}if(g.turnNo!==lt&&g.turnP){lt=g.turnNo;st+='t='+g.turnP.i+',';lp=''}if(g.phase!==lp&&PH[g.phase]){lp=g.phase;st+='ph='+PH[lp]+','}
 const RC=p=>{const on=(p.crestZone||[]).find(x=>NUM.get(x.id)===GEN||x.id==='crest-gauge-zone'),rd=p.rideCrest;if(on)return on.id==='crest-gauge-zone'?13:(p.energy??-1)+1;return !rd?-1:rd.id==='crest-gauge-zone'?12:NUM.get(rd.id)===GEN?0:-1};const e=g.P.map(RC).join();if(snap.e!==e){snap.e=e;st+=`en={${e}},`} // -1 nothing; Energy Generator: 0 in the ride deck, 1-11 = 0-10 energy; Gauge Zone (Buddyfight): 12 in the ride deck, 13 in the crest zone
 const b=g.battle&&g.battle.A&&g.battle.T?g.battle:null;if(b!==lastBattle){if(lastBattle)st+='be=1,';lastBattle=b;for(const p of g.P){const h=b?(accels(p).find(x=>x[1]>2&&[b.A,b.T].includes(p.circles[x[0]].u))||[0,0])[1]:0;if((p.__hot||0)!==h){p.__hot=h;st+=`ah${p.i}=${h},`}}if(b){const A=reg(b.A,0),T=reg(b.T,0);if(A&&T)st+=`ba={${A},${T}},`}}
 if(rv!==lastReveal){lastReveal=rv;if(rv&&rv.card)st+=`ck={${rv.p.i},${NUM.get(rv.card.id)||0},${D(rv.card).type==='trigger'?1:0}},`}
 if(logQ.length){st+='lg={'+logQ.map(q=>S(q.m)).join(',')+'},lc={'+logQ.map(q=>q.n)+'},';logQ=[]}if(rvl.length)st+='rv={'+rvl+'},';if(lo.length)st+='lo={'+lo+'},';
 /* decks shuffled since the last look: the board plays its shuffle animation */{const sh=[];for(const p of g.P){const d=p.deck,n=d.__sh||0;if(n&&(p.__shD!==d||p.__shN!==n)&&d.length>1)sh.push(p.i);p.__shD=d;p.__shN=n}if(sh.length)st+='sh={'+sh+'},'}
 /* critical, shield and power of every unit on a circle, sent whenever one of them changes; 1 = an order standing there as a unit, 2 / 4 = critical above / below the printed one */
 {const cr=[],on=new Map();for(const p of g.P)for(const k in p.circles){const u=p.circles[k].u,i=u&&idx.get(u.uid),v=i&&now.get(i);if(!v||v[3]===2)continue;const t=unitStats(u);if(!t)continue;on.set(i,t);const o=stats.get(i);if(!o||o.join()!==t.join()||!prev.has(i)||prev.get(i).slice(0,3).join()!==v.slice(0,3).join())cr.push(`{${i},${t}}`)}stats=on;if(cr.length)st+='cr={'+cr.join(',')+'},'}
 if(st||c.length)out.steps.push('{'+st+'c={'+c.map(x=>'{'+x+'}').join(',')+'}}');prev=now}
let stats=new Map();const unitStats=u=>{try{const e=g.eff(u),d=D(u),n=x=>Math.max(0,Math.min(x|0,2e9)),b=u.__asUnit?u.__asUnit.crit:d.crit;return[n(e.crit),n(e.shield),n(e.power),(d.type==='order'?1|Math.min(15,d.grade|0)<<4:0)|/* bits 4-7: grade, the core has none for orders */(e.crit>b?2:e.crit<b?4:0)]}catch(e){return null}};
const pw=u=>{try{return Math.max(0,Math.min(g.eff(u).power|0,2e9))}catch(e){return 0}};
// The prompt bar shows about sixty letters.
const gcOrd=d=>d.type==='order'&&d.order!=='blitz'&&/guard step, this card can be called to \(GC\) as a/i.test(d.text||''); // God Catch, Divine Deflectors: orders that guard as units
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
 confirm:async(p,t,ai)=>p.isAI?ai===undefined||!!ai:boostSaid(t)??(await ask(`{k="confirm",p=${p.i},t=${S(t)}}`))[0]===1,
 manual:async()=>{},
 phase:async(p,ph)=>{if(p.isAI)return;for(let n=0;n<400&&!g.over;n++){const A=actions(p,ph);
  if(!A.length&&ph!=='main')return;
  const r=await ask(`{k="${ph}",p=${p.i},${ph==='main'?`e=${S(g.turnNo===1?'Finish your main phase?':'Go to the battle phase?')},`:''}i={${A.map(a=>`{${a.c?reg(a.c,p.i):0},${S(a.l)}${a.w?',w={'+a.w.map(k=>typeof k==='string'?KEY[k]??-1:k).join(',')+'}':''}${a.b?',b={'+a.b.map(x=>`{${S(x.t+x.n)},v=${x.v}}`).join(',')+'}':''}}`).join(',')}}}`);
  const a=A[(r[0]||0)-1];if(!a)return;g.busy=true;preBoost=a.b?a.b.map((x,i)=>({t:x.t,yes:r[2]===i+1})):[];try{const done=await a.f(a.w?a.w[(r[1]||1)-1]:undefined);await(g.flushQ&&g.flushQ())
   ;if(done==='end')return}catch(e){console.error(e)}finally{g.busy=false;preBoost=[]}}},
 guard:async o=>{if(o.isAI)return null;const it=[];for(const c of o.hand){const d=D(c);if((d.shield>0||d.sentinel||d.gcTicket||d.order==='blitz')&&(d.type==='order'||g.canGuardWith(o,c)!==false)){const o=d.type==='order'&&!gcOrd(d);it.push({c,o,s:o?0:sh(c)})}}
  for(const k of Object.keys(o.circles))if(g.canInterceptU(o,k))it.push({c:o.circles[k].u,k,s:shI(o,k)});if(!it.length)return null;
  const need=g.atkPower()-g.defPower(),B=g.battle,atV=B.A===B.p.circles.VC.u;let drv=0,crit=0;try{if(atV)drv=Math.max(0,Math.min(9,g.driveOf(B.A,'VC')|0));if(B.T===o.circles.VC.u)crit=Math.max(0,Math.min(99,g.eff(B.A).crit|0))}catch(e){}
  const r=await ask(`{k="guard",p=${o.i},need=${need},atk=${Math.max(0,g.atkPower()|0)},def=${Math.max(0,g.defPower()|0)},drv=${drv},crit=${crit},gc=${Math.min(99,o.gc.length)},nh=${g.atkPower()>=g.defPower()&&!g.willHit()?1:0},t=${S(short(name(g.battle.A)).slice(0,34)+' attacks. Guard?')},i={${it.map(x=>`{${reg(x.c,o.i)},${S(name(x.c))},s=${x.s},f=${x.o?2:D(x.c).sentinel&&!x.s?1:0},b=${x.o?0:Math.max(0,x.s-(D(x.c).shield||0))}}`).join(',')}}}`);
  const s=r.map(n=>it[n-1]).filter(Boolean);g.__gMore=s.length>0;/* called guardians stay; ask again for more until nothing is picked */return s.length?{hand:s.filter(x=>!x.o&&!x.k).map(x=>x.c),orders:s.filter(x=>x.o).map(x=>x.c),intercept:s.filter(x=>x.k).map(x=>x.k)}:null}
};
// Shield a rear-guard would have after intercepting: as if on (GC), so its own [CONT](GC) counts.
const shI=(o,k)=>{const c=o.circles[k],u=c.u;c.u=null;o.gc.push(u);try{return g.eff(u).shield||0}catch(e){return D(u).shield||0}finally{const i=o.gc.indexOf(u);if(i>=0)o.gc.splice(i,1);c.u=u}};
const sh=c=>{try{return g.gcShield(c)||0}catch(e){return D(c).shield||0}};
const KEY=new Proxy({FL:1,VC:2,FR:3,BL:6,BC:7,BR:8,A1:0,A2:9,}/* A3 and later stand in the Accel window: key = circle number + 7 */,{get:(t,k)=>k in t?t[k]:/^A([3-9]|\d\d)$/.test(String(k))?+k.slice(1)+7:undefined}),FRONT=['FL','VC','FR'],BACK=['BL','BC','BR'],COL={FL:0,VC:1,FR:2,BL:0,BC:1,BR:2};
const keyOf=k=>KEY[k]??0;
// The boost is chosen before the attack: the board asks with the attacker, the engine's own question (after the target) gets that answer.
let preBoost=[];
const boostSaid=t=>{if(!preBoost.length||!/^Boost /.test(t))return;const i=preBoost.findIndex(x=>String(t).startsWith(x.t+' (+')||String(t).startsWith(x.t+' from another column'));if(i<0)return;const y=preBoost[i].yes;preBoost=preBoost.slice(i+1);return y};
// Units that may boost the attacker on k, in the engine's order; v = number of the only target allowed (0 = any).
function boosters(p,k,T){const A=p.circles[k].u,L=[],vc=T.indexOf(reg(p.opp.circles.VC.u,p.opp.i))+1,f=g.eff(A).flags;if(f.cannotBeBoosted||(A.__oneShot&&A.__oneShot.t===g.turnNo&&A.__oneShot.noBoost))return L;
 const put=b=>{const u=p.circles[b].u,e=g.eff(u),own=COL[b]===COL[k];if(own&&e.flags.boostG3Only&&g.gradeU(A)<3)return;const v=own&&e.flags.boostVGOnly?vc:0;if(own&&e.flags.boostVGOnly&&!vc)return;L.push({t:`Boost ${D(A).name} with ${D(u).name}`,n:`${own?'':' from another column'} (+${e.power|0})?`,v})};
 const can=b=>{const u=p.circles[b]&&p.circles[b].u;return u&&u!==A&&!u.rested&&g.canBoost(u)&&!(k==='VC'&&g.isDeity(u))};
 if(FRONT.includes(k)&&can(BACK[COL[k]]))put(BACK[COL[k]]);for(const b of BACK)if(COL[b]!==COL[k]&&can(b)&&g.eff(p.circles[b].u).flags.boostOther)put(b);return L}
function actions(p,ph){const A=[];const add=(c,l,f,w)=>A.push({c,l,f,w});
 if(ph==='ride'){const n=g.rideDeckNext(p);if(n&&p.hand.length&&!p.rodeThisTurn)add(n,'Ride '+name(n)+' from the ride deck',async()=>(await g.rideFromDeck(p))?'end':0);
  for(const c of p.hand)if(g.canRide(p,c))add(c,'Ride '+name(c),async()=>{await g.ride(p,c);return'end'});return A}
 if(ph==='battle'){for(const k of Object.keys(p.circles))if(p.circles[k].u&&g.canAttack(p,k)){const T=g.targets(p,k);if(T.length)A.push({c:p.circles[k].u,l:'Attack',w:T.map(t=>reg(p.opp.circles[t].u,p.opp.i)),b:(b=>b.length?b:undefined)(boosters(p,k,T.map(t=>reg(p.opp.circles[t].u,p.opp.i)))),f:async v=>{const t=T.find(t=>reg(p.opp.circles[t].u,p.opp.i)===v)||T[0];await g.attack(p,k,t)}})}return A}
 /* The vanguard's menu also lists skills of cards elsewhere: say whose they are. */const WHERE={soul:'soul',damage:'damage zone',bind:'bind zone',orderZone:'order zone',crest:'crest zone',gzone:'G zone',automod:'AutoMOD',scouted:'scouted',docked:'stationed',monBox:'Monster Box',drop:'drop zone'};
 const act=(c,z,f)=>{for(const a of g.actsOf(p,c,z)||[]){const used=a.once&&p.actsUsed[c.uid+'|'+a.label];let ok=!used;if(ok&&a.can)try{ok=!!g.actCanU(c,()=>a.can(g.ctx(p,c,z)))}catch(e){ok=false}if(ok)add(c,(WHERE[z]?name(c)+' ('+WHERE[z]+') - ':'ACT: ')+a.label,()=>g.useAct(p,c,f||z,a))}};
 for(const c of[...p.hand]){const d=D(c);if(g.callable(p,c)){const w=g.rcKeys(p).filter(k=>g.canCallTo(p,c,k));if(w.length)add(c,'Call '+name(c),k=>g.uiCall(p,c,k),w)}
  if(g.canXOD&&g.canXOD(p,c))add(c,'X-overDress '+name(c),()=>g.uiCall(p,c,null,'xod'));if(g.odKeys){const w=g.odKeys(p,c);if(w.length)add(c,'overDress '+name(c),k=>g.uiCall(p,c,k,'od'),w)}
  if((d.type==='order'||g.bfPlayable(c))&&d.order!=='blitz'&&g.canPlayOrder(p,c))add(c,'Play '+name(c),()=>g.playOrder(p,c));
  if(d.dualis&&DB.cards[d.dualis]&&DB.cards[d.dualis].order!=='blitz')add(c,'Play as order: '+DB.cards[d.dualis].name,()=>g.playDualis(p,c));act(c,'hand')}
 for(const c of[...p.drop]){const d=D(c);if(d.type==='order'&&(c.__playDrop===g.turnNo||(window.VG.hooksOf(d)||{}).dropPlay)&&g.canPlayOrder(p,c))add(c,'Play '+name(c)+' from drop',()=>g.playOrder(p,c));act(c,'drop')}
 for(const k of Object.keys(p.circles)){const u=p.circles[k].u;if(!u)continue;act(u,k==='VC'?'VC':k,'field');if(k!=='VC'&&COL[k]!==undefined){const o=k[0]==='B'?FRONT[COL[k]]:BACK[COL[k]];if(o!=='VC'&&!p.circles[o].lock&&!p.circles[k].lock&&!u.noMove)add(u,'Move '+name(u),()=>g.uiMove(p,k,o))}}
 for(const z of['soul','damage','bind','orderZone','crest','gzone','automod','scouted','docked','monBox'])for(const c of[...(p[z==='crest'?'crestZone':z]||[])])if(c&&c.id)act(c,z);
 try{if(g.canFreePrison(p))add(prison(p.opp),'Free your imprisoned cards',()=>g.freePrison(p))}catch(e){}try{if(g.canMbSwap(p))add(null,'Swap with the Monster Box',()=>g.mbSwap(p))}catch(e){}
 return A}
function deck(main,extra,start){const cards={},gzone={},ride=[];let fmt='';for(const n of main){const s=SLUG.get(n);if(!s)throw Error('unknown card '+n);cards[s]=(cards[s]||0)+1}
 for(const n of extra){const s=SLUG.get(n);if(!s)continue;if(DB.cards[s].gunit)gzone[s]=(gzone[s]||0)+1;else ride[DB.cards[s].grade]=s}
 const c0=DB.cards[SLUG.get(main[0])];const F=[...new Set(main.map(n=>DB.cards[SLUG.get(n)].format))];fmt=F.includes('Premium')?'Premium':F.includes('V Premium')?'V Premium':'Standard';
 const cc={};for(const n of main){const k=DB.cards[SLUG.get(n)].clan;if(k&&!['Nationless','No Clan','Any','Cray Elemental','Etranger'].includes(k))cc[k]=(cc[k]||0)+1}
 const dk={name:'Deck',format:fmt,clan:Object.keys(cc).sort((a,b)=>cc[b]-cc[a])[0]||c0.clan,cards,gdeck:gzone};if(fmt==='Standard'){if([0,1,2,3].some(i=>!ride[i]))throw Error('A Standard deck needs four ride units (grade 0 to 3) in the extra deck.');dk.ride=ride;dk.rideDeck=ride;dk.starter=ride[0];dk.crest=SLUG.get(GEN)||'energy-generator'}
 else{if(ride[0])cards[ride[0]]=(cards[ride[0]]||0)+1;const G0=Object.keys(cards).filter(s=>DB.cards[s].grade===0&&DB.cards[s].type==='normal');let st=SLUG.get(start)||ride[0]||G0.find(s=>/rode upon|Forerunner|rides this unit/i.test(DB.cards[s].text||''))||G0.find(s=>cards[s]===1)||G0[0];if(!st)throw Error('This deck has no grade 0 starter.');dk.starter=st}return dk}
async function init(l){const f=l.split('|');const[seed,c0,c1,fst]=f[0].split(' ').slice(1).map(Number);let sd=(seed>>>0)||1;Math.random=()=>{sd=(sd+0x6D2B79F5)|0;let t=Math.imul(sd^sd>>>15,1|sd);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296};
 const n=s=>(s||'').split(' ').filter(Boolean).map(Number);const mk=()=>[deck(n(f[1]),n(f[2]),+f[5]),deck(n(f[3]),n(f[4]),+f[6])];let dks=mk();
 {const F=dks.map(d=>d.format),w=F.includes('Premium')?'Premium':F.includes('V Premium')?'V Premium':'Standard';if(w!==FMT){boot(w);dks=mk()}}
 g=new Game(dks,['Player 1',c1?'Vanguard CPU':'Player 2'],[!!c0,!!c1],{io,ui:()=>snap(),log:()=>{}});window.__G=g;stage=fst?1:0;g.firstMode=fst?'me':'rps';/* a room already settled who goes first: fighter 0 */{const L=g.log.bind(g);g.log=(m,...r)=>{if(m&&fxS.length){const e=fxS[fxS.length-1];if(r[0]==='fx')fxHit(e);else if(!/chooses not|does not pay|no longer meets|already used|not met|cannot|failed/i.test(m))e.said=true}const res=L(m,...r);if(m&&logQ.length<40){const t=String(m).replace(/<[^>]*>/g,'').replace('a Overshield Ticket ticket','an Overshield Ticket'),e=g.logs[g.logs.length-1],w=tell(t,e&&e.cards);logQ.push({m:t.slice(0,160),n:w.main});for(const id of w.more.slice(0,12))logQ.push({m:'      > '+D({id}).name,n:NUM.get(id)})}if(/ chooses to go (first|second)\.$/.test(m))stage=Math.max(stage,1);if(/ goes first\.$/.test(m)){stage=2;if(CHEAT)cheat()}return res}}blips();if(process.env.VGPICK)global.__g=g;
 try{await g.start()}catch(e){console.error(e);send('err='+S(e.message));return}
 snap();const w=g.over&&g.over.winner?g.over.winner.i:2;send('over='+w+',why='+S(g.over&&g.over.why)+',log='+(g.logs||[]).length)}
// "decks": the fighter's saved decks (deck/*.ydk, .sdk, .vdk, .pdk made in the Decks screen) whose cards are all Vanguard cards, each with
// the format its cards belong to (Premium > V Premium > Standard), so the game needs no format menu.
function saved(){const dir=path.join(process.cwd(),'deck');const L=[];let files=[];try{files=fs.readdirSync(dir).filter(f=>/\.(ydk|sdk|vdk|pdk)$/i.test(f)).sort()}catch(e){}
 for(const f of files){try{const m=[],x=[];let z=null;for(const ln of fs.readFileSync(path.join(dir,f),'utf8').split(/\r?\n/)){const t=ln.trim();if(t==='#main')z=m;else if(t==='#extra')z=x;else if(t[0]==='!')z=null;else if(z&&/^\d+$/.test(t))z.push(+t)}
   if(!m.length||![...m,...x].every(n=>SLUG.has(n)&&DB.cards[SLUG.get(n)]))continue;const F=new Set([...m,...x].map(n=>DB.cards[SLUG.get(n)].format));
   L.push('{n='+S(f.replace(/\.(ydk|sdk|vdk|pdk)$/i,'').slice(0,60))+',f="'+(F.has('Premium')?'Premium':F.has('V Premium')?'V Premium':'Standard')+'",m={'+m.join(',')+'},x={'+x.join(',')+'}}')}catch(e){console.error(e)}}
 process.stdout.write('{decks={'+L.join(',')+'}}\n')}
// Fight recorder: the last ten fights (start number, decks, answers) in vanguard-engine/fights/, only on this PC. The same lines give the
// same fight again (vanguard/tests/replay.js), so something odd can be looked at exactly as it happened.
let recF='';const rec=l=>{if(process.env.VG_NOREC)return;try{const dir=path.join(process.cwd(),'vanguard-engine','fights');if(l.startsWith('init ')){fs.mkdirSync(dir,{recursive:true});recF=path.join(dir,new Date().toISOString().slice(0,19).replace(/[:T]/g,'-')+'-'+process.pid+'.txt');
 for(const f of fs.readdirSync(dir).filter(f=>/^\d{4}-.*\.txt$/.test(f)).sort().slice(0,-9))fs.unlinkSync(path.join(dir,f));let v='';try{v=fs.readFileSync(path.join(__dirname,'version.txt'),'utf8').trim()}catch(e){}fs.writeFileSync(recF,'engine '+v+(CHEAT?' test '+CHEAT.trim():'')+'\n'+l+'\n')}
 else if(recF&&l[0]==='a')fs.appendFileSync(recF,l+'\n')}catch(e){}};
rl.createInterface({input:process.stdin}).on('line',l=>{try{rec(l);if(l==='decks')saved();else if(l.startsWith('init '))init(l).catch(e=>{console.error(e);send('err='+S(e.message))});else if(l.startsWith('a')&&answer){const f=answer;answer=null;f(l.split(' ').slice(1).map(Number))}}catch(e){console.error(e);send('err='+S(e.message))}}).on('close',()=>process.exit(0));
