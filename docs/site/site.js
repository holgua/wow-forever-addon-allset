// AllSet's website: the lightbox for the screenshots and the section links' highlight. The page reads the same
// without it: the hover areas and section links are plain links, the screenshots plain pictures.
(() => {
  const $ = s => document.querySelector(s);
  const lb = $('#lb'), img = $('#lbimg'), cap = $('#lbcap');
  document.querySelectorAll('[data-big]').forEach(b => b.addEventListener('click', () => {
    img.src = b.dataset.big;
    img.alt = b.dataset.cap;
    cap.textContent = b.dataset.cap;
    if (lb.showModal) lb.showModal();
  }));
  $('#lbx').addEventListener('click', () => lb.close());
  lb.addEventListener('click', e => { if (e.target === lb) lb.close(); });

  // The section link of the section in the middle of the screen is underlined in gold
  const links = [...document.querySelectorAll('#secnav a')];
  const io = new IntersectionObserver(es => es.forEach(e => {
    if (e.isIntersecting) links.forEach(a => a.classList.toggle('on', a.getAttribute('href') === '#' + e.target.id));
  }), { rootMargin: '-40% 0px -55% 0px' });
  links.forEach(a => { const s = document.querySelector(a.getAttribute('href')); if (s) io.observe(s); });
})();
