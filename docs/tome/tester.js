// The testers' page has one chapter, always open, and nothing to browse
const head=()=>{},edition=()=>{};
let view=null;
@TIPS@
addEventListener('resize',()=>view?.resize?.());
const boot=x=>{load(x);view=Object.values(BOOK)[0].open()};window.claude?.hot?.ready?window.claude.hot.ready(boot):boot(null);
