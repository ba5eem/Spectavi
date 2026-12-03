# Spectavi website

The marketing site at https://spectavi.cyclebyte.dev. Plain HTML, CSS and a
little JavaScript, with no build step.

- Edit `index.html`, `styles.css` and `main.js`.
- Contact and social links are in `LINKS` at the top of `main.js`; an empty
  value hides that link.
- Preview locally: `python3 -m http.server -d site 8080`, then open
  http://localhost:8080.
- `../.github/workflows/site.yml` deploys every push to `main` that touches
  `site/` to Azure Static Web Apps, and gives each pull request a preview URL.
  It needs the repository secret `AZURE_STATIC_WEB_APPS_API_TOKEN`.

The phone screens are SVG mockups drawn over two Wikimedia Commons photos
(credited in the footer). `fetch-photos.sh` downloads them into
`assets/photos/` (git-ignored); run it once before previewing locally. The
screens are mockups until real device screenshots exist. To swap one
in, put the PNG in `assets/` and replace that `<svg>` in the Screens section
with `<img src="/assets/your-shot.png" alt="...">`.
