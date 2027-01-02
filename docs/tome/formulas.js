// The formulas as they are written: formulas.json has the text of each one once. This reads a text into a tree and draws the
// tree; checks.js works the same trees out, so what a reader sees is what is compared with player.js and party.js.
// In a text: [a name], {the path of a number}, 'a word'; is(…) is 1 when it holds and 0 when not; sum([Slots] if …: …) goes
// through a list, a path or the levels from one to another; curve and row look their points up; a list of [formula, if] is cases
const LISTS={sum:'Σ',product:'Π',count:'count',highest:'max',lowest:'min',place:'sorted',first:'min',last:'max',edge:'min'};
const readFormula=text=>{const T=[...text.matchAll(/\[([^\]]+)\]|\{([^}]+)\}|'([^']*)'|(\d+(?:\.\d+)?)|([a-z]+)|(\S)/g)];let i=0;
const word=w=>T[i]&&(T[i][5]==w||T[i][6]==w)&&!!++i,need=w=>{if(!word(w))throw Error(`${w} expected at ${T[i]?.index} of ${text}`)};
const chain=(ops,next)=>()=>{let a=next();for(;;){const o=ops.find(word);if(!o)return a;a=['op',o,a,next()]}};
const list=(end)=>{const l=[];do l.push(any());while(word(','));need(end);return l};
const at=p=>{const[path,other]=p.split(': ');return['number',path,other==null?null:+other]};
const each=op=>{const t=T[i++],o={op,of:t[1]};if(word('in'))o.path=T[i++][2];else if(word('from')){o.from=sum();need('to');o.to=sum()}if(word('if'))o.when=any();if(word(':'))o.what=any();if(word(','))o.which=any();need(')');return['list',o]};
const atom=()=>{const t=T[i++];if(!t)throw Error('something is missing in '+text);if(t[1])return['name',t[1],word('(')?list(')'):null];if(t[2])return at(t[2]);if(t[3]!=null)return['word',t[3]];if(t[4])return['typed',+t[4]];
if(t[6]=='('){const a=any();if(word(',')){const b=any();need(')');return['point',a,b]}need(')');return['group',a]}
if(t[6]=='⌊'||t[6]=='⌈'){const a=any();need(t[6]=='⌊'?'⌋':'⌉');return[t[6]=='⌊'?'down':'up',a]}
if(t[6]=='√'){need('(');const a=any();need(')');return['root',a]}
if(t[5]=='not')return['not',atom()];if(t[5]=='nobody')return['nobody'];if(!t[5])throw Error(`${t[0]} in ${text}`);need('(');if(LISTS[t[5]])return each(t[5]);
if(t[5]=='fill'){const who=atom();need(',');const n=atom();need(':');return['fill',who,n,list(')')]}return[t[5],...list(')')]};
const power=()=>{const a=atom();return word('^')?['op','^',a,atom()]:a},times=chain(['×','÷'],power),sum=chain(['+','−'],times),than=()=>{const a=sum(),o=['=','≠','<','≤','>','≥'].find(word);return o?['op',o,a,sum()]:a},any=chain(['or'],chain(['and'],than));
const a=any();if(i<T.length)throw Error(`${T[i][0]} is left over in ${text}`);return a};
// a formula's cases, each [tree, when it holds]; the last one has no condition
const casesOf=x=>x==null?null:(Array.isArray(x)?x:[[x]]).map(([a,w])=>[readFormula(a),w?readFormula(w):null]);
// a curve's or a row's points, each [from here, this much], as paths or trees. A list of { to, … } starts after the one before
const pointsOf=(a,get)=>{if(a[0][0]!='number')return a.map(p=>[p[1],p[2]]);const path=a[0][1],l=get(path);return l.map((p,i)=>Array.isArray(p)?[['number',path+'.'+i+'.0',null],['number',path+'.'+i+'.1',null]]:[['typed',i?l[i-1].to+1:1],['number',path+'.'+i+'.'+Object.keys(p).pop(),null]])};
// The drawing. o: get (a number by its path), name (a name's HTML), number (a number's HTML), said (the formula's trees: a number
// it names itself isn't in its table again). tables fills up with what stands under a formula
const plainWord=w=>w.replace(/([a-z])([A-Z])/g,(_,a,b)=>a+' '+b.toLowerCase()),hid=t=>`<i class="hd">${t}</i>`;
const drawTree=(o,tables)=>{const op=(a,s,b)=>`${a} <span class="op">${s}</span> ${b}`,fraction=(a,b)=>{const x=t=>t[0]=='group'?hid('(')+d(t[1])+hid(')'):t[0]=='op'||t[0]=='list'?hid('(')+d(t)+hid(')'):d(t);return`<span class="dv"><span>${x(a)}</span>${hid(' ÷ ')}<span>${x(b)}</span></span>`};
// brackets as high as what stands in them
const around=(l,x,e,name='')=>/class="(dv|big)/.test(x)?`<span class="fn">${name}<span class="ar ${{'(':'pa','⌊':'dn','⌈':'up'}[l]}"><b></b><span>${hid(l)}${x}${hid(e)}</span><b></b></span></span>`:name+l+x+e;
let small=0;const sup=t=>{small++;const s=t[0]=='group'?hid('(')+d(t[1])+hid(')'):d(t);small--;return`${hid('^')}<sup>${s}</sup>`};
const table=(head,l)=>tables.push(`<dl class="pts"><div><dt>${head[0]}</dt><dd>${head[1]}</dd></div>${l.map(([a,b])=>`<div><dt>${a}</dt><dd>${b}</dd></div>`).join('')}</dl>`);
const under=(sign,t)=>`<span class="big"><b>${sign}</b><small>${hid(' (')}${t}${hid(')')}</small></span> `,through=l=>(l.path?`${o.name(l.of)} of ${o.get(l.path).map((_,i)=>o.number(l.path+'.'+i)).join(', ')}`:l.from?`${l.op=='edge'?'any ':''}${o.name(l.of)} from ${d(l.from)} to ${d(l.to)}`:o.name(l.of))+(l.when?' if '+d(l.when):'');
const d=t=>{const[k,a,b,c]=t;
if(k=='op')return a=='÷'&&!small?b[0]=='op'&&b[1]=='÷'?fraction(b[2],['op','×',b[3],c]):fraction(b,c):a=='^'?d(b)+sup(c):op(d(b),a,d(c));
if(k=='name')return b?around('(',b.map(d).join(', '),')',o.name(a,b)):o.name(a);
if(k=='number'){const m=/^(.*)\.\[(.*)\](?:\.|$)/.exec(a);if(!m)return o.number(a);const all=o.get(m[1]);table([o.name(m[2]),''],[...Object.keys(all).filter(x=>!o.said?.includes(`"${m[1]}.${x}"`)).map(x=>[plainWord(x),o.number(m[1]+'.'+x)]),...(b==null?[]:[['any other',b]])]);return`<span class="by">number of the ${o.name(m[2])}</span>`}
if(k=='nobody')return k;if(k=='typed')return String(a);if(k=='word')return`<em>${plainWord(a)}</em>`;if(k=='group')return around('(',d(a),')');if(k=='exp')return'e'+sup(a);if(k=='down')return around('⌊',d(a),'⌋');if(k=='up')return around('⌈',d(a),'⌉');if(k=='root')return`√<span class="rt">${hid('(')}${d(a)}${hid(')')}</span>`;if(k=='not')return'not '+d(a);if(k=='is')return`[${d(a)}]`;
if(k=='curve'||k=='row'){table(['x','y'],pointsOf(t.slice(2),o.get).map(p=>p.map(d)));return around('(',d(a),')',o.name(k=='row'?'Row':'Curve'))}
if(k=='nth'){table(['x','y'],o.get(a[1]).map((_,i)=>[i+1,o.number(a[1]+'.'+i)]));return`${o.name('Row')}(${d(b)})`}
if(k=='fill'){const who=`(${c.map(d).join(', ')})`;return`${d(a)}, filled up to ${d(b)}, one after the other, with ${who}`}
if(k=='list'){const s=LISTS[a.op],w=a.what?d(a.what):'';return a.op=='place'?`${under(s,through(a))}${w} at ${d(a.which)}`:a.from&&a.op!='sum'&&a.op!='product'?`${under(s,through(a))}with ${w}`:under(s,through(a))+w}
return around('(',t.slice(1).map(d).join(', '),')',k)};return d};
// cases as they stand beside each other
const drawCases=(o,l,tables)=>{const d=drawTree({...o,said:JSON.stringify(l)},tables);if(l.length==1&&!l[0][1])return`<span class="ex">${d(l[0][0])}</span>`;return`<span class="cs">${l.map(([a,w])=>`<span class="ex">${d(a)}</span><span class="if">${w?'if '+d(w):'else'}</span>`).join('')}</span>`};
// every formula by its name: { of, cases } or, by signal, { by, rows }; with what each name in it is
const formulasOf=F=>{const all={};for(const s of F.sections)for(const f of s.formulas)(f.names||[f.name]).forEach((name,i)=>all[name]={name,of:f.of,value:f.value,chapter:s.chapter,...(f.by?{by:f.by,rows:Object.fromEntries(Object.entries(f.rows).map(([k,x])=>[k,casesOf(f.names?x[i]:x)]))}:{cases:casesOf(f.is)})});return all};
