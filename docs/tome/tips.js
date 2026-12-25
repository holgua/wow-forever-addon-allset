// One tooltip: an element says what it is with data-t="name" or "name:which", the open chapter's tip(name, which, element, x)
// answers with a title and lines, or one text. Inside .quiet a touch picks the thing and shows no tooltip
const TIPBOX=$('tip'),hideTip=()=>TIPBOX.hidden=true,showTip=(el,x,y)=>{const[t,a]=el.dataset.t.split(':'),q=view?.tip?.(t,a,el,x);if(!q)return hideTip();TIPBOX.replaceChildren();
if(typeof q=='string')TIPBOX.textContent=q;else{const h=document.createElement('b');h.textContent=q[0];TIPBOX.append(h,q.slice(1).filter(Boolean).join('\n'))}
TIPBOX.hidden=false;const b=TIPBOX.getBoundingClientRect(),X=Math.max(6,Math.min(x+16,innerWidth-b.width-6)),Y=y+20+b.height>innerHeight?Math.max(6,y-b.height-14):y+20;TIPBOX.style.left=X+'px';TIPBOX.style.top=Y+'px'};
document.addEventListener('pointermove',e=>{const el=e.target.closest?.('[data-t]');el&&!e.buttons&&e.pointerType!='touch'?showTip(el,e.clientX,e.clientY):hideTip()});
document.addEventListener('pointerdown',e=>{const el=e.target.closest('[data-t]');e.pointerType=='touch'&&el&&!el.closest('.quiet')?showTip(el,e.clientX,e.clientY):hideTip()});
document.addEventListener('scroll',hideTip,true);
document.addEventListener('focusin',e=>{if(!e.target.matches(':focus-visible'))return;const el=e.target.matches('.spoken button')?e.target.querySelector('[data-t]'):null;if(el){const b=e.target.getBoundingClientRect();showTip(el,b.left,b.bottom-20)}else hideTip()});
