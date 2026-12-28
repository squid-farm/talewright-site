import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join, posix, relative, sep } from "node:path";
import { pathToFileURL } from "node:url";
import { parse, serialize } from "parse5";

function encodePath(path) {
  return path.split("/").map(encodeURIComponent).join("/");
}

function withoutSuffix(url) {
  return url.href.split(/[?#]/, 1)[0];
}

function publishedPath(file) {
  return file.endsWith("/index.html") ? file.slice(0, -"index.html".length) : file;
}

function* elements(node, skipCode = false) {
  for (const child of node.childNodes ?? []) {
    if (skipCode && (child.tagName === "pre" || child.tagName === "code")) continue;
    if (child.tagName) yield child;
    yield* elements(child, skipCode);
  }
}

export function rewriteDocLinks(site) {
  const docs = join(site, "docs");
  const pages = new Map();
  const published = new Set();
  const files = readdirSync(docs, { recursive: true, withFileTypes: true })
    .filter(entry => entry.isFile())
    .map(entry => relative(docs, join(entry.parentPath, entry.name)).split(sep).join("/"));

  for (const file of files.filter(file => file.endsWith(".html") && !file.startsWith("images/"))) {
    const document = parse(readFileSync(join(docs, file), "utf8"));
    const articles = [...elements(document)].filter(node =>
      node.tagName === "article" && node.attrs.some(attr => attr.name === "data-doc-source"));
    const sourceUrl = articles[0]?.attrs.find(attr => attr.name === "data-doc-source")?.value;
    if (articles.length !== 1 || !sourceUrl) {
      throw new Error(`${file}: expected one documentation article with a source URL`);
    }
    const source = new URL(sourceUrl);
    const output = new URL(encodePath(file), "file:///");
    if (pages.has(source.href)) throw new Error(`${file}: duplicate documentation source ${source.href}`);
    pages.set(source.href, { file, document, article: articles[0], source, output });
    published.add(output.href);
    published.add(new URL(encodePath(publishedPath("/" + file)), "file:///").href);
  }

  const home = [...pages.values()].find(({ file }) => file === "index.html");
  if (!home) throw new Error(`${docs}: missing the rendered documentation home page`);
  const assets = new Set(files.filter(file => file.startsWith("images/"))
    .map(file => new URL(encodePath(file), home.source).href));

  for (const { file, document, article, source, output } of pages.values()) {
    let changed = false;
    for (const node of elements(article, true)) {
      const attribute = node.tagName === "a" ? "href" : node.tagName === "img" ? "src" : null;
      if (!attribute) continue;
      const attr = node.attrs.find(attr => attr.name === attribute);
      const destination = attr?.value.trim();
      if (!destination || /^(?:[a-z][a-z\d+.-]*:|[/#?])/i.test(destination)) continue;

      const resolved = new URL(destination, source);
      const key = withoutSuffix(resolved);
      const page = pages.get(key);
      if (assets.has(key) || (!page && published.has(withoutSuffix(new URL(destination, output))))) continue;

      let target = resolved.href;
      if (page) {
        const path = publishedPath("/" + page.file);
        const relativePath = posix.relative(posix.dirname("/" + file), path);
        const link = path.endsWith("/") ? (relativePath ? relativePath + "/" : "./") : relativePath;
        target = encodePath(link) + resolved.href.slice(key.length);
      }
      if (attr.value === target) continue;
      attr.value = target;
      changed = true;
    }
    if (changed) writeFileSync(join(docs, file), serialize(document), "utf8");
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  rewriteDocLinks(process.argv[2] ?? "_site");
}
