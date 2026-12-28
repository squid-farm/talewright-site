import assert from "node:assert/strict";
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import test from "node:test";
import { parse } from "parse5";
import { rewriteDocLinks } from "../scripts/rewrite-doc-links.js";

function builtDocs(t) {
  const site = mkdtempSync(join(tmpdir(), "talewright-doc-links-"));
  t.after(() => rmSync(site, { recursive: true }));
  function write(file, text) {
    const path = join(site, "docs", file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, text);
  }
  function page(file, source, body = "") {
    write(file, `<!doctype html>
      <nav><a href="README.md">Navigation</a></nav>
      <article class="docs-content" data-doc-source="https://github.com/squid-farm/talewright/blob/main/docs/${source}">
        ${body}
      </article>`);
  }
  page("index.html", "README.md");
  return { site, write, page, read: file => readFileSync(join(site, "docs", file), "utf8") };
}

function elements(node, tag) {
  return (node.childNodes ?? []).flatMap(child =>
    child.tagName === tag ? [child] : elements(child, tag));
}

function attribute(node, name) {
  return node.attrs.find(attr => attr.name === name)?.value;
}

test("rewrites rendered docs links and leaves code, assets, and layout navigation alone", t => {
  const { site, write, page, read } = builtDocs(t);
  page("guide/index.html", "guide/README.md");
  page("guide/playing-and-saving.html", "guide/playing-and-saving.md");
  write("images/my diagram.png", "");
  const code = "a`[Example]( playing-and-saving.md#section)`b`c";
  page("guide/language-versions.html", "guide/language-versions.md", `
    <a href="playing-and-saving.md#section"><code>Single-line</code></a>
    <a href="playing-and-saving.md?v=1&amp;x=2#section">Wrapped</a>
    <a href="playing-and-saving.md#section">Reference</a>
    <a href="README.md">Section home</a>
    <a href="../README.md#docs">Docs home</a>
    <a href="debugger-test-plan.md#details">Unpublished</a>
    <a href="../../LICENSE">Outside docs</a>
    <a href="https://example.com/page#section">External</a>
    <a href="/features/">Site root</a>
    <a href="#section">Fragment</a>
    <a href="?v=1">Query only</a>
    <img src="../images/my%20diagram.png" alt="Diagram">
    <code class="language-plaintext highlighter-rouge">${code}</code>
    <pre><code>[Example](
playing-and-saving.md#section)
</code></pre>`);

  rewriteDocLinks(site);
  const rewritten = read("guide/language-versions.html");
  const document = parse(rewritten);
  const [article] = elements(document, "article");
  assert.deepEqual(elements(article, "a").map(a => attribute(a, "href")), [
    "playing-and-saving.html#section",
    "playing-and-saving.html?v=1&x=2#section",
    "playing-and-saving.html#section",
    "./",
    "../#docs",
    "https://github.com/squid-farm/talewright/blob/main/docs/guide/debugger-test-plan.md#details",
    "https://github.com/squid-farm/talewright/blob/main/LICENSE",
    "https://example.com/page#section",
    "/features/",
    "#section",
    "?v=1",
  ]);
  assert.equal(attribute(elements(document, "a")[0], "href"), "README.md");
  assert.equal(attribute(elements(article, "img")[0], "src"), "../images/my%20diagram.png");
  assert.equal(article.childNodes.find(node => node.tagName === "code").childNodes[0].value, code);
  const [pre] = elements(article, "pre");
  assert.equal(elements(pre, "code")[0].childNodes[0].value, "[Example](\nplaying-and-saving.md#section)\n");

  rewriteDocLinks(site);
  assert.equal(read("guide/language-versions.html"), rewritten);
});

test("fails rather than silently skipping docs without source metadata", t => {
  const { site, write } = builtDocs(t);
  write("guide/invalid.html", "<article>Missing source metadata</article>");
  assert.throws(() => rewriteDocLinks(site), /invalid\.html: expected one documentation article/);
});
