require "fileutils"
require "jekyll"
require "minitest/autorun"
require "nokogiri"
require "tmpdir"

class DocsPluginTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def setup
    @dir = Dir.mktmpdir("talewright-docs-plugin-")
    %w(_config.yml _data _layouts).each { |path| FileUtils.cp_r(File.join(ROOT, path), @dir) }
    write "talewright/docs/images/diagram.png", ""
  end

  def teardown
    FileUtils.rm_rf(@dir)
  end

  def write(path, text)
    file = File.join(@dir, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, text)
  end

  def build
    sync = File.join(ROOT, "scripts", "sync_docs.py")
    assert system("python3", sync, File.join(@dir, "talewright"), File.join(@dir, "docs"), out: File::NULL)
    config = Jekyll.configuration("source" => @dir, "destination" => File.join(@dir, "_site"),
                                  "plugins_dir" => File.join(ROOT, "_plugins"), "quiet" => true)
    Jekyll::Site.new(config).process
  end

  def page(path)
    Nokogiri::HTML5(File.read(File.join(@dir, "_site", path)))
  end

  def content_links(html)
    html.css("article.docs-content a").reject { |link| link.ancestors(".docs-source").any? }.map { |link| link["href"] }
  end

  def write_docs
    write "talewright/docs/README.md", "# Talewright docs\n\nStart with the [guide](guide/README.md).\n"
    write "talewright/docs/guide/README.md", <<~MARKDOWN
      # Author guide

      ```markdown
      [Fenced](first.md)
      ```

      [Second](
      second.md)

      [First][first]

      [first]: first.md
    MARKDOWN
    write "talewright/docs/guide/second.md", "# Second\n\nThe second page.\n"
    write "talewright/docs/guide/debugger-test-plan.md", "# Unpublished\n"
  end

  def test_links_are_rewritten_from_rendered_links_only
    write_docs
    write "talewright/docs/guide/first.md", <<~MARKDOWN
      # First

      ``a`[Example](
      second.md#section)`b`c``

      [Wrapped](
      second.md?v=1#section)
      [Index](README.md)
      [Home](../README.md#top)
      [Unpublished](debugger-test-plan.md#details)
      [Outside](../../LICENSE)
      [External](https://example.com/page#section)
      [Fragment](#here)
      [Site root](/features/)

      ![Diagram](../images/diagram.png)

      Talemark braces stay literal: {{ player.name }} {% if %}
    MARKDOWN
    build

    html = page("docs/guide/first.html")
    assert_equal [
      "/docs/guide/second.html?v=1#section",
      "/docs/guide/",
      "/docs/#top",
      "https://github.com/squid-farm/talewright/blob/main/docs/guide/debugger-test-plan.md#details",
      "https://github.com/squid-farm/talewright/blob/main/LICENSE",
      "https://example.com/page#section",
      "#here",
      "/features/",
    ], content_links(html)
    assert_equal "a`[Example](\nsecond.md#section)`b`c", html.at_css("article code").text
    assert_equal "../images/diagram.png", html.at_css("article img")["src"]
    assert_includes html.at_css("article").text, "{{ player.name }} {% if %}"
  end

  def test_titles_descriptions_and_sidebar_order_come_from_rendered_content
    write_docs
    write "talewright/docs/guide/first.md", <<~MARKDOWN
      Setext `story_file` title
      =========================

      ![Diagram](../images/diagram.png)

      - Not a paragraph

      Read about `story_file` and *emphasis* with [a link](
      second.md). #{"More words " * 20}
    MARKDOWN
    build

    html = page("docs/guide/first.html")
    assert_equal "Setext story_file title | Talewright", html.at_css("title").text
    description = html.at_css('meta[name="description"]')["content"]
    assert_match(/\ARead about story_file and emphasis with a link\. More words/, description)
    assert_operator description.length, :<=, 160
    assert description.end_with?("...")
    assert_equal ["Second", "Setext story_file title"], page("docs/guide/index.html").css(".docs-nav li a").map(&:text).first(2)
  end

  def test_docs_without_a_level_one_heading_fail_the_build
    write_docs
    write "talewright/docs/guide/first.md", "## Not a title\n"

    error = assert_raises(Jekyll::Errors::FatalException) { build }
    assert_equal "docs/guide/first.md: public docs need a level-one heading for the page title.", error.message
  end
end
