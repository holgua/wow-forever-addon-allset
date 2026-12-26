// What more than one chapter of Part 2 shows: the example party (S), the fights as they are named and drawn, and the two
// Impact bars. It works on the party's math above; the chapters draw it.
const f2=x=>(Math.round(x*100)/100).toFixed(2),f1=x=>String(Math.round(x*10)/10),nf=n=>n.toLocaleString('en-US'),ni=x=>x<20?f1(x):nf(Math.round(x)),pc=x=>x>2?'over 200%':Math.round(x*100)+'%',pw=x=>nf(Math.round(x)),cap=s=>s[0].toUpperCase()+s.slice(1);
const packOf=d=>({name:`${['no','one','two','three','four','five'][d.pack.n]} ${d.pack.name}s`,pack:d.pack,level:d.pack.level});
const two=d=>{const p=d.pack?packOf(d):d.fights[d.pull],b=d.fights[d.boss];return p==b?[['pull','Hardest pull and highest boss',b,bossOf(d)]]:[['pull','Hardest pull',p,pullOf(d)],['boss','Highest boss',b,bossOf(d)]]};
const isOne=d=>!d.pack&&d.pull==d.boss,byHand=f=>!f.counted&&!f.pack,handD=d=>d.fights.every(f=>!f.counted);
// the example party. st: yes, no (AllSet can't read them), empty (nobody sits there), me (the example player of Part 1)
const NM=['Aldric','Maelwyn','Brakka','Tobin','Cira'],P=(role,level,power,st)=>({role,level,power,st:st||'yes'});
const S={d:'deadmines',f:'Alliance',o:'level',sel:'p0',ms:[P('Tank',21,92),P('Healer',20,84),P('Damage',19,76),P('Damage',20,90),P('Damage',21,87)]};
const cur=()=>D.find(d=>d.id==S.d),seen=m=>m.st=='no'?{...m,power:M.typical.power}:m.st=='me'?asMember(m):m;
// the example player as a member: level, kind of gear and Power are Part 1's. Its casters heal only on a healer's seat
const asMember=m=>{const p=B.player,[level,kind]=p.V[p.FI];return{...m,level,role:kind==1?'Tank':kind==2&&m.role=='Healer'?'Healer':'Damage',power:p.mix().power}};
// a seat's level or role, moved in Part 2: the example player's moves in Part 1 too
const setSeat=(m,k,v)=>{m[k]=v;if(m.st!='me')return;const p=B.player,V=p.V[p.FI];if(k=='level')p.setReading(p.FI,0,v);else V[1]=v=='Tank'?1:v=='Healer'?2:V[1]==1?0:V[1]};
// which seat the example player has (-1: none), and giving them another one, at its level and in its role
const mySeat=()=>S.ms.findIndex(m=>m.st=='me'),sit=i=>{for(const m of S.ms)if(m.st=='me')m.st='yes';const m=S.ms[i];if(m){m.st='me';setSeat(m,'level',m.level);setSeat(m,'role',m.role)}};
const real=()=>S.ms.filter(m=>m.st!='empty').map(seen);
// every seat as the fights see it, in the seats' order
const seats=()=>{const st=standIns(real());let k=0;return S.ms.map(m=>m.st=='empty'?st[k++]:seen(m))};
const clamp=l=>Math.max(1,Math.min(60,l));
// the party on a dungeon, the fight that is shown (the picked one, else the worse), and another dungeon sent in
const rated=()=>{const d=cur(),r=rate(d,real());if(isOne(d))r.worse='pull';return r};
const shownFight=()=>{const T=two(cur());return T.find(t=>t[0]==(/^(pull|boss)$/.test(S.sel)?S.sel:rated().worse))||T[0]};
const sendTo=id=>{S.d=id;S.b=S.L=null;S.w='pull'};
// how much an enemy counts against a player, by the levels he is above
const against=x=>M.impact.perLevel**x*steep(x);
const chart=(dots,note)=>{const w=360,h=170,x=v=>30+(v+8)/16*(w-40),y=v=>h-22-Math.min(v,6)/6*(h-34);let p='';for(let v=-8;v<=8.01;v+=.25)p+=`${p?'L':'M'}${x(v).toFixed(1)} ${y(against(v)).toFixed(1)}`;return`<h3>What an enemy’s level does</h3><svg viewBox="0 0 ${w} ${h}" role="img" aria-label="${note}">${[0,1,2,4,6].map(v=>`<text x="24" y="${y(v)+4}" text-anchor="end">×${v}</text>`).join('')}<path d="M30 ${y(1)}H${w-10}" stroke="var(--bar)" stroke-dasharray="3 4"/><path d="${p}" fill="none" stroke="var(--ink)" stroke-width="2.5"/>${[...new Set(dots)].map(v=>{const z=Math.max(-8,Math.min(8,v));return`<circle cx="${x(z)}" cy="${y(against(z))}" r="6" fill="var(--hi)" stroke="var(--ink)" stroke-width="2"/>`}).join('')}<text x="30" y="${h-2}">8 levels below</text><text x="${x(0)}" y="${h-2}" text-anchor="middle">same level</text><text x="${w-10}" y="${h-2}" text-anchor="end">8 above</text></svg><small>${note}</small>`};
const lv=n=>n==0?'the same level':Math.abs(n)+(Math.abs(n)==1?' level ':' levels ')+(n>0?'above':'below');
const levelNote=(q,l)=>[...new Set(q.map(p=>p[0]))].map(x=>`Level ${x} is ${lv(x-l)}: × ${f2(against(x-l))}`).join('. ')+'.';
const cliffT=()=>`${M.impact.cliffAt+1} or more levels above`,perLevel=()=>Math.round(100*M.impact.perLevel-100)+'%';
const lostBy=(q,ms)=>{const raw=sum(ms.map(impact)),here=sum(ms.map(m=>impactIn(q,m))),P=partyImpact(q,ms);return{raw,here,P,far:raw-here,miss:here-P}};
/* the party's bar against the fight's, on one scale */
const pieces=f=>steps(f).flatMap(s=>{if(s.id=='adds'&&f.counted)return f.counted.helpers.flatMap(h=>Array.from({length:Math.ceil(h.n)},(_,i)=>['e',cap(h.what).replace(/s$/,h.n>1?'':'s'),Math.min(1,h.n-i)*h.power/100*value(h.level),`${cap(h.what)}${h.n>1?', one of '+h.n:''}: Power ${pw(h.power)} at level ${h.level}.`]));
if(f.pack)return Array.from({length:f.pack.n},()=>['e',f.pack.name,s.im/f.pack.n,`${f.pack.name}, one of ${f.pack.n}: Power ${f.pack.power} at level ${f.pack.level}, an ordinary elite enemy.`]);
return[[s.id=='control'?'c':'e',s.id=='boss'&&/helpers/.test(s.t)?'Boss and helpers':s.id=='boss'?'Boss':s.id=='control'?'Control':'Helpers',s.im,s.id=='control'?`${f.name} and his helpers keep players from acting. That costs the party ${pc(f.counted.control)} of its Impact, the same as ${ni(s.im)} more on this side.`:`${s.t}: Power ${pw(s.p)} at level ${s.lv}.`]]});
const drawImpact=el=>{const ST=seats(),T=two(cur()),[w,,f,q]=shownFight(),E=fightImpact(q),L=lostBy(q,ST),t=L.here?L.P/L.here:0,mx=Math.max(E,L.raw)||1,seg=(c,x,n,tip,v)=>x>mx*.002?`<i class="${c}" style="width:${100*x/mx}%" data-t="seg" data-x="${tip}">${n?`<span>${n}</span><b>${v}</b>`:''}</i>`:'';
el.innerHTML=`<div class="row"><h3>Impact, one unit for both sides</h3>${T.length>1?`<div class="seg">${T.map(([k,x])=>`<button data-s="${k}" aria-pressed="${k==w}">${x}</button>`).join('')}</div>`:''}</div>
<div class="vs"><b>${ni(L.P)}<small>The party</small></b><div class="vb">${ST.map((m,i)=>{const n=S.ms[i].st=='empty'?'Stand-in':NM[i],x=impactIn(q,m)*t;return seg('p',x,n,`${n}, ${m.role.toLowerCase()}: Impact ${ni(impact(m))}. ${ni(x)} of it is left in this fight, after what the party loses.`,ni(x))}).join('')}${seg('l',L.miss,'','Lost to a tank or healer below Power 100, or missing.')}${seg('l',L.far,'',`Lost because enemies are ${cliffT()} a player.`)}</div><small>${[L.miss>=.5&&`${ni(L.miss)} lost to a tank or healer below Power 100, or missing`,L.far>=.5&&`${ni(L.far)} lost because enemies are ${cliffT()}`].filter(Boolean).join('. ')}</small></div>
<div class="vs"><b>${ni(E)}<small>${cap(f.name)}</small></b><div class="vb">${pieces(f).map(([c,n,x,tip])=>seg(c,x,n,tip,ni(x))).join('')}</div><small>${f.counted?'Counted from health, damage and control':f.pack?`Ordinary elite enemies, Power ${f.pack.power} each`:'Set by hand, not counted yet'}</small></div>`;
// a name or a number that doesn't fit its piece is left out, never cut
for(const i of el.querySelectorAll('.vb i')){const[n,b]=i.children;for(const x of[n,b])if(x){x.style.width='fit-content';if(x.offsetWidth+8>i.clientWidth)x.style.visibility='hidden'}}};
/* the scale of levels under every dungeon */
const X=l=>100*(Math.max(8,Math.min(63,l))-8)/55,levelMarks=()=>[10,20,30,40,50,60].map(l=>`<span style="left:${X(l)}%">${l}</span>`).join('');
// a dungeon's bar on it: orange and green for a typical party, up to the last level that gives experience
const levelBar=d=>{const p=pullOf(d),b=bossOf(d),a=Math.max(needs(p,G.orange),needs(b,G.orange)),g=Math.max(needs(p,G.green),needs(b,G.green));const e=lastLevel(d);return{s:start(d,e),e,a,b:g,html:`<i class="warn" style="left:${X(a)}%;width:${Math.max(0,X(g)-X(a))}%"></i><i class="good" style="left:${X(g)}%;width:${Math.max(.6,X(e+1)-X(g))}%"></i>`}};
const listed=()=>D.filter(x=>S.f=='Both'||x.faction=='both'||x.faction==S.f),factions=()=>['Alliance','Horde','Both'].map(x=>`<button data-f="${x}" aria-pressed="${x==S.f}">${x}</button>`).join('');
const dungeonOptions=()=>D.map(d=>`<option value="${d.id}"${d.id==S.d?' selected':''}>${d.name}</option>`).join('');
// what the chapters get of Part 2
return{S,M,D,G,PAIR,NM,P,X,value,steep,impact,impactIn,fightImpact,partyImpact,hold,ratio,score,standIns,typical,top,powerOf,fightOf,pullOf,bossOf,needs,grade,phrase,start,lastLevel,paying,rate,partyLevel,steps,sum,f1,f2,nf,ni,pc,pw,cap,packOf,two,isOne,byHand,handD,cur,seen,setSeat,mySeat,sit,real,seats,clamp,rated,shownFight,sendTo,against,chart,lv,levelNote,cliffT,perLevel,lostBy,drawImpact,levelMarks,levelBar,listed,factions,dungeonOptions,grayTo,killXp,eachGets,spread,runXp,restXp,countRuns,runsFor};
