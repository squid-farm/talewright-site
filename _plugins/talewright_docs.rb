# frozen_string_literal: true

require "addressable/uri"
require "nokogiri"

# Docs copied from squid-farm/talewright by scripts/sync_docs.py are rendered by Jekyll's
# Kramdown converter. Everything here reads that rendered HTML, so Kramdown alone decides
# what is a heading, paragraph, link or code.
module TalewrightDocs
  INDEXES = %w(docs/guide/README.md docs/README.md).freeze
  DESCRIPTION_LIMIT = 160

  module_function

  def pages(site)
    site.pages.select { |page| doc?(page) }
  end

  def doc?(page)
    page.data["layout"] == "doc" && page.data["source_path"]
  end

  def source_url(site, path)
    Addressable::URI.parse("#{site.config["repo_url"]}/blob/#{site.config["docs_repo_branch"]}/#{path}")
  end

  def pages_by_source(site)
    pages(site).to_h { |page| [source_url(site, page.data["source_path"]).to_s, page] }
  end

  def render(site, page)
    Nokogiri::HTML5.fragment(site.find_converter_instance(Jekyll::Converters::Markdown).convert(page.content))
  end

  def text(node)
    node.text.split.join(" ")
  end

  # Returns the source URL a relative link resolves to, or nil for links that are not relative
  # paths into the source repository (external, root-relative, fragment-only or query-only).
  def resolve(site, page, destination)
    uri = Addressable::URI.parse(destination.strip)
    return if uri.scheme || uri.host || uri.path.empty? || uri.path.start_with?("/")

    source_url(site, page.data["source_path"]).join(uri)
  rescue Addressable::URI::InvalidURIError => e
    raise Jekyll::Errors::FatalException, "#{page.data["source_path"]}: invalid link #{destination.inspect}: #{e.message}"
  end

  def document_url(uri)
    uri.omit(:query, :fragment).to_s
  end

  def describe(paragraph, title)
    description = paragraph || "Talewright documentation: #{title}."
    return description if description.length <= DESCRIPTION_LIMIT

    cut = description[0, DESCRIPTION_LIMIT - 3]
    cut = cut[0, cut.rindex(" ")] if cut.include?(" ")
    "#{cut}..."
  end

  # Sets the title, description and sidebar order that the layouts read from each doc page.
  class Metadata < Jekyll::Generator
    safe true
    priority :high

    def generate(site)
      docs = TalewrightDocs.pages(site)
      return if docs.empty?

      by_source = TalewrightDocs.pages_by_source(site)
      rendered = docs.to_h { |page| [page, TalewrightDocs.render(site, page)] }
      order = navigation_order(site, docs, by_source, rendered)

      docs.each do |page|
        html = rendered[page]
        heading = html.at_css("h1")
        unless heading
          raise Jekyll::Errors::FatalException,
                "#{page.data["source_path"]}: public docs need a level-one heading for the page title."
        end

        title = TalewrightDocs.text(heading)
        paragraph = html.element_children.select { |node| node.name == "p" }
          .map { |node| TalewrightDocs.text(node) }.find { |value| !value.empty? }
        page.data["title"] = title
        page.data["description"] = TalewrightDocs.describe(paragraph, title)
        page.data["nav_order"] = (order.index(page) || 998) + 1
      end
    end

    private

    # Orders pages the way the docs' own index pages link to them.
    def navigation_order(site, docs, by_source, rendered)
      TalewrightDocs::INDEXES.each_with_object([]) do |path, order|
        index = docs.find { |page| page.data["source_path"] == path }
        raise Jekyll::Errors::FatalException, "Missing documentation index #{path}" unless index

        rendered[index].css("a[href]").each do |link|
          target = TalewrightDocs.resolve(site, index, link["href"])
          page = target && by_source[TalewrightDocs.document_url(target)]
          order << page if page && !order.include?(page)
        end
      end
    end
  end

  # Points relative doc links at the published page, a copied asset, or the file on GitHub.
  def rewrite_links(page)
    site = page.site
    by_source = pages_by_source(site)
    assets = site.static_files.map(&:relative_path).select { |path| path.start_with?("/docs/") }
      .to_h { |path| [source_url(site, path.delete_prefix("/")).to_s, true] }
    html = Nokogiri::HTML5.fragment(page.content)
    changed = false

    html.css("a[href], img[src]").each do |node|
      attribute = node.name == "a" ? "href" : "src"
      target = resolve(site, page, node[attribute])
      next unless target

      key = document_url(target)
      next if assets.key?(key)

      published = by_source[key]
      suffix = target.omit(:scheme, :authority, :path).to_s
      node[attribute] = published ? "#{site.baseurl}#{published.url}#{suffix}" : target.to_s
      changed = true
    end

    page.content = html.to_html if changed
  end
end

Jekyll::Hooks.register :pages, :post_convert do |page|
  TalewrightDocs.rewrite_links(page) if TalewrightDocs.doc?(page)
end
