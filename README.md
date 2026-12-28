# Talewright website

Source for <https://www.trytalewright.com>: the marketing pages and the hosted documentation at
<https://www.trytalewright.com/docs/>. The web player is separate, at <https://play.trytalewright.com>,
and deploys from [squid-farm/talewright](https://github.com/squid-farm/talewright).

## Where the docs live

**The public docs are maintained in [squid-farm/talewright](https://github.com/squid-farm/talewright/tree/main/docs),
next to the code. Edit them there, not here.**

This repository has no copy of the docs. On every build, the workflow checks out `docs/` from
`squid-farm/talewright` `main` and [`scripts/sync_docs.py`](scripts/sync_docs.py) copies the public pages into
a generated, git-ignored `docs/` folder:

- Published: `docs/README.md`, `docs/guide/` and `docs/reference/`, plus `docs/images/`.
- Not published: `docs/developer/` and `docs/guide/debugger-test-plan.md`. Links to them, and to anything
  else outside `docs/`, point to GitHub.
- Jekyll's Kramdown converter renders each page. [`_plugins/talewright_docs.rb`](_plugins/talewright_docs.rb)
  then takes the page title from the first level-one heading and the description from the first top-level
  paragraph. It orders the sidebar from the links in the docs index pages and rewrites relative links and images
  to the published page, copied image or GitHub file. Code examples are never treated as links.
- Each page links to its source file.

The site rebuilds on every push to `main`, daily at 06:23 UTC, and when you run the **Site** workflow
manually. Run it manually after merging a docs change in `squid-farm/talewright` to publish it straight away.

## What's here

| Path | Purpose |
|---|---|
| `index.html`, `getting-started.html`, `features.html`, `404.html` | Marketing pages (HTML with Jekyll front matter) |
| `_layouts/` | Shared page layout and the docs layout with its sidebar |
| `_data/doc_sections.yml` | Docs sidebar groups |
| `assets/site.css` | All styling |
| `scripts/sync_docs.py` | Copies the public docs and records their source paths |
| `_plugins/talewright_docs.rb` | Sets docs titles, descriptions and sidebar order and rewrites docs links from Kramdown's output |
| `scripts/build_search_index.py` | Generates one search record per built heading section |
| `scripts/check_site.py` | Checks required pages, titles, descriptions, internal links, anchors and search records |
| `.github/workflows/site.yml` | Builds and checks on pull requests; deploys from `main` |

The workflow builds the site with Jekyll 4 from the pinned [`Gemfile.lock`](Gemfile.lock), then deploys it with
GitHub Pages. GitHub's built-in Pages build is not used, because it does not run custom plugins.
Search uses MiniSearch in the browser. A small loader fetches the search engine bundle and index only when a visitor
opens search; the build bundles MiniSearch locally, with no hosted search service or theme dependency.

## Build locally

You need Ruby 3.3 with Bundler, Node.js 22 and Python 3, plus a checkout of `squid-farm/talewright`.

```bash
bundle install
npm ci
python3 scripts/sync_docs.py ../talewright docs
JEKYLL_ENV=production bundle exec jekyll build
python3 scripts/build_search_index.py _site
npm run build:search -- --outfile=_site/assets/search.js
cp node_modules/minisearch/LICENSE.txt _site/assets/minisearch.LICENSE.txt
bundle exec ruby tests/test_docs_plugin.rb
python3 -m unittest discover -s tests -v
npm run test:search
python3 scripts/check_site.py _site
npx playwright install chromium
npm run test:search:browser
python3 -m http.server -d _site 8000
```

The generated `search-index.json` contains one entry per heading section in the built marketing pages and public
docs. Navigation, footer content, repeated docs source notices and noindex pages are excluded. Search follows the
built heading anchors, and the site check fails if the index is missing, empty or links to a missing page or heading.
Search-specific tests include tokenization, ranking, excerpts, syntax and diagnostic queries, and keyboard use of
the search dialog.

Matched terms are highlighted in result titles and excerpts, including prefix and typo matches. Result links carry
the query in a `search` URL parameter so the destination page can highlight the same terms while preserving the
heading anchor. Ordinary visits still do not load the search bundle or index. Results update as you type; the Search
button and Enter focus the first result, ready for keyboard navigation. Browser tests exercise this complete flow,
including `===`, `:::`, heading navigation, persisted highlighting, reopening search and safe text rendering.

The CI Jekyll action creates root-owned output. The workflow restores ownership of `_site/` to the runner before
generating the search index and bundle. The local Docker command above uses your user ID instead.

## Deployment

GitHub Pages for this repository must use **Source: GitHub Actions** and the custom domain
`www.trytalewright.com` with **Enforce HTTPS**. Pull requests only build and check; pushes to `main`,
scheduled runs and manual runs on `main` deploy. The workflow uses the default `GITHUB_TOKEN` with
read-only contents access. Only the deploy job gets `pages: write` and `id-token: write`.

## Content and licensing

Documentation text and screenshots come from `squid-farm/talewright`, licensed under the
[Mozilla Public License 2.0](https://github.com/squid-farm/talewright/blob/main/LICENSE).
Keep marketing claims in line with the product README and docs. Talewright is a pre-1.0 preview.
