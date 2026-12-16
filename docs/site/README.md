# AllSet's website

One page, https://allset-forever.pages.dev/, for players a leader sent the link to and for leaders
(Holger, 14 Dec 2026). Plain HTML, CSS and JavaScript, no library and no generator.

- `index.html`, `site.css`, `site.js`: the page, by hand. The readiness phrases are written in by the build where the
  page says `<!-- build: readiness phrases from Readiness.lua -->`; every picture is `img/<name>.jpg`, cut by the build.
- `_headers`: the HTTP headers Cloudflare Pages sends with every file (a content security policy that lets the page
  load only its own files, and the usual hardening); `scripts/site.py`'s `HEADERS` must match.
- `404.html`: what an address the site doesn't have shows.
- `fonts/`: Cinzel and Inter, served from here so a visit asks no other site for anything (SIL Open Font License,
  `fonts/OFL.txt`).

`python scripts/site.py build` writes the site into `_site/` and checks it; `python scripts/site.py browse` looks at
it in a browser (Playwright for Python). The Website workflow (`.github/workflows/pages.yml`) publishes it to Cloudflare
Pages on every merge that touches it, and the old github.io address forwards to it. More in `docs/RELEASING.md` ("The website").
