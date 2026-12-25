// The math of Part 2, a party against a dungeon, both sides in Impact. It uses the party's numbers (M, from numbers.json),
// the player's colors and phrases (PYR) and the dungeons (D), and touches no page element. The add-on does the same in
// DungeonRating.lua; tests/areas/thunder_dome.py runs both on the same parties.
const PAIR=['Tank','Healer','Damage','Damage','Damage'],sum=a=>a.reduce((x,y)=>x+y,0);
// Impact, one unit for both sides: what Power 100 at a level is worth
const value=l=>M.impact.unit*M.impact.perLevel**(l-M.impact.unitLevel);
// a player's own Impact, and an enemy side's: a fight is a list of [level, Power]
const impact=m=>M.roles[m.role]*m.power/100*value(m.level);
const fightImpact=q=>sum(q.map(([l,p])=>p/100*value(l)));
// from M.impact.cliffAt + 1 levels above, enemies land crushing blows and spells miss: a player's Impact counts less against
// them, level by level
const steep=x=>x<=M.impact.cliffAt?1:M.impact.cliff**(x-M.impact.cliffAt);
const impactIn=(q,m)=>impact(m)*fightImpact(q)/sum(q.map(([l,p])=>p/100*value(l)*steep(l-m.level)));
const best=(ms,r)=>Math.max(0,...ms.filter(m=>m.role==r).map(m=>m.power/100));
const hold=(ms,r)=>M.missing+(1-M.missing)*best(ms,r);
const partyImpact=(q,ms)=>sum(ms.map(m=>impactIn(q,m)))*hold(ms,'Tank')*hold(ms,'Healer');
const ratio=(q,ms)=>{const p=partyImpact(q,ms);return p>0?fightImpact(q)/p:Infinity};
const score=r=>{const s=M.score;if(r<=s[0][0])return s[0][1];for(let i=1;i<s.length;i++){const a=s[i-1],b=s[i];if(r<=b[0])return a[1]+(b[1]-a[1])*(r-a[0])/(b[0]-a[0])}return s[s.length-1][1]};
// the empty seats: a missing tank first, then a missing healer, then damage, at the party's average level rounded down
const standIns=ms=>{const o=[],l=Math.floor(sum(ms.map(m=>m.level))/ms.length);for(let i=ms.length;i<M.seats;i++){const all=[...ms,...o];const role=!all.some(m=>m.role=='Tank')?'Tank':!all.some(m=>m.role=='Healer')?'Healer':'Damage';o.push({role,level:l,power:M.typical.power,stand:1})}return o};
const typical=l=>PAIR.map(role=>({role,level:l,power:M.typical.power}));
// a boss's fight, the same wherever he stands: counted (his Power, from health and damage as times an ordinary elite's, and
// his helpers', more by what his control takes from the party), else set by hand, else the rule for a boss nobody has
// counted; null without a level
const top=l=>Array.isArray(l)?l[1]:l,powerOf=c=>100*Math.sqrt(c.health*c.damage);
const fightOf=f=>{const c=f.counted,l=top(f.level);if(c)return[[l,powerOf(c)],...c.helpers.map(h=>[h.level,h.n*h.power])].map(([l,p])=>[l,p/(1-c.control)]);if(f.byHand)return f.byHand;
return l==null?null:[[l,M.byHand.boss],...(f.adds?[[l,M.byHand.add*f.adds]]:[])]};
// the two fights that stand for a dungeon; often one boss is both
const pullOf=d=>d.pack?[[d.pack.level,d.pack.n*d.pack.power]]:fightOf(d.fights[d.pull]),bossOf=d=>fightOf(d.fights[d.boss]);
const where=t=>{let a=1,b=90;if(!t(b))return b;if(t(a))return a;while(b-a>.01){const m=(a+b)/2;t(m)?b=m:a=m}return b};
// the level a typical party needs for a score of e on a fight
const needs=(q,e)=>where(l=>score(ratio(q,typical(l)))>=e-1e-9);
const G=PYR.colors,grade=n=>n>=G.green?'good':n>=G.orange?'warn':'bad',phrase=n=>PYR.phrases.filter(p=>n>=p[0]).pop()[1];
// experience, by the game's own rules. An enemy far enough below a player is gray to them and gives them nothing: the highest
// level that is gray to a player of level l
const grayTo=l=>{const g=M.gray;if(l<=g.none)return 0;const s=g.steps.find(s=>!s.to||l<=s.to);return l-s.below-(s.per?Math.floor(l/s.per):0)};
// and nobody in the group is more than M.experience.above levels above the enemy. A dungeon's kills by level (none listed:
// every one gives experience); the share of them that pays the player it pays most, who is always the lowest one below the
// highest level there is
const paying=(d,ms)=>{if(!d.kills)return 1;const X=M.experience,lv=ms.map(m=>m.level),lo=Math.min(...lv),hi=Math.max(...lv);if(lo>=X.maxLevel)return 0;return sum(d.kills.map(([l,n])=>l>grayTo(lo)&&l>=hi-X.above?n:0))/sum(d.kills.map(([,n])=>n))};
// a dungeon's last level: the highest at which enough kills still pay five players of that level
const lastLevel=d=>{let l=M.experience.maxLevel;while(l>1&&paying(d,typical(l))<M.experience.worth-1e-9)l--;return l};
// its start level, never above the last
const start=(d,last=lastLevel(d))=>{for(let l=1;l<last;l++)if(Math.min(score(ratio(pullOf(d),typical(l))),score(ratio(bossOf(d),typical(l))))>=G.green)return l;return last};
// ms: the real players, { role, level, power }
const rate=(d,ms)=>{const all=[...ms,...standIns(ms)],p=ratio(pullOf(d),all),b=ratio(bossOf(d),all),x=Math.min(score(p),score(b));
return{all,pull:p,boss:b,worse:p>=b?'pull':'boss',fights:x,ready:Math.floor(x+.5),xpShare:paying(d,ms),noXp:paying(d,ms)<M.experience.share}};
const partyLevel=(d,r)=>{const q=r.worse=='pull'?pullOf(d):bossOf(d);return where(l=>ratio(q,typical(l))<=r[r.worse]+1e-9)};
// What a fight's Impact is made of. The steps add up to fightImpact, whichever fight; the tests run it
const steps=f=>{const o=[],put=(id,t,p,l,im=p/100*value(l))=>o.push({id,t,im,p,lv:l}),l=top(f.level);
if(f.counted){const c=f.counted,h=sum(c.helpers.map(h=>h.n*h.power/100*value(h.level))),b=powerOf(c)/100*value(l);put('boss','The boss',powerOf(c),l);if(h)put('adds','His helpers',sum(c.helpers.map(h=>h.n*h.power)),null,h);if(c.control)put('control','His control',null,null,(b+h)/(1-c.control)-b-h)}
else if(f.pack)put('adds','The whole pack',f.pack.n*f.pack.power,f.pack.level);
else if(f.byHand){const[[bl,bp],h]=f.byHand;put('boss',!h&&f.adds?'The boss and his helpers':'The boss',bp,bl);if(h)put('adds','His helpers',h[1],h[0])}
else if(l!=null){put('boss','The boss',M.byHand.boss,l);if(f.adds)put('adds','His helpers',f.adds*M.byHand.add,l)}
return o};
