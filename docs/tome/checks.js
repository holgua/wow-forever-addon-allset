// The book asked, for its checks (scripts/tome_draft.py, tests/areas/tome_checks.py): every chapter with plain inputs, the
// fixed set whose results each edition keeps, the laws with random cases, and a chapter's cases for the blind rebuild. It
// runs player.js and party.js as they are and works nothing of the math out itself. Not part of the page.
const askTome=(N,playerText,partyText,D)=>{
const T=new Function('M',playerText+`
return{S,M,SL,PH,FI,DU,BA,RUN,TWO,READ,ROLE,WAITS,best,mix,cost,both,all,brk,colorOf,band,avg,lost,gear,limit,itemWear,potionCounts,foodCounts,petEats,minAvgMax,readingCounts,durabilityStep,experienceStep,experienceSent,slotCounts,slotFrom,say,gr,most,wt,off,part,share,broken,
get v(){return V},set v(x){V=x},get own(){return OWN},set own(x){OWN=x}}`)(N.player);
const Q=new Function('M','PYR','D',partyText+`
return{value,impact,fightImpact,impactIn,partyImpact,hold,ratio,score,standIns,typical,powerOf,fightOf,pullOf,bossOf,needs,grade,phrase,start,lastLevel,paying,rate,partyLevel,steps,grayTo,killXp,eachGets,runXp,restXp,countRuns,runsFor,sum,PAIR}`)(N.party,{colors:N.player.readinessColors,phrases:N.player.phrases},D);
const at=Object.fromEntries(T.S.map((q,i)=>[q[0],i])),COLORS=['green','orange','red'],RARITY=Object.keys(N.player.itemAge.rarityLife),GREEN=N.player.readinessColors.green;
const add=(l,f)=>l.reduce((n,x)=>n+(f(x)?x[x.length-1]:0),0);

// Part 1. A player: v (a signal's readings as the book has them; a signal left out is at its best), waits (signals not known
// yet), level, kind (weapon user, tank, caster or healer, Hunter), items (17 in the book's order, or by slot; one left out is
// new), low (the most worn item), kit, max, pet, petFood (what is in the bags; else v says how many count)
const player=p=>{
const l=p.level??60,k=p.kind==null?p.v?.Fit?.[1]??0:T.ROLE.findIndex(r=>r.toLowerCase()==p.kind.toLowerCase());
if(k<0)throw Error('no kind '+p.kind);
T.WAITS.clear();T.v=T.best();T.v[T.FI]=[l,k,0,0,0,0,0];T.v[T.BA][1]=l;
const count=p.kit&&{'Healing potions':add(p.kit,([a,n,r])=>a=='health'&&T.potionCounts(n,l,r,p.max[0])),'Mana potions':add(p.kit,([a,n,r])=>a=='mana'&&T.potionCounts(n,l,r,p.max[1])),
Drinks:add(p.kit,([a,n])=>a=='drink'&&T.foodCounts(n,l)),'Pet food':add(p.petFood,([n])=>T.petEats(n,p.pet))};
for(const s in p.v||{}){if(!(s in at))throw Error('no signal '+s);if(p.v[s])T.v[at[s]]=count&&s in count?[count[s],...p.v[s].slice(1)]:[...p.v[s],...T.v[at[s]].slice(p.v[s].length)]}
if(p.low!=null)T.v[T.DU]=[p.low,0,0,0,0,0,0];
for(const s of p.waits||[])T.WAITS.add(at[s]);
const items=Array.isArray(p.items)?p.items:T.SL.map(s=>{const x=(p.items||{})[s[0]]??(p.items||{}).all??{};return x=='empty'?{empty:true,can:true}:{behind:0,...x,rarity:x.rarity==null?2:RARITY.indexOf(x.rarity)}});
T.own={wear:items.map((x,i)=>x.behind!=null?T.itemWear(x,l):x.empty&&(x.can||x.up)&&T.slotCounts(T.SL[i][2],l,x.up)?100:null),broken:items.map(x=>!!x.broken)};
if(T.own.wear.every(x=>x==null))T.WAITS.add(at.Fit);
const m=T.mix(),color={},known=T.S.map(q=>q[0]).filter(s=>!T.WAITS.has(at[s]));
for(const s of known)if(!p.v||!(s in p.v)||p.v[s])color[s]=T.colorOf(at[s]);
return{...m,phrase:Q.phrase(m.shown),grade:T.gr(m.shown),fit:100-(T.avg(k,T.own.wear)??0),gearLoses:T.WAITS.has(at.Fit)?0:T.cost(T.FI),brokenLoses:T.both(T.DU),repair:T.cost(T.DU),color,counts:count||{},reads:{latency:T.READ.Network(T.v[at.Network]),'bags-share':T.READ.Bags(T.v[T.BA]),conjures:!!T.v[at.Drinks][1],waits:T.S.map(q=>q[0]).filter(s=>T.WAITS.has(at[s])).join(', ')||'none'},
waits:T.S.map(q=>q[0]).filter(s=>T.WAITS.has(at[s])),power1:T.S.map((q,i)=>q[3]?T.both(i):T.cost(i)),minutes1:T.S.map((q,i)=>q[3]?T.cost(i):0),all1:T.S.map((q,i)=>T.all(i))}};

// Part 4. What is measured: a list of stretches, [seconds, value or the values in turn, "loading", "afk" or "still"], read every
// so many seconds; cap: the game's framerate cap in the background. A reading as the formulas take it, and what they give
const stretches=(l,every,cap)=>{const out=[];let end=0,loaded=null,was=0;l=l.map(([s,v,is])=>{const a=end;return{a,end:end+=s,v:[v].flat(),is}});
for(let t=every;t<=end;t+=every){const i=l.findIndex(x=>t<=x.end),x=l[i];if(x.is=='loading')loaded=x.end;out.push({at:t,value:x.v[was++%x.v.length],loaded:loaded==null?null:Math.max(0,t-loaded),afk:x.is=='afk',still:x.is=='still'?t-x.a:0,...(cap!=null?{cap}:{})})}return out};
const measured=p=>Object.fromEntries(['framerate','latency'].filter(k=>p[k]).map(k=>{const l=stretches(p[k],N.player.measured.every[k],p.cap),now=l.length?l[l.length-1].at:0;return[k,T.minAvgMax(l.filter(r=>T.readingCounts(r,k=='latency')),now)]}));

// Part 2. A party's members: { role, level, power }; a fight: a list of [level, Power]
const typical=m=>({...m,power:m.power??N.party.typical.power}),near=x=>x===Infinity?'endless':x;
const dungeon=d=>typeof d=='string'?D.find(x=>x.id==d||x.name==d):d;
const bout=f=>Array.isArray(f)?f:Q.fightOf(f);
const ask={
readiness:p=>{const m=player(p);return{power:m.power,pace:m.pace,readiness:m.readiness,shown:m.shown,phrase:m.phrase,color:COLORS[['good','warn','bad'].indexOf(m.grade)]}},
power:p=>p.potion?{counts:T.potionCounts(p.potion.needs,p.level,p.potion.restores,p.potion.full)}:p.drink?{counts:T.foodCounts(p.drink.needs,p.level)}:p.petFood&&!p.v?{counts:T.petEats(p.petFood.item,p.pet)}:{power:player(p).power},
gear:p=>{const m=player(p);return{fit:m.fit,gearLoses:m.gearLoses,brokenLoses:m.brokenLoses,repair:m.repair}},
pace:p=>{const m=player(p);return{minutes:m.minutes,pace:m.pace}},
colors:p=>{const m=player(p);return Object.fromEntries(Object.entries(m.color).filter(([s])=>s in(p.v||{})||s=='Fit'&&p.items||s=='Durability'&&p.low!=null).map(([s,c])=>[s,COLORS[c]]))},
impact:p=>{const o={},ms=(p.members||[]).map(typical);if(p.member)o.own=Q.impact(typical(p.member));if(p.fight)o.fight=Q.fightImpact(p.fight);if(p.member&&p.fight)o.against=Q.impactIn(p.fight,typical(p.member));if(ms.length)o.party=Q.partyImpact(p.fight,ms);return o},
'boss-power':p=>{const f=bout(p);return{parts:f,power:Q.sum(f.map(x=>x[1]))}},
score:p=>{const d=p.dungeon?dungeon(p.dungeon):{fights:[{byHand:p.pull},{byHand:p.boss||p.pull}],pull:0,boss:1,kills:p.kills},r=Q.rate(d,p.members.map(typical));
return{enemies:near(r[r.worse]),worse:r.worse,score:r.ready,pays:r.xpShare,greyed:r.noXp,seats:r.all.map(m=>`${m.role} ${m.level}`)}},
experience:p=>{const o={},d=p.dungeon?dungeon(p.dungeon):{kills:p.kills};if(p.level)o.gray=Q.grayTo(p.level);if(p.levels)o.pays=Q.paying(d,p.levels.map(level=>({level})));else if(!p.level)o.last=Q.lastLevel(d);return o},
measured:p=>p.durability?{judged:T.durabilityStep(...p.durability)}:p.experience?T.experienceSent(...p.experience):Object.values(measured(p))[0]||{min:null},
runs:p=>{if(p.enemy)return{each:Q.killXp(p.level,p.enemy)*Q.eachGets()};const r=p.dungeon?Q.runsFor(p.side).find(r=>r.d.name==p.dungeon):Q.countRuns(p,p.levels,p.quests||0,p.others||[]);return{fewest:r.rested.runs,most:r.tired.runs}},
'start-level':p=>{const d=p.dungeon?dungeon(p.dungeon):{fights:[{byHand:p.pull},{byHand:p.boss||p.pull}],pull:0,boss:1};return{start:Q.start(d,p.last),green:Math.max(Q.needs(Q.pullOf(d),GREEN),Q.needs(Q.bossOf(d),GREEN))}}};

// The fixed set: what the math gives for its players, its parties and every dungeon, by the value of the chain
const few=x=>typeof x=='number'?+x.toFixed(4):x;
const results=set=>{const R={},put=(v,c,x)=>(R[v]=R[v]||{})[c]=few(x);
const P=Object.fromEntries(Object.entries(set.players).map(([n,p])=>[n,player(p)]));
for(const n in P){const m=P[n];for(const s in m.counts)if(set.players[n].v[s])put('counts',`${n}, ${s}`,m.counts[s]);for(const[v,x]of Object.entries(m.reads))put(v,n,x);put('fit',n,m.fit);put('gear-loses',n,m.gearLoses);put('broken-loses',n,m.brokenLoses);put('repair',n,m.repair);put('power',n,m.power);put('minutes',n,m.minutes);put('pace',n,m.pace);put('readiness',n,m.readiness);put('shown',n,m.shown);put('phrase',n,m.phrase);put('score-color',n,m.grade);
put('colors',n,Object.entries(m.color).map(([s,c])=>`${s} ${COLORS[c]}`).join(', '))}
// one signal alone, on and beside the numbers it turns at: Fit's reading is how far every item is behind, Durability's the most worn item
for(const s in set.readings)for(const r of set.readings[s]){const m=player(s=='Fit'?{items:{all:{behind:r[0]}}}:s=='Durability'?{low:r[0]}:{v:{[s]:r}}),c=`${s} ${r.join(', ')}`;put('colors',c,COLORS[m.color[s]]);put('readiness',c,m.readiness);put('shown',c,m.shown);put('score-color',c,m.grade)}
// what is measured, and what it does to the player it was measured on
const three=m=>m?`${m.min}, ${m.avg}, ${m.max} from ${m.readings} readings over ${m.minutes} min`:'none';
for(const[n,p]of Object.entries(set.measured?.sessions||{})){const m=measured(p),v={};for(const k in m)put('min-avg-max',`${n}, ${k}`,three(m[k]));if(m.framerate)v.Framerate=[m.framerate.avg];if(m.latency)v.Network=[m.latency.avg,m.latency.max];const q=player({v});put('latency',n,q.reads.latency);put('power',n,q.power);put('colors',n,Object.keys(v).map(s=>`${s} ${COLORS[q.color[s]]}`).join(', ')||'none')}
for(const[a,b]of set.measured?.durability||[]){const s=T.durabilityStep(a,b),m=player({low:s}),c=`${a} of ${b} points`;put('durability-judged',c,s);put('repair',c,m.repair);put('minutes',c,m.minutes);put('pace',c,m.pace);put('colors',c,COLORS[m.color.Durability])}
for(const[h,f,r]of set.measured?.experience||[]){const x=T.experienceSent(h,f,r);put('experience-sent',`${h} of ${f}, rested ${r}`,`${x.done}% done, ${x.left} of ${x.all} left, rested ${x.rest}`)}
for(let l=1;l<=N.party.experience.maxLevel;l++)put('gray','level '+l,Q.grayTo(l));
// a kill at every player level: the lowest enemy that isn't gray, one of their own level, one far above; and the runs
for(let l=1;l<=N.party.experience.maxLevel;l++){for(const e of new Set([Q.grayTo(l)+1,l,l+9]))put('kill-xp',`level ${l}, enemy ${e}`,Q.killXp(l,e)*Q.eachGets());if(l<N.party.experience.maxLevel)put('rest-xp','level '+l,Q.restXp(l))}
for(const side of['Alliance','Horde'])for(const r of Q.runsFor(side)){const a=r.rows[0],z=r.rows[r.rows.length-1];for(const x of new Set([a,z]))put('run-xp',`${r.d.name}, level ${x.l}`,x.tired);put('runs',`${r.d.name}, ${side}`,[...new Set([r.rested.runs,r.tired.runs])].join('–'))}
const parties=Object.entries(set.parties).map(([n,ms])=>[n,ms.map(m=>typical(m.player?{...m,power:P[m.player].power}:m))]);
for(const[n,ms]of parties)ms.forEach((m,i)=>put('impact',`${n}, ${i+1}`,Q.impact(m)));
for(const d of D){const p=Q.pullOf(d),b=Q.bossOf(d);d.fights.forEach((f,i)=>{const q=Q.fightOf(f);if(q){put('boss-power',`${d.name}, ${f.name}`,Q.sum(q.map(x=>x[1])));put('fight-impact',`${d.name}, ${f.name}`,Q.fightImpact(q));const s=Q.sum(Q.steps(f).map(x=>x.im));if(!(Math.abs(s-Q.fightImpact(q))<1e-6*s))put('fight-impact',`${d.name}, ${f.name}, its steps`,s)}});
if(d.pack)put('fight-impact',`${d.name}, the pack`,Q.sum(Q.steps({pack:d.pack}).map(x=>x.im))==Q.fightImpact(p)?Q.fightImpact(p):NaN);
put('start',d.name,Q.start(d));put('last',d.name,Q.lastLevel(d));put('needs',d.name+', hardest pull',Q.needs(p,GREEN));put('needs',d.name+', highest boss',Q.needs(b,GREEN));
for(const[n,ms]of parties){const r=Q.rate(d,ms),c=`${n} on ${d.name}`;put('score',c,r.ready);put('score-says',c,`${Q.phrase(r.ready)}, ${Q.grade(r.ready)}, ${r.worse}${r.noXp?', greyed out':''}`);put('party-impact',c,Q.partyImpact(r.worse=='pull'?p:b,r.all));put('pays',c,r.xpShare);put('party-level',c,Q.partyLevel(d,r))}}
return R};

// Random cases, always the same ones
const dice=seed=>{let a=seed;const r=()=>{a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296};
return{r,int:(a,b)=>a+Math.floor(r()*(b-a+1)),one:l=>l[Math.floor(r()*l.length)],is:p=>r()<p}};
const PLAIN=T.S.map((q,i)=>i).filter(i=>i!=T.FI&&i!=T.DU),CAN=T.SL.map(s=>s[3]),clone=x=>JSON.parse(JSON.stringify(x));
const reading=(z,i,l)=>{const n=T.S[i][0],R=T.S[i][5].map(x=>x.max-x.min>60?Math.round(x.min+(x.max-x.min)*z.r()**2):z.int(x.min,x.max));if(n=='Network'){R.sort((a,b)=>a-b)}if(n=='Bags')R[1]=l;return R};
const somebody=z=>{const l=z.int(1,60),p={level:l,kind:z.one(T.ROLE),v:{},waits:[]};
for(const i of PLAIN){const n=T.S[i][0];if(z.is(.7))p.v[n]=reading(z,i,l);if(z.is(.03))p.waits.push(n)}
p.items=T.SL.map((s,i)=>z.is(.12)?{empty:true,can:true}:{behind:z.is(.3)?0:z.int(0,Math.min(l-1,24)),rarity:z.int(0,5),relic:i==16&&z.is(.3),better:z.is(.1)?z.int(1,30):null,broken:!!CAN[i]&&z.is(.04)});
p.items.forEach(x=>x.up=x.better!=null);p.low=p.items.some(x=>x.broken)?0:z.one([100,z.int(1,100),z.int(1,60)]);return p};
// one thing about a player worse: a signal's reading, an item, the durability
const worse=(z,p)=>{const q=clone(p),k=z.int(0,PLAIN.length+2);if(k<PLAIN.length){const i=PLAIN[k],n=T.S[i][0],R=T.S[i][5];if(!q.v[n]||q.waits.includes(n))return null;const j=n=='Bags'?0:z.int(0,R.length-1),x=R[j],up=n=='Network'||x.worst>x.best,a=q.v[n];
a[j]=up?z.int(a[j],Math.max(a[j],x.max)):z.int(Math.min(a[j],x.min),a[j]);if(n=='Network'&&a[1]<a[0])a[1]=a[0];return{q,what:n}}
if(k==PLAIN.length){q.low=z.int(0,q.low);return{q,what:'Durability'}}
const i=z.int(0,16),x=q.items[i];if(x.empty)return null;if(k==PLAIN.length+1){x.behind=Math.min(q.level-1,x.behind+z.int(1,6));return{q,what:'older '+T.SL[i][0]}}
if(z.is(.5)&&CAN[i]){x.broken=true;q.low=0;return{q,what:'broken '+T.SL[i][0]}}q.items[i]={empty:true,can:true,up:x.up};return{q,what:'no '+T.SL[i][0],slot:i}};
// readings of a few minutes, with everything in them that doesn't count; true when it is latency
const lately=z=>{const lat=z.is(.3),cap=z.is(.7)?z.one([8,30,60]):null,s=[];for(let k=z.int(1,5);k--;)s.push([lat?30*z.int(1,8):z.int(3,25),[...Array(z.int(1,6))].map(()=>lat?(z.is(.1)?0:z.int(15,z.is(.2)?900:120)):+(cap!=null&&z.is(.4)?cap+z.one([-.2,0,.3,.5,.6]):z.int(40,1300)/10).toFixed(1)),z.one(['','','loading','afk','still'])]);return[stretches(s,lat?30:1,cap),lat]};
const party=(z,l,n)=>{const all=['Tank','Healer','Damage','Damage','Damage'],o=z.is(.6)?all:all.map(()=>z.one(all));return o.slice(0,n||5).map(role=>({role,level:Math.max(1,Math.min(60,l+z.int(-4,4))),power:z.int(1,100)}))};
const starts=new Map,bouts=z=>{const d=z.one(D);if(!starts.has(d))starts.set(d,Q.start(d));return{d,l:Math.max(6,Math.min(60,starts.get(d)+z.int(-6,6)))}};
const EPS=1e-9,rate=(d,ms)=>Q.rate(d,ms),SAY=x=>JSON.stringify(x);

// The laws, by their id in checks.json: each tries n random cases and gives the ones that break it, [case, the id of the
// exception it falls under or null]
const LAWS={
'worse-value':(z,n,o)=>{for(;n--;){const p=somebody(z),w=worse(z,p);if(!w)continue;const a=player(p).readiness,b=player(w.q).readiness;if(b>a+EPS)o(`${w.what}: ${a.toFixed(2)} to ${b.toFixed(2)}, ${SAY(p)}`,w.slot!=null&&!T.slotCounts(T.SL[w.slot][2],p.level,p.items[w.slot].up)?'slot-not-counting':null)}},
'two-sides':(z,n,o)=>{for(;n--;){const p=somebody(z),w=worse(z,p);if(!w)continue;const a=player(p),b=player(w.q),only=T.S[at[w.what]]?.[3]&&!T.TWO[at[w.what]];if(only?a.power!=b.power:!/^(Durability|Soul Shards|broken.*)$/.test(w.what)&&Math.abs(a.pace-b.pace)>EPS)o(`${w.what}: Power ${a.power} to ${b.power}, Pace ${a.pace} to ${b.pace}`)}},
'range':(z,n,o)=>{T.WAITS.clear();for(const[x,s]of[[0,0],[.2,1],[.7,1],[1.6,2],[50.4,50],[99.4,99],[99.9,99],[100,100]])if(T.say(x)!=s)o(`${x} shows ${T.say(x)}`);const full=player({});if(full.shown!=100)o('nothing lost shows '+full.shown);for(const p of[...Array(n)].map(()=>somebody(z)).concat({v:{Framerate:[44]}},{v:{Network:[1000,1000],Framerate:[4],Ammo:[0],'Unspent talent points':[30]},items:{all:'empty'}})){const m=player(p),lost=m.power<100-EPS||m.minutes>EPS||m.waits.length;
if(!(m.power>=0&&m.power<=100&&m.pace>0&&m.pace<=100&&m.shown>=0&&m.shown<=100)||Math.abs(m.shown-m.readiness)>1||(m.shown==100)!=!lost||m.shown==0&&m.readiness>0)o(`${m.power}, ${m.pace}: ${m.shown}`)}},
'power-tops':(z,n,o)=>{for(;n--;){const m=player(somebody(z));if(m.readiness>m.power+EPS)o(`${m.readiness} over ${m.power}`)}},
'most':(z,n,o)=>{for(;n--;){const p=somebody(z),m=player(p);T.S.forEach((q,i)=>{const most=i==T.FI?T.gear(T.v[T.FI][1]):q[3]?(T.TWO[i]?T.TWO[i].max:0):q[1];if(m.power1[i]>most+.5||m.minutes1[i]>q[3]+EPS)o(`${q[0]}: ${m.power1[i]}% and ${m.minutes1[i]} min, at most ${most}% and ${q[3]}`);
const bar=T.part(i)*(i==T.FI?most:T.wt(i)),is=q[3]?T.off(T.cost(i)):T.cost(i);if(Math.abs(bar-is)>1e-7)o(`${q[0]}: its bar says ${bar}, it costs ${is}`)})}
// at its worst: every curve at its end, nothing carried, every item gone or broken
for(const k in T.ROLE){T.WAITS.clear();T.own=null;T.v=T.S.map((q,i)=>i==T.FI?[60,+k,21,21,21,21,21]:i==T.DU?[0,1,1,3,4,1,1]:i==T.BA?[0,60]:q[0]=='Network'?[1e6,1e6]:/^(Unspent talent points|AddOns)$/.test(q[0])?[99]:q[5].map(()=>0));
T.S.forEach((q,i)=>{const c=T.cost(i),m=i==T.FI?T.gear(+k):q[3]||q[1];if(Math.abs(c-m)>1e-7||Math.abs(T.wt(i)-(q[3]?100-100*(N.player.runMinutes/(N.player.runMinutes+m))**(N.player.split.pace/N.player.split.power):q[1]))>1e-7||Math.abs(T.part(i)-1)>1e-7)o(`${q[0]} at its worst: ${c} of ${m}, ${T.part(i)} of its bar`)});
T.v[T.FI]=[60,+k,0,0,0,0,0];for(const i in T.TWO)if(Math.abs(T.both(i)-T.TWO[i].max)>.5+EPS&&k==0)o(`${T.S[i][0]} at its worst: ${T.both(i)}% of ${T.TWO[i].max}%`);T.v=T.best();T.S.forEach((q,i)=>{if(T.part(i)!=0)o(q[0]+' at its best fills its bar')})}},
'unknown':(z,n,o)=>{for(;n--;){const p=somebody(z),i=z.one(PLAIN),s=T.S[i][0],q=clone(p),b=clone(p);q.waits=[...new Set([...q.waits,s])];b.waits=b.waits.filter(x=>x!=s);delete b.v[s];const m=player(q),c=player(b);if(Math.abs(m.readiness-c.readiness)>EPS||m.shown==100||s in m.color)o(`${s} not known: ${m.readiness} against ${c.readiness}, shown ${m.shown}`)}},
'alone':(z,n,o)=>{for(;n--;){const i=z.one(PLAIN),s=T.S[i][0],l=z.int(1,60),m=player({level:l,v:{[s]:reading(z,i,l)}});if(Math.abs(100-m.readiness-m.all1[i])>1e-7)o(`${s} alone: ${100-m.readiness} against ${m.all1[i]}`)}},
'slots-sliders':(z,n,o)=>{for(;n--;){const l=z.int(1,60),k=z.int(0,3),ages=[0,1,2,3,4].map(()=>z.int(0,21)),b=[z.is(.2),z.is(.2),z.int(0,z.is(.3)?3:0),z.int(0,z.is(.3)?4:0),z.is(.2),z.is(.2)].map(Number);
const G=i=>k==1&&i==1||k==3&&i<2?4:k==3&&i==16?0:i<2?0:i<5?1:i<9?2:i<11?3:4,cut=i=>i<2?b[i]:i<5?i-2<b[2]:i<9?i-5<b[3]:i==13?b[4]:i==16?b[5]:0;
T.WAITS.clear();T.v=T.best();T.own=null;T.v[T.FI]=[l,k,...ages];T.v[T.DU]=[80,...b];T.v[T.BA][1]=l;const s=[T.READ.Fit(T.v[T.FI]),T.cost(T.FI),T.both(T.DU),T.cost(T.DU)],B=T.broken(T.v[T.DU]);if(B.some((x,i)=>!!x!=!!cut(i)))o(`broken ${b}: ${B}`);
const m=player({level:l,kind:T.ROLE[k],low:80,items:T.SL.map((q,i)=>ages[G(i)]>20?{empty:true,can:true,broken:!!cut(i)}:{behind:ages[G(i)],rarity:2,broken:!!cut(i)})}),t=[m.fit,m.gearLoses,m.brokenLoses,m.repair];
if(b.some(x=>x)&&m.repair!=player({low:0}).repair)o(`broken ${b}, and the trip to repair is ${m.repair} min`);
if(m.waits.length==0&&s.some((x,i)=>Math.abs(x-t[i])>1e-7))o(`level ${l}, ${T.ROLE[k]}, ${ages}, broken ${b}: ${s} against ${t}`)}},
'shares':(z,n,o)=>{for(;n--;){const v=[z.int(1,60),z.int(0,3),...[0,1,2,3,4].map(()=>z.int(0,21))],d=[80,...[.2,.2].map(x=>+z.is(x)),z.int(0,1),z.int(0,1),+z.is(.2),+z.is(.2)],five=f=>[0,1,2,3,4].reduce((s,k)=>s+f(k),0),a=five(k=>T.share(v[1],k));T.own=null;
if(Math.abs(a-1)>1e-9||[0,1,2,3,4].some(k=>T.share(v[1],k)<0))o(`${T.ROLE[v[1]]}: ${a}`);for(const x of[undefined,d]){const w=T.lost(v,x),p=five(k=>T.lost(v,x,k));if(Math.abs(w-p)>1e-9)o(`${v}, broken ${x}: ${p} of ${w}`)}
const k=z.int(0,4),one=v.map((x,i)=>i>1&&i!=k+2?0:x),w=T.lost(one),p=T.lost(one,null,k);if(Math.abs(w-p)>1e-9)o(`${one}, only group ${k+1}: ${p} of ${w}`)}},
'items':(z,n,o)=>{for(;n--;){const l=z.int(1,60),x={behind:z.int(0,24),rarity:z.int(0,4),better:z.is(.5)?z.int(0,30):null,up:z.is(.5),relic:z.is(.2)},w=T.itemWear(x,l),older=T.itemWear({...x,behind:x.behind+1},l),rarer=T.itemWear({...x,rarity:x.rarity+1},l),pawn=T.itemWear({...x,better:(x.better||0)+1},l),up=T.itemWear(x,l+1);
if(!(w>=0&&w<100))o(`worn ${w}: ${SAY(x)}`);if(older<w-EPS)o('older fits better: '+SAY(x));if(rarer>w+EPS)o('rarer fits worse: '+SAY(x));if(pawn<w-EPS)o('a better one in the bags, and it fits better: '+SAY(x));if(up<w-EPS)o('a higher player level, and it fits better: '+SAY(x))}},
'three-in-order':(z,n,o)=>{for(;n-->0;){const[l,lat]=lately(z),is=l.filter(r=>T.readingCounts(r,lat)),now=l[l.length-1].at+z.int(0,1200),m=T.minAvgMax(is,now);if(!is.length!=!m)o(`${is.length} readings count: ${SAY(m)}`);if(!m)continue;
if(!(m.min<=m.avg&&m.avg<=m.max)||![m.min,m.avg,m.max].every(x=>is.some(r=>Math.abs(r.value-x)<=.5))||m.minutes<1||m.minutes>N.player.measured.minutes||m.readings>is.length)o(`${SAY(m)}: ${SAY(is)}`);
const i=z.int(0,is.length-1),up=T.minAvgMax(is.map((r,k)=>k==i?{...r,value:r.value+z.int(1,50)}:r),now);if(['min','avg','max'].some(k=>up[k]<m[k]))o(`one reading higher: ${SAY(m)} to ${SAY(up)}`)}},
'round-near':(z,n,o)=>{const D=N.player.measured.durability;for(;n-->0;){const f=z.int(18,165),a=z.int(0,f),s=T.durabilityStep(a,f),x=100*a/f;if(Math.abs(s-x)>D.step/2+EPS||(s==0)!=(a==0)||T.durabilityStep(Math.min(f,a+1),f)<s)o(`${a} of ${f} is judged as ${s}%`);
const all=z.one(N.party.runs.levelUp),h=z.int(0,all-1),r=z.int(0,Math.round(1.5*all)),q=T.experienceSent(h,all,r);if(q.left<=0||q.left-(all-h)>1.5*q.step+EPS||(all-h)-q.left>q.step/2+EPS||q.done<0||q.done>99||Math.abs(q.rest-r)>q.step/2+EPS||T.experienceSent(Math.min(all-1,h+1),all,r).done<q.done)o(`${h} of ${all}, rested ${r}: ${SAY(q)}`)}},
'broken-empty':(z,n,o)=>{for(;n--;){const p=somebody(z),i=z.int(0,16),b=clone(p),e=clone(p);if(!CAN[i]||!T.slotCounts(T.SL[i][2],p.level,false))continue;b.items[i]={behind:3,rarity:2,broken:true};e.items[i]={empty:true,can:true};const x=player(b).power,y=player(e).power;if(Math.abs(x-y)>1e-7)o(`${T.SL[i][0]}: broken ${x}, empty ${y}, ${SAY(p)}`)}},
'worse-color':(z,n,o)=>{for(;n--;){const p=somebody(z),w=worse(z,p);if(!w||!T.S[at[w.what]])continue;const a=player(p).color[w.what],b=player(w.q).color[w.what];if(b<a)o(`${w.what}: ${COLORS[a]} to ${COLORS[b]}, ${SAY(p.v[w.what])} to ${SAY(w.q.v[w.what])}`)}},
'edges':(z,n,o)=>{for(const s in N.player.scales){const c=N.player.scales[s];for(const k in c){const x=c[k],d=1e-6,red=/^red/.test(k),f=y=>T.band(s,y),up=/From$/.test(k),inside=up?x:x-d,out=up?x-d:x;if(red?f(inside)!=2||f(out)==2:f(inside)<1||f(out)>0)o(`${s}, ${k} ${x}`)}}
for(let s=1;s<=100;s++){const g=N.player.readinessColors,c=s>=g.green?'good':s>=g.orange?'warn':'bad';if(T.gr(s)!=c||Q.grade(s)!=c)o('score '+s)}},
'red-costs':(z,n,o)=>{for(const i of PLAIN){const s=T.S[i][0],R=T.S[i][5];for(let k=0;k<n/50;k++){const l=z.int(1,60),v=reading(z,i,l),m=player({level:l,v:{[s]:v}});if(m.color[s]==2&&m.readiness>100-EPS)o(`${s} ${v}`,s=='Pet food'&&v[0]>0?'pet-food':null)}}
for(let q=0;q<=100;q++)if(player({low:q}).color.Durability==2&&player({low:q}).readiness>100-EPS)o('Durability '+q);for(let a=0;a<30;a++){const m=player({items:{all:{behind:a}}});if(m.color.Fit==2&&m.readiness>100-EPS)o('Fit, everything '+a+' levels behind')}},
'phrases':(z,n,o)=>{let was=-1;const by={};for(let s=0;s<=100;s++){const p=Q.phrase(s),k=T.PH.findIndex(x=>x[1]==p);if(k<was)o(`score ${s}: ${p}`);was=k;(by[p]=by[p]||new Set).add(Q.grade(s));if(s==T.PH[k][0]-1||T.PH[k+1]&&s>=T.PH[k+1][0])o(`score ${s}: ${p}`)}for(const p in by)if(by[p].size>1)o(`“${p}” has ${by[p].size} colors`)},
'level-up':(z,n,o)=>{for(;n--;){const{d,l}=bouts(z),ms=party(z,l),i=z.int(0,4);if(ms[i].level>59)continue;const q=clone(ms);q[i].level++;const a=rate(d,ms).fights,b=rate(d,q).fights;if(b<a-EPS)o(`${d.name}: ${a} to ${b}, ${SAY(ms)}`)}},
'power-up':(z,n,o)=>{for(;n--;){const{d,l}=bouts(z),ms=party(z,l),i=z.int(0,4);if(ms[i].power>99)continue;const q=clone(ms);q[i].power++;const a=rate(d,ms).fights,b=rate(d,q).fights;if(b<a-EPS)o(`${d.name}: ${a} to ${b}, ${SAY(ms)}`)}},
'enemy-up':(z,n,o)=>{const F=D.flatMap(d=>d.fights).filter(f=>f.level!=null);for(;n--;){const f=z.one(F),g=clone(f),c=g.counted,k=z.int(0,c?4:1),l=Array.isArray(f.level)?f.level[1]:f.level,ms=party(z,l);if(c){if(k==0)c.health*=1.2;if(k==1)c.damage*=1.2;if(k==2)c.control=c.control+.1;if(k==3)c.helpers.push({level:l,n:1,power:60});if(k==4){if(Array.isArray(g.level))g.level[1]++;else g.level++}}else if(g.byHand){if(k)g.byHand[0][0]++;else g.byHand[0][1]*=1.2}else if(k){if(Array.isArray(g.level))g.level[1]++;else g.level++}else g.adds=(g.adds||0)+1;
const a=Q.score(Q.ratio(Q.fightOf(f),ms)),b=Q.score(Q.ratio(Q.fightOf(g),ms)),x=Q.fightImpact(Q.fightOf(f)),y=Q.fightImpact(Q.fightOf(g));if(b>a+EPS||!(y>x))o(`${f.name}: ${a} to ${b}, Impact ${x} to ${y}`)}},
'order':(z,n,o)=>{for(;n--;){const{d,l}=bouts(z),ms=party(z,l,z.int(1,5)),a=rate(d,ms),b=rate(d,clone(ms).reverse());if(Math.abs(a.fights-b.fights)>1e-7||a.xpShare!=b.xpShare)o(`${d.name}: ${a.fights} and ${b.fights}`)}},
'worse-fight':(z,n,o)=>{for(;n--;){const{d,l}=bouts(z),r=rate(d,party(z,l)),a=Q.score(r.pull),b=Q.score(r.boss);if(!(r.fights>=0&&r.fights<=100)||r.fights!=Math.min(a,b)||Math.abs(r.ready-r.fights)>.5+EPS||Q.score(r[r.worse])!=r.fights)o(`${d.name}: ${a}, ${b}, ${r.fights}`)}},
'tank-healer':(z,n,o)=>{for(;n--;){const{d,l}=bouts(z),role=z.one(['Tank','Healer']),ms=party(z,l).map(m=>m.role==role?{...m,role:'Damage'}:m),q=clone(ms),i=ms.findIndex(m=>m.role=='Damage');if(i<0)continue;q[i].role=role;const a=rate(d,ms).fights,b=rate(d,q).fights;if(b<a-EPS)o(`${d.name}, a ${role}: ${a} to ${b}, ${SAY(ms)}`)}},
'one-more':(z,n,o)=>{for(;n--;){const{d,l}=bouts(z),k=z.int(1,4),ms=party(z,l,5),less=ms.slice(0,k),more=ms.slice(0,k+1),s=Q.standIns(less)[0],m=ms[k],a=rate(d,less).fights,b=rate(d,more).fights;if(b<a-EPS)o(`${d.name}: ${a} to ${b}, ${SAY(more)}`,m.role!=s.role?'other-seat':m.power<s.power||m.level<s.level?'weaker-than-typical':null)}},
'one-unit':(z,n,o)=>{for(let l=1;l<=60;l++)if(Math.abs(Q.impact({role:'Damage',level:l,power:100})-Q.fightImpact([[l,100]]))>1e-7)o('level '+l)},
'against':(z,n,o)=>{for(;n--;){const f=[[z.int(5,63),z.int(50,400)],[z.int(5,63),z.int(50,400)]],m=party(z,z.int(5,60))[0],own=Q.impact(m),x=Q.impactIn(f,m),far=Math.max(f[0][0],f[1][0])-m.level;if(x>own+EPS||far<=N.party.impact.cliffAt&&Math.abs(x-own)>1e-7||far>N.party.impact.cliffAt&&!(x<own))o(`${SAY(f)}, ${SAY(m)}: ${x} of ${own}`)}},
'same-story':(z,n,o)=>{for(;n--;){const{d,l}=bouts(z),r=rate(d,party(z,l)),L=Q.partyLevel(d,r),q=r.worse=='pull'?Q.pullOf(d):Q.bossOf(d),g=L>=Q.needs(q,GREEN)-1e-6,or=L>=Q.needs(q,N.player.readinessColors.orange)-1e-6,says=g?'good':or?'warn':'bad',c=Q.grade(r.ready);
if(says!=c)o(`${d.name}: score ${r.fights.toFixed(3)} is ${c}, its level ${L.toFixed(2)} says ${says}`,Q.grade(Math.floor(r.fights))==says?'rounding':null)}},
'start-green':(z,n,o)=>{for(const d of D){const s=Q.start(d),g=l=>Q.grade(rate(d,Q.typical(l)).fights);if(g(s)!='good')o(`${d.name}: at ${s} ${g(s)}`);if(s>1&&g(s-1)=='good')o(`${d.name}: already green at ${s-1}`);const need=Math.max(Q.needs(Q.pullOf(d),GREEN),Q.needs(Q.bossOf(d),GREEN));if(Math.ceil(need-.011)!=s&&s!=Q.lastLevel(d))o(`${d.name}: needs ${need}, starts at ${s}`)}},
'start-last':(z,n,o)=>{for(const d of D)if(Q.start(d)>=Q.lastLevel(d))o(`${d.name}: ${Q.start(d)} to ${Q.lastLevel(d)}`)},
'gray':(z,n,o)=>{const top=N.party.experience.maxLevel;let was=0;for(let l=1;l<=top;l++){const g=Q.grayTo(l);if(g<was||g>=l||l<=5&&g>0)o(`level ${l}: gray up to ${g}, one level lower up to ${was}`);was=g}},
'last-level':(z,n,o)=>{const top=N.party.experience.maxLevel,X=N.party.experience,five=l=>Q.typical(l),bad=(d,name)=>{const e=Q.lastLevel(d);for(let l=1;l<=top;l++){const r=Q.paying(d,five(l));if(l<=e?r<X.worth-EPS:r>=X.worth-EPS)o(`${name}: last level ${e}, at ${l} ${r} of the kills`);if(l<=e&&r<X.share)o(`${name}: greyed out at ${l}, last level ${e}`)}};
for(const d of D)bad(d,d.name);for(let i=0;i<n/20;i++){const a=z.int(5,50),kills=[0,1,2,3,4].slice(0,z.int(1,5)).map(k=>[a+k,z.int(1,40)]);bad({kills},SAY(kills))}},
'experience':(z,n,o)=>{const half=(a,b)=>Q.rate({fights:[{byHand:[[30,100]]}],pull:0,boss:0,kills:[[20,a],[30,b]]},Q.typical(30));if(half(1,1).noXp||!half(3,2).noXp)o('half of the kills give experience, and greyed out is '+half(1,1).noXp);
for(;n--;){const{d}=bouts(z),ms=party(z,z.int(5,60)),i=z.int(0,4),a=rate(d,ms),q=clone(ms);q[i].level=Math.min(60,q[i].level+1);const b=rate(d,q);if(b.xpShare>a.xpShare+EPS||!(a.xpShare>=0&&a.xpShare<=1)||a.noXp!=a.xpShare<N.party.experience.share)o(`${d.name}: ${a.xpShare} to ${b.xpShare}, ${ms.map(m=>m.level)}`)}},
'kill':(z,n,o)=>{const top=N.party.experience.maxLevel;for(let l=1;l<=top;l++)for(let e=1;e<=top+5;e++){const a=Q.killXp(l,e),b=Q.killXp(l,e+1),none=l>=top||e<=Q.grayTo(l);if(b<a-EPS||none!=(a==0)||a<0)o(`level ${l}, enemy ${e}: ${a}, one level higher ${b}`)}},
'fewer-runs':(z,n,o)=>{for(;n--;){const a=z.int(8,54),d={perRun:z.int(20,300),kills:[0,1,2,3,4].slice(0,z.int(1,5)).map(k=>[a+k,z.int(1,40)])},r=[a+z.int(0,3),0];r[1]=Math.min(59,r[0]+z.int(0,4));const q=z.is(.3)?0:z.int(0,60000),x=[...Array(z.int(0,4))].map(()=>{const s=r[0]+z.int(-5,4);return[s,s+z.int(0,8)]});
const go=(d,q,x)=>{const c=Q.countRuns(d,r,q,x);return[c.rested.runs,c.tired.runs]},was=go(d,q,x);if(was[0]>was[1]||was[0]<1)o(`${was}: ${SAY([d,r,q,x])}`);
for(const[what,now]of[['more kills',go({...d,perRun:d.perRun+10},q,x)],['more from quests',go(d,q+2000,x)],['another dungeon',go(d,q,[...x,r])]])if(now[0]>was[0]||now[1]>was[1])o(`${what}: ${was} to ${now}, ${SAY([d,r,q,x])}`)}},
'shared-once':(z,n,o)=>{for(const side of['Alliance','Horde']){const by={};for(const r of Q.runsFor(side))for(const x of r.rows){by[x.l]=(by[x.l]||0)+x.need;if(x.rested>2*x.tired+EPS||x.rested<x.tired)o(`${r.d.name}, level ${x.l}: ${x.tired} to ${x.rested} with rest`)}for(const l in by)if(Math.abs(by[l]-N.party.runs.levelUp[l-1])>1e-6)o(`${side}, level ${l}: ${by[l]}`)}},
'steps':(z,n,o)=>{for(let i=0;i<n/20;i++){const f={byHand:[[z.int(5,60),z.int(50,900)],[z.int(5,60),z.int(50,400)]].slice(0,z.int(1,2))},a=Q.sum(Q.steps(f).map(s=>s.im)),b=Q.fightImpact(Q.fightOf(f));if(!(Math.abs(a-b)<1e-6*b))o(`${SAY(f)}: ${a} of ${b}`)}
for(const d of D)for(const f of[...d.fights,...(d.pack?[{pack:d.pack}]:[])]){const q=f.pack?Q.pullOf(d):Q.fightOf(f);if(!q)continue;const s=Q.steps(f),all=Q.sum(q.map(x=>x[1]))*(1-(f.counted?.control||0));if(Math.abs(Q.sum(s.map(s=>s.im))-Q.fightImpact(q))>1e-6||Math.abs(Q.sum(s.map(s=>s.p||0))-all)>1e-6)o(`${d.name}, ${f.name}`)}}};
const laws=(n,only)=>Object.fromEntries(Object.keys(LAWS).filter(k=>!only||only.includes(k)).map((k,i)=>{const out=[];LAWS[k](dice(1000+i),n,(x,why)=>out.push([x,why||null]));return[k,out]}));

// A chapter's questions for the blind rebuild: what goes in, what the book gives. given: what the chapter takes from others,
// as functions, where a number isn't enough
const named=(p,s)=>Object.fromEntries(T.S[at[s]][5].map((r,k)=>[r.name,p.v[s][k]]).filter(([n])=>n!='Player level')),read=(p,f)=>Object.fromEntries(Object.keys(p.v).filter(s=>!p.waits.includes(s)&&f(at[s])).map(s=>[s,named(p,s)]));
const slot=x=>x.empty?{empty:true,...(x.better!=null?{pawnBetter:x.better}:{})}:{levelsBehind:x.behind,rarity:RARITY[x.rarity],...(x.relic?{relic:true}:{}),...(x.better!=null?{pawnBetter:x.better}:{}),...(x.broken?{broken:true}:{})};
const GIVEN={score:{fightImpact:Q.fightImpact,partyImpact:Q.partyImpact,killsWithExperience:(kills,ms)=>Q.paying({kills},ms)},'start-level':{fightImpact:Q.fightImpact,partyImpact:Q.partyImpact,score:(q,ms)=>Q.score(Q.ratio(q,ms))}};
// from which level a signal counts, as its words say; below it the questions still show the reading
const FROM={'Unspent talent points':'talentPoints','Weapon poison':'weaponPoison','Healing potions':'healingPotions','Mana potions':'manaPotions','Rebirth seeds':'rebirthSeeds','Buff food':'buffFood','Soul Shards':'soulShards',Ankh:'ankh'},early=(s,l)=>s in FROM&&l<N.player[FROM[s]].fromLevel,gated=p=>({...p,waits:[...new Set([...p.waits,...Object.keys(p.v).filter(s=>early(s,p.level))])]});
const CASES={
readiness:z=>{const m=player(z.is(.05)?{}:z.is(.1)?{v:{Framerate:[z.int(38,46)]}}:somebody(z));return[{power:m.power,pace:m.pace,everythingKnown:!m.waits.length},{shown:m.shown,phrase:m.phrase,color:COLORS[['good','warn','bad'].indexOf(m.grade)]}]},
power:z=>{const k=z.int(0,5),l=z.int(5,60);if(k==0){const full=z.int(100,4000),x={needs:Math.max(1,l+z.int(-25,3)),restores:Math.round(full*z.r()*.25),full};return[{level:l,potion:x},{counts:T.potionCounts(x.needs,l,x.restores,x.full)}]}
const p=somebody(z);for(const s in p.v)if(z.is(.6))delete p.v[s];const m=player(gated(p));return[{level:p.level,gearLoses:m.gearLoses,brokenLoses:m.brokenLoses,signals:read(p,i=>!T.S[i][3]||i==at['Soul Shards'])},{power:m.power}]},
gear:z=>{const p=somebody(z),m=player(p);return[{level:p.level,kind:p.kind,mostWornItem:p.low,items:Object.fromEntries(p.items.map((x,i)=>[T.SL[i][0],slot(x)]))},{fit:m.fit,gearLoses:m.gearLoses,brokenLoses:m.brokenLoses,repairMinutes:m.repair}]},
pace:z=>{const p=somebody(z);if(p.v.Drinks?.[1]&&p.level<N.player.drinks.mageFromLevel)p.v.Drinks[1]=0;const m=player(gated(p));return[{level:p.level,repairMinutes:m.repair,signals:read(p,i=>!!T.S[i][3])},{minutes:m.minutes,pace:m.pace}]},
colors:z=>{const i=z.int(0,T.S.length-1),s=T.S[i][0],l=z.int(5,60);if(i==T.FI){const m=player(somebody(z));return[{signal:s,fitOverAllSlots:m.fit},{color:m.waits.includes(s)?null:COLORS[m.color[s]]}]}if(i==T.DU){const x=z.int(0,100);return[{signal:s,mostWornItem:x},{color:COLORS[player({low:x}).color[s]]}]}
const p={level:l,v:{[s]:reading(z,i,l)},waits:[]};return[{signal:s,level:l,readings:named(p,s)},{color:COLORS[player(gated(p)).color[s]]??null}]},
impact:z=>{const l=z.int(8,60),ms=party(z,l),f=[[l+z.int(-3,7),z.int(80,400)],...(z.is(.4)?[[l+z.int(-3,5),z.int(40,200)]]:[])];return[{member:ms[0],fight:f,party:ms},{memberAlone:Q.impact(ms[0]),memberAgainstTheseEnemies:Q.impactIn(f,ms[0]),fight:Q.fightImpact(f),party:Q.partyImpact(f,ms)}]},
'boss-power':z=>{const f=z.one(D.flatMap(d=>d.fights).filter(f=>f.level!=null&&!f.byHand)),c=f.counted;return[{level:Array.isArray(f.level)?f.level[1]:f.level,...(c?{counted:{health:c.health,damage:c.damage,control:c.control,helpers:c.helpers.map(h=>({howMany:h.n,level:h.level,power:h.power}))}}:{counted:null,helpers:f.adds||0})},{impact:Q.fightImpact(Q.fightOf(f))}]},
score:z=>{const{d,l}=bouts(z),ms=party(z,l,z.int(1,5)),e={fights:d.fights,pack:d.pack,pull:d.pull,boss:d.boss,kills:d.kills},r=Q.rate(e,ms);return[{players:ms,hardestPull:Q.pullOf(d),highestBoss:Q.bossOf(d),kills:d.kills||null},{score:r.ready,greyedOut:r.noXp}]},
experience:z=>{const k=z.int(0,2),l=z.int(1,60);if(k==0)return[{playerLevel:l},{highestGrayEnemy:Q.grayTo(l)}];
const a=z.int(5,52),kills=z.is(.4)?z.one(D).kills||null:[...Array(z.int(1,7)).keys()].map(k=>[a+k,z.int(1,60)]);
if(k==1)return[{kills},{lastLevel:Q.lastLevel({kills})}];const m=kills?kills[0][0]+z.int(2,10):l,ms=[0,1,2,3,4].slice(0,z.int(1,5)).map(()=>Math.max(1,Math.min(60,m+z.int(-3,3)+(z.is(.1)?z.int(4,12):0))));return[{kills,partyLevels:ms},{killsWithExperience:Q.paying({kills},ms.map(level=>({level})))}]},
measured:z=>{const k=z.int(0,4),R=N.party.runs.levelUp;if(k==0){const f=z.int(18,165),a=z.is(.1)?0:z.int(1,z.is(.3)?Math.ceil(f/10):f);return[{item:{points:a,full:f}},{judgedAs:T.durabilityStep(a,f)}]}
if(k==1){const full=z.one(R),has=z.is(.3)?z.int(0,300):z.int(0,full-1),rest=z.is(.3)?0:z.int(0,Math.round(1.5*full)),x=T.experienceSent(has,full,rest);return[{experience:{has,levelTakes:full,rested:rest}},{sent:x.all,left:x.left,rested:x.rest,percentDone:x.done}]}
const[l,lat]=lately(z),gap=z.is(.3)?z.int(600,1500):0,half=l.length>>1,now=l[l.length-1].at+gap+(z.is(.2)?z.int(1,1200):0);l.forEach((r,i)=>{if(i>=half)r.at+=gap});const m=T.minAvgMax(l.filter(r=>T.readingCounts(r,lat)),now);
return[{what:lat?'latency':'framerate',...(lat?{}:{backgroundCap:l[0].cap??null}),readings:l.map(r=>({secondsAgo:now-r.at,value:r.value,secondsSinceLoadingScreen:r.loaded,...(lat?{}:{afk:r.afk,secondsUntouched:r.still})}))},m?{min:m.min,avg:m.avg,max:m.max,minutes:m.minutes}:{min:null}]},
runs:z=>{const l=z.int(5,59);if(z.is(.4)){const e=Math.max(1,l+z.int(-14,8));return[{playerLevel:l,enemyLevel:e},{experienceForEachOfFive:Q.killXp(l,e)*Q.eachGets()}]}
const a=z.int(8,52),kills=[0,1,2,3,4,5].slice(0,z.int(1,6)).map(k=>[a+k,z.int(1,60)]),last=Q.lastLevel({kills}),s=Math.min(last,59,a+z.int(0,3)),r=[s,Math.min(last,s+z.int(0,5))],d={perRun:z.int(10,300),kills},q=z.is(.2)?0:z.int(0,50000),x=[...Array(z.int(0,4))].map(()=>{const s=r[0]+z.int(-5,4);return[s,Math.min(60,s+z.int(0,8))]});
const c=Q.countRuns(d,r,q,x);return[{killsPerRun:d.perRun,enemies:kills,startLevel:r[0],lastLevel:r[1],questExperience:q,otherDungeons:x},{fewestRuns:c.rested.runs,mostRuns:c.tired.runs}]},
'start-level':z=>{const d=z.is(.5)?z.one(D):{fights:[{byHand:[[z.int(8,60),z.int(100,900)]]},{byHand:[[z.int(8,60),z.int(100,900)]]}],pull:0,boss:1},last=d.id?Q.lastLevel(d):z.int(20,60);return[{hardestPull:Q.pullOf(d),highestBoss:Q.bossOf(d),lastLevel:last},{start:Q.start(d,last)}]}};
const cases=(c,n,seed=77)=>{const z=dice(seed);return[...Array(n)].map(()=>{const[i,o]=CASES[c](z);return{in:clone(i),out:clone(o)}})};
return{N,T,Q,D,ask,player,measured,typical,results,laws,LAWS,cases,GIVEN,dice,somebody,party,at,COLORS,RARITY}};
