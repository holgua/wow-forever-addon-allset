@FORMULAS@
// a formula as it stands over a chapter: the text of "All formulas", with the numbers as they are now
const WRITTEN=formulasOf(J('json-formulas')),numberText=p=>{const v=B.get(p);return typeof v=='number'?v.toLocaleString('en',{maximumFractionDigits:4}):v};
B.formula=(...names)=>names.map(n=>`<div>${n} = ${drawCases({get:B.get,name:x=>x,number:numberText},WRITTEN[n].cases,[])}</div>`).join('');
const PARTS=J('contents');let no=0;const LIST=PARTS.flatMap(p=>p.chapters.map(id=>Object.assign(BOOK[id],{id,color:p.color,no:p.numbered?++no:0})));
const label=x=>(x.no?x.no+'. ':'')+x.title,link=(x,c,h)=>`<a href="#${x.id}"${c?` class="${c}"`:''}>${h}</a>`;
let open=null,view=null;
const edition=()=>{const n=Object.keys(B.changed()).length;$('ed').hidden=!n;$('edt').textContent=n?`${n} ${n==1?'number is':'numbers are'} moved on this screen. AllSet still uses its own.`:''};
const groupLink=g=>`<a href="#numbers" data-g="${g.id}"><b>${g.title}</b>${g.rows.length>12?g.rows.length+' numbers':g.pair==null?g.rows.map(r=>`${r.label}: ${B.show(B.get(r.path),r.unit)}`).join(', '):g.rows.slice(0,g.pair).map(r=>`${r.label}: ${B.show(B.get(r.path),r.unit)}, `).join('')+g.rows.slice(g.pair).reduce((o,r,i,a)=>i%2?o:[...o,`${r.label.toLowerCase()} ${B.show(B.get(r.path),r.unit)} ${a[i+1].label} ${B.show(B.get(a[i+1].path),a[i+1].unit)}`],[]).join(', ')}</a>`;
const sources=()=>{const x=open;if(!x?.uses||!$('src'))return;const G=B.sets();$('src').innerHTML=x.uses.map(id=>groupLink(G.find(g=>g.id==id))).join('')};
// the words over a chapter: they hold numbers, so they are written again when one moves
const head=()=>{const x=open;if(x?.formula&&$('fx')){$('fx').innerHTML=x.formula();$('wd').innerHTML=x.words()}sources();edition()};
const contents=()=>{$('page').innerHTML=`<div class="hd1"><div><h1>Tome of Formulae</h1><p class="q">All of the math in AllSet, chapter by chapter.</p></div><p>Every chapter answers one question, with its formula, the same in plain words and a picture to play with. Your example player and party stay the same from chapter to chapter. Move any number and the whole book follows, only on your screen.</p></div><div class="toc">${PARTS.map(p=>`<section><h2 class="k-${p.color}">${p.title}</h2><div>${p.chapters.map(id=>{const x=BOOK[id];return link(x,x.todo?'nil':'k-'+p.color,`${x.no?`<i>${x.no}</i>`:''}<b>${x.title}</b>${x.todo?'<em class="tag">todo</em>':`<span>${x.question}</span>`}`)}).join('')}</div></section>`).join('')}</div>`};
const mount=(el,id)=>el.append($('chapter-'+id).content.cloneNode(true));
const show=()=>{const id=location.hash.slice(1),i=LIST.findIndex(x=>x.id==id),x=LIST[i];view?.close?.();view=null;open=x||null;$('tip').hidden=true;
$('here').textContent=x?label(x):'Tome of Formulae';$('home').hidden=!x;$('prev').disabled=!x;$('prev').style.visibility=x?'':'hidden';$('next').style.visibility=i<LIST.length-1?'':'hidden';document.title=x?x.title+', Tome of Formulae':'Tome of Formulae';
if(!x)contents();else{const nav=`<nav class="nx">${i?link(LIST[i-1],'','← '+label(LIST[i-1])):link({id:'contents'},'','← Contents')}${LIST[i+1]?link(LIST[i+1],'',label(LIST[i+1])+' →'):''}</nav>`;
if(x.todo)$('page').innerHTML=`<div class="hd1"><h1>${label(x)}</h1></div><div class="todo k-${x.color}"><em class="tag">todo</em><p>${typeof x.todo=="string"?x.todo:x.todo()}</p>${x.need?`<p>${x.need}</p>`:''}</div>${nav}`;
else{$('page').innerHTML=`<div class="hd1"><div><h1>${label(x)}</h1><p class="q">${x.question}</p></div><div><div class="fx k-${x.color}" id="fx"></div><p id="wd"></p></div></div><div id="leaf"></div>${x.uses?`<section class="src"><h2>${x.usesTitle||'The numbers behind it'}</h2><div id="src"></div></section>`:''}${nav}`;mount($('leaf'),x.id);head();view=x.open()||null}}
scrollTo(0,0);B.save()};
const step=n=>{const i=LIST.indexOf(open)+n;B.go(i<0?'contents':LIST[i]?.id||open.id)};
$('prev').onclick=()=>step(-1);$('next').onclick=()=>step(1);
addEventListener('keydown',e=>{if(e.key=='Escape')$('tip').hidden=true;if(e.altKey||e.ctrlKey||e.metaKey||e.target.closest('input,select,textarea,[role=slider]'))return;if(e.key=='ArrowRight'&&LIST.indexOf(open)<LIST.length-1)step(1);if(e.key=='ArrowLeft'&&open)step(-1)});
$('page').addEventListener('click',e=>{const g=e.target.closest('[data-g]');if(g)B.group=g.dataset.g});
$('edr').onclick=()=>{B.reset();const y=scrollY;show();scrollTo(0,y)};
@TIPS@
addEventListener('hashchange',show);addEventListener('resize',()=>view?.resize?.());
// the example player as the book opens: a few things to fix, so that every chapter of Part 1 has something to show
for(const[n,v]of Object.entries({Network:[80,170],Fit:[30,0,4,8,6,0,6],'Unspent talent points':[1],'Healing potions':[0],'Durability':[35],Drinks:[6],Bags:[9]})){const p=B.player,i=p.S.findIndex(q=>q[0]==n);v.forEach((x,k)=>p.V[i][k]=x)}
// they are the party's tank. begin() brings both back as they are here
party.sit(0);const OPENING=JSON.stringify(state()),begin=()=>load({...JSON.parse(OPENING),C:null});
try{load(JSON.parse(localStorage.getItem(KEY)))}catch(e){}
const boot=x=>{load(x);show()};window.claude?.hot?.ready?window.claude.hot.ready(boot):boot(null);
