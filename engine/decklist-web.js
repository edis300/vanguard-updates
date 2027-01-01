// Other ways to import a deck: turned into the plain list decklist.js reads ("Ride deck", "4 Name [#card id]").
//   A link to a deck on vgtopdecks.com, its text list (== RIDE DECK ==) and its Cardfight Connect list (4 card-name-with-dashes).
'use strict';
const fs=require('fs'),path=require('path');
const LINK=/^\s*(?:https?:\/\/)?(?:www\.)?vgtopdecks\.com\/(\S*)\s*$/i;
const words=s=>new Set(String(s||'').normalize('NFKD').toLowerCase().replace(/[\u0300-\u036f]/g,'').match(/[a-z0-9]{3,}/g)||[]);
// Set number without signs, language and rarity: "DZ-TBP02/017EN" and ".../DZ-TBP02-017EN_%28Sample%29.png" are both DZTBP02/017.
const key=s=>{const m=/([A-Z][A-Z0-9-]*?\d+[A-Z]?)[\/_-]([A-Z]{0,4}-?\d{2,3})(?![0-9])/i.exec(s);return m?m[1].replace(/-/g,'').toUpperCase()+'/'+m[2].replace(/-/g,'').toUpperCase():null};
function numbers(SLUG){
 const M=new Map();let t='';for(const f of['expansions/vg-images.tsv',path.join(__dirname,'../expansions/vg-images.tsv'),'repositories/vangpro2/expansions/vg-images.tsv'])try{t=fs.readFileSync(f,'utf8');break}catch(e){}
 for(const l of t.split('\n')){const a=l.trim().split('\t');if(!a[1]||!SLUG.has(+a[0]))continue;for(const u of a.slice(1)){let b='';try{b=decodeURIComponent(u).split('?')[0].split('/').find(x=>/\.(?:png|jpe?g|webp)$/i.test(x))||''}catch(e){continue}const k=key(b);if(k){if(!M.has(k))M.set(k,new Set());M.get(k).add(SLUG.get(+a[0]))}}}
 return M}
async function link(rest,SLUG,card){
 const m=/^decks\/([\w%.-]+?)(?:[?#].*)?\/?$/i.exec(rest);if(!m)return{err:'This link is not one deck. Open the deck on the page and copy its link (vgtopdecks.com/decks/...).'};
 let html='';try{const r=await fetch('https://vgtopdecks.com/decks/'+m[1],{headers:{'User-Agent':'Mozilla/5.0',Accept:'text/html'},signal:AbortSignal.timeout(15000)});if(r.status===404)return{err:'This deck was not found on vgtopdecks.com.'};if(!r.ok)return{err:'vgtopdecks.com did not answer (error '+r.status+'). Copy the deck as text there instead.'};html=await r.text()}catch(e){return{err:'vgtopdecks.com could not be reached. Check your internet connection, or copy the deck as text there.'}}
 const t=html.replace(/\\"/g,'"'),no=(/(\d+)$/.exec(m[1])||[])[1],rows=[];
 const un=s=>{s=String(s||'');for(let i=0;i<2;i++)s=s.replace(/\\u([0-9a-f]{4})/gi,(x,h)=>String.fromCharCode(parseInt(h,16))).replace(/\\\\/g,'\\');return s.replace(/\\(.)/g,'$1')};
 for(const c of t.matchAll(/"deckId":"([^"]*)","cardNo":"([^"]*)","quantity":(\d+),"currentZone":"([^"]*)"/g)){if(no&&c[1]!==no)continue;const w=t.slice(c.index+c[0].length,c.index+c[0].length+1600).split('"deckId":')[0];rows.push({no:c[2],q:+c[3],zone:c[4],cid:(/"cardInfoId":"([^"]*)"/.exec(w)||[])[1]||'',name:un((/"cardName":"(.*?)","cardType"/.exec(w)||[])[1])})}
 if(!rows.length)return{err:'No cards found on this page. Copy the deck as text there instead.'};
 const N=numbers(SLUG),F={},out={r:[],m:[],g:[]};
 for(const c of rows){if(/^(?:energy-generator|crest-)/.test(c.cid))continue;const ask=words(c.name+' '+c.cid);
  // The number says which card it is; a wrong picture address must not win, so the names have to share a word.
  const L=[...(N.get(key(c.no))||[])].map(card).filter(d=>d&&[...words([d.name,d.wiki,d.id].join(' '))].some(w=>ask.has(w))),d=L[0];if(d)F[d.format||'Standard']=(F[d.format||'Standard']||0)+c.q;
  out[/RIDE/.test(c.zone)?'r':/^G_|G_?ZONE|STRIDE|EXTRA/.test(c.zone)?'g':'m'].push(c.q+' '+(d?d.name+' [#'+d.id+']':c.name||c.cid.replace(/-/g,' ')))}
 const f=Object.keys(F).sort((a,b)=>F[b]-F[a])[0],title=un((/<title>([^<|]*)/.exec(html)||[])[1]||'').replace(/&#x27;|&#39;/g,"'").replace(/&amp;/g,'&').replace(/&quot;/g,'"').trim();
 return{text:['Deck: '+(title||'Imported deck'),f?'Format: '+f:'',...(out.r.length?['Ride deck',...out.r]:[]),'Main deck',...out.m,...(out.g.length?['G zone',...out.g]:[])].join('\n')}}
// Lists: line breaks written as the two signs \n, "== MAIN DECK ==" headings, "// Vanguard Deck: name" and the crest of a Cardfight Connect list.
function tidy(text){let t=String(text);if(/\\n\s*\d/.test(t))t=t.replace(/\\r/g,'').replace(/\\n/g,'\n');let after=false;const ride=[];
 const L=t.split(/\r?\n/).map(l=>l.replace(/^\s*=+\s*(.*?)\s*=*\s*$/,'$1').replace(/^\s*\/\/\s*(?:Vanguard\s+)?(Deck\s*:.*)$/i,'$1')).filter(l=>!/^\s*\/\//.test(l)),o=[];
 for(const l of L){if(/^\s*1?\s*x?\s*energy-generator\s*$/i.test(l)){after=true;continue}if(after&&ride.length<4&&/^\s*1\s+[a-z0-9-]+\s*$/.test(l)){ride.push(l);continue}if(l.trim())after=after&&ride.length>0&&ride.length<4;o.push(l)}
 return(ride.length===4?['Ride deck',...ride,'Main deck',...o]:[...ride,...o]).join('\n')}
// A Standard list without a ride deck that is four cards too long: the ride deck are four single cards, grade 0 to 3, that belong together.
function findRide(rows,DB){
 if(rows.some(w=>w.ride)||rows.reduce((n,w)=>n+(w.pick?w.q:0),0)!==54)return;
 const C=[0,1,2,3].map(g=>rows.filter(w=>{const d=w.pick&&DB.cards[w.pick];return d&&w.q===1&&d.grade===g&&d.type==='normal'}).slice(0,8));if(C.some(l=>!l.length))return;
 const sib=(a,b)=>{const x=words(DB.cards[a.pick].name+" "+a.pick+" p"+(DB.cards[a.pick].race||"")),y=words(DB.cards[b.pick].name+" "+b.pick+" p"+(DB.cards[b.pick].race||""));return[...x].filter(w=>y.has(w)).length};let best=null,top=-1;
 for(const a of C[0])for(const b of C[1])for(const c of C[2])for(const d of C[3]){const s=sib(a,b)+sib(b,c)+sib(c,d)+sib(a,d)+(rows.some(w=>w!==d&&w.pick===d.pick)?1.5:0);if(s>top){top=s;best=[a,b,c,d]}}
 for(const w of best)w.ride=true;
 // Ride cards first: their single copy is the one that goes into the ride deck.
 rows.sort((a,b)=>(b.ride?1:0)-(a.ride?1:0))}
module.exports={LINK,link,tidy,findRide};
