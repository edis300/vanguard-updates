// Deck lists for the deck editor, with the web game's own importer (window.__imp in app.js).
//   node decklist.js import <text file> <out file>    out: "N name", "F format", "M card number", "E card number (ride deck, G zone)", "T message"
//   node decklist.js export <in file> <out file>      in: the same N / M / E lines; out: the list as text
'use strict';
const fs=require('fs'),path=require('path');
const [mode,inF,outF]=process.argv.slice(2);
console.log=console.warn=console.info=console.error=()=>{};
global.window=global;window.__HEADLESS=true;const mem={};
global.localStorage={getItem:k=>mem[k]??null,setItem:(k,v)=>mem[k]=v,removeItem:k=>delete mem[k]};
global.document={addEventListener(){},querySelector(){return null},querySelectorAll(){return[]},getElementById(){return null}};
const SRC=fs.readFileSync(path.join(__dirname,'app.js'),'utf8').replace(/^\uFEFF?window\.__FORMAT='[^']*';/,'');
let FMT='',DB,I;const boot=f=>{if(f===FMT)return;FMT=f;window.__FORMAT=f;(0,eval)(SRC);window.VG.loadDB();DB=window.VG.DB;I=window.__imp};
const MAP=JSON.parse(fs.readFileSync(path.join(__dirname,'cards.json'),'utf8')),SLUG=new Map(MAP.map(r=>[r[0],r[1]])),NUM=new Map(MAP.map(r=>[r[1],r[0]]));
const text=fs.readFileSync(inF,'utf8').replace(/^\uFEFF/,''),NAME={'V Premium':'V-Premium'};
const one=s=>String(s).replace(/\s+/g,' ').trim();
function read(){
 boot('Standard');const p=I.parseDeckText(text),o=[];if(!p.lines.length)return'T No cards found. Copy a deck list first. Each card needs a number, for example "4 Card Name".';
 boot(I.impFormat(p));const r=I.readDeckText(text,''),{dk,bad}=I.rowsToDeck(r),lost=[],main=[],extra=[];
 const put=(L,id,n)=>{const c=NUM.get(id);if(!c){lost.push(DB.cards[id].name);return}for(let i=0;i<n;i++)L.push(c)};
 const T=id=>DB.cards[id].type==='trigger'?1:0,ids=Object.keys(dk.cards).sort((a,b)=>T(a)-T(b)||DB.cards[b].grade-DB.cards[a].grade||DB.cards[a].name.localeCompare(DB.cards[b].name));if(FMT!=='Standard'&&dk.cards[dk.starter])ids.sort((a,b)=>(b===dk.starter)-(a===dk.starter)); // the editor's first grade 0 is the first vanguard
 for(const id of ids)put(main,id,dk.cards[id]);for(const id of dk.ride||[])if(id)put(extra,id,1);for(const id in dk.gdeck||{})put(extra,id,dk.gdeck[id]);
 o.push('N '+one(r.title||r.clan&&r.clan+' deck'||'Imported deck'),'F '+(NAME[FMT]||FMT),...main.map(c=>'M '+c),...extra.map(c=>'E '+c));
 const none=r.rows.filter(w=>!w.pick),near=r.rows.filter(w=>w.pick&&w.st!=='exact');
 for(const w of none)o.push('T Not found: '+one(w.q+' '+w.nm+(w.note?' ('+w.note+')':'')));
 for(const w of near)o.push('T Please check: '+one(w.nm)+' > '+one(DB.cards[w.pick].name));
 for(const b of bad)o.push('T '+one(b));for(const n of lost)o.push('T Not in VangPro 2: '+one(n));
 if(dk.buddy)o.push('T The Buddy Monster is left out: '+one(DB.cards[dk.buddy].name));
 if(FMT==='Standard'&&[0,1,2,3].some(i=>!(dk.ride||[])[i]))o.push('T The ride deck is not complete. Add the missing cards yourself.');
 return o.join('\n')}
function write(){
 let name='Deck';const main=[],extra=[];for(const l of text.split(/\r?\n/)){const v=l.slice(2);if(l[0]==='N')name=one(v);else if(l[0]==='M')main.push(SLUG.get(+v));else if(l[0]==='E')extra.push(SLUG.get(+v))}
 boot('Standard');const known=main.filter(id=>DB.cards[id]),F=new Set(known.map(id=>DB.cards[id].format)),f=F.has('Premium')?'Premium':F.has('V Premium')?'V Premium':'Standard';boot(f);
 const dk={format:f,clan:'',cards:{},gdeck:{}},cc={},ride=[];for(const id of known){dk.cards[id]=(dk.cards[id]||0)+1;const k=DB.cards[id].clan;if(k&&!['Nationless','No Clan','Any','Cray Elemental','Etranger'].includes(k))cc[k]=(cc[k]||0)+1}
 for(const id of extra)if(DB.cards[id]){if(DB.cards[id].gunit)dk.gdeck[id]=(dk.gdeck[id]||0)+1;else ride.push(id)}
 dk.clan=Object.keys(cc).sort((a,b)=>cc[b]-cc[a])[0]||'';const start=id=>DB.cards[id].grade===0&&DB.cards[id].type!=='trigger';
 if(f==='Standard'){if(ride.length){ride.sort((a,b)=>start(b)-start(a)||DB.cards[a].grade-DB.cards[b].grade);dk.ride=ride}}else{for(const id of ride)dk.cards[id]=(dk.cards[id]||0)+1;dk.starter=ride.find(start)||known.find(start)||''}
 return I.deckToText(dk,name)}
let out;try{out=mode==='export'?write():read()}catch(e){out='T The list could not be read: '+one(e&&e.message||e)}
fs.writeFileSync(outF,out,'utf8');
