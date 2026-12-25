// The book: which chapter is open, the numbers as they are moved, the example player and party that stay the same from
// chapter to chapter, and one tooltip for all of them. Only the open chapter is in the page, so chapters can't get in each
// other's way.
const $=i=>document.getElementById(i),J=i=>JSON.parse($(i).textContent.replace(/</g,''));   // numbers and words, never markup
const NUM=J('json-numbers'),EDITION=structuredClone(NUM),D=J('json-dungeons'),SP=J('json-spells');
const leaf=(o,path)=>path.split('.').reduce((a,k)=>a[k],o);
const leaves=(o,path='')=>Object.entries(o).flatMap(([k,v])=>v&&typeof v=='object'?leaves(v,path+k+'.'):[[path+k,v]]);
const LEAVES=leaves(EDITION);

// Part 1's math on the numbers as they are now. It works some of them out when it starts, so a moved number starts it
// again; the example player goes along
const makePlayer=(M,was)=>{
@PLAYER@
if(was){was.V.forEach((v,i)=>V[i]=v);was.WAITS.forEach(i=>WAITS.add(i));sel=was.sel}
return{get sel(){return sel},set sel(i){sel=i},get K(){return K},set K(k){K=k},V,WAITS,S,M,PH,FI,DU,BA,TWO,SL,GR,ROLE,RUN,FC,HELD,DM,POWER,PACE,READ,TIP,f1,n0,gr,line,limit,itemWear,share100,foodCounts,potionCounts,slotFrom,slotCounts,grp,avg,share,gear,broken,lost,brk,kk,pz,off,wt,cost,all,both,part,mix,band,colorOf,
rows,every,axis,plot,plotAt,setReading,signalBox,fillBox,boxInput,powerCost,powerMost,costAt,grade,pick,text,now,gname,gmax,gnow,shut,gw,slotWear,slotGroups}};
// Part 2's reads every number when it needs it, so it starts once
const makeParty=(M,PYR,D)=>{
@PARTY@
return{S,M,D,G,PAIR,NM,P,X,value,steep,impact,impactIn,fightImpact,partyImpact,hold,ratio,score,standIns,typical,top,powerOf,fightOf,pullOf,bossOf,needs,grade,phrase,start,rate,partyLevel,steps,sum,f1,f2,nf,ni,pc,pw,cap,packOf,two,isOne,byHand,handD,cur,real,seats,clamp,rated,shownFight,sendTo,against,chart,lv,levelNote,cliffT,perLevel,lostBy,drawImpact,levelMarks,levelBar,listed,factions,dungeonOptions}};
@SETS@

let player=makePlayer(NUM.player),stale=false;
// the split, the colors' edges and Part 2 are read when they are needed; any other number starts Part 1's math again
const put=(path,v)=>{const k=path.split('.'),z=k.pop();leaf(NUM,k.join('.'))[z]=v;if(path=='player.split.power')player.K=NUM.player.split.pace=100-v;else if(!/^(party|player\.(split|scales|readinessColors))\./.test(path))stale=true};
const party=D&&makeParty(NUM.party,{colors:NUM.player.readinessColors,phrases:NUM.player.phrases},D);
const ALL=D?D.flatMap(d=>d.fights):[],KNOWN=(()=>{if(!D)return{};const t=party.top,l=ALL.filter(f=>f.level!=null);return{some:Math.min(...l.filter(f=>!f.counted&&!f.kind).map(f=>t(f.level))),all:Math.max(...l.filter(f=>f.counted).map(f=>t(f.level))),recorded:Math.max(...l.filter(f=>f.counted?.recorded).map(f=>t(f.level)))}})();
const B={get player(){if(stale){player=makePlayer(NUM.player,player);stale=false}return player},party,num:NUM,known:KNOWN,fights:ALL,spells:SP,leaf,
sets:()=>[...PLAYER_SETS(NUM.player),...(party?PARTY_SETS(NUM.party,KNOWN):[])].map(([id,title,rows,note,pair])=>({id,title,rows:rows.map(([path,label,lo,hi,step,unit])=>({path,label,lo,hi,step,unit})),note,pair})),
// a number as it is read: 60%, × 1.08, 45 min
show:(v,unit)=>(unit=='share'?Math.round(v*100)+'%':unit=='×'?'× '+ +v.toFixed(3):v.toLocaleString('en',{maximumFractionDigits:3})+(unit||'')).replace(/ /g,'\u00a0'),
get:path=>leaf(NUM,path),was:path=>leaf(EDITION,path),
set(path,v){put(path,v);edition()},
changed:()=>Object.fromEntries(LEAVES.filter(([k,v])=>leaf(NUM,k)!=v).map(([k])=>[k,leaf(NUM,k)])),
reset(){for(const k in B.changed())put(k,leaf(EDITION,k));edition()},
save(){if(!party)return;try{localStorage.setItem(KEY,JSON.stringify({S:party.S,C:B.changed()}))}catch(e){}window.claude?.hot?.snapshot?.(state)},
go:id=>{location.hash=id}};
const KEY='tome-1',state=()=>({S:party?.S,C:B.changed(),V:player.V,W:[...player.WAITS],sel:player.sel});
const load=x=>{if(!x)return;for(const[k,v]of LEAVES)if(x.C&&typeof x.C[k]==typeof v&&k in x.C)B.set(k,x.C[k]);
if(party&&x.S&&D.some(d=>d.id==x.S.d)&&x.S.ms?.length==party.S.ms.length)Object.assign(party.S,x.S);
if(x.V?.length==player.V.length){const p=B.player;x.V.forEach((v,i)=>{if(v.length==p.V[i].length)p.V[i]=v});p.WAITS.clear();x.W?.forEach(i=>p.WAITS.add(i));p.sel=x.sel??p.sel}};

// the chapters: each file calls chapter({title, question, formula, words, uses, open}) or chapter({title, todo, need})
const BOOK={};let adding;const chapter=x=>BOOK[adding]=x;
@CHAPTER_SCRIPTS@
@OPEN@
