# frozen_string_literal: true

# Builds the project cards shown on the GitHub profile README.
#
# GitHub strips CSS from profile READMEs, so each card is a standalone SVG
# (one light, one dark) that README.md shows through a <picture> element.
# Edit PROJECTS below, then run:
#
#   ruby scripts/build_cards.rb
#
# Tile logos: a project's own logo from assets/logos/ (`logo:`, SVG or PNG)
# wins; set `backed: true` when the logo has no background of its own. Without
# one, the card falls back to its tech-stack mark from assets/icons/ (`icon:`,
# Simple Icons, CC0, https://simpleicons.org).
#
# The script rewrites assets/cards/{light,dark}/*.svg and the card blocks in
# README.md between the <!-- cards:<section> --> markers. Stdlib only.

require "cgi"
require "digest"
require "fileutils"

ROOT = File.expand_path("..", __dir__)

# Each section maps to a README marker pair: <!-- cards:apps --> ... <!-- /cards:apps -->
PROJECTS = {
  "apps" => {
    kind: "App",
    items: [
      { name: "Trackaru", logo: "trackaru.png", icon: "react",   color: "#8856F7", stack: %w[React Supabase], pitch: "Every subscription in one place — never miss a payment." },
      { name: "Trovaru", logo: "trovaru.png", icon: "rubyonrails",    color: "#0F6E56", stack: %w[Rails],          pitch: "Domain & SSL ops across every registrar, one dashboard." },
      { name: "ColumnBird", icon: "rubyonrails", color: "#1D9BF0", stack: %w[Rails],          pitch: "Keyboard-first social media dashboard, every stream side by side." },
      { name: "Linkaru", logo: "linkaru.png", icon: "typescript",    color: "#C85C3B", stack: %w[TypeScript],     pitch: "Short links, analytics, and QR codes." },
      { name: "Linkart", logo: "linkart.svg", icon: "rubyonrails",    color: "#E6B422", stack: %w[Rails],          pitch: "Unlimited link-in-bio pages on your own domain." },
      { name: "Keeparu", logo: "keeparu.svg", icon: "rubyonrails",    color: "#4F46E5", stack: %w[Rails],          pitch: "A private writing vault — publish an entry when you choose." },
      { name: "devis.im", icon: "ruby",   color: "#0EA5E9", stack: %w[Ruby],           pitch: "Claim a free name.devis.im subdomain and email alias." },
      { name: "Roost", logo: "fleet.svg", icon: "go",      color: "#5B54E6", stack: %w[Go],             pitch: "Local apps live on your own domain, from one config file." },
      { name: "Kamandar", logo: "kamandar.png", backed: true, icon: "ruby",   color: "#A0603F", stack: %w[Ruby],           pitch: "Personal GitHub command center." },
      { name: "Everest", logo: "everest.svg", icon: "typescript",    color: "#4EA1FF", stack: %w[TypeScript],     pitch: "Personal Jarvis-style voice assistant OS." },
      { name: "PasteN", logo: "pasten.svg", icon: "rubyonrails",     color: "#4560FF", stack: %w[Rails],          pitch: "End-to-end encrypted pastebin. One view, then gone." },
      { name: "Kromab", logo: "kromab.svg", icon: "cloudflare",     color: "#4F46E5", stack: ["Cloudflare Pages"], pitch: "Self-hosted bookmarks, entirely on Cloudflare Pages." }
    ]
  },
  "tools" => {
    kind: "Open source",
    items: [
      { name: "Keel", icon: "gnubash",           color: "#334155", stack: %w[Bash],                  url: "https://github.com/cdrrazan/Keel",         pitch: "Keep a codebase trustworthy after thousands of AI-agent edits." },
      { name: "Boardly", logo: "boardly.svg", icon: "githubactions",        color: "#8B7BFF", stack: ["GitHub Action"],         url: "https://boardly-gh.pages.dev",             pitch: "Config-driven GitHub Action for GitHub Projects." },
      { name: "Boardly (Ruby)", logo: "boardly.svg", icon: "ruby", color: "#8B7BFF", stack: ["Ruby", "GitHub Action"], url: "https://github.com/cdrrazan/Boardly-ruby", pitch: "The Ruby edition of the Boardly action." }
    ]
  },
  "themes" => {
    kind: "Theme",
    items: [
      { name: "showARU", icon: "jekyll",   color: "#F59E0B", stack: %w[Jekyll], url: "https://showaru.theme.rsynk.com",   pitch: "A fast and minimal link hub theme." },
      { name: "Prasad", icon: "jekyll",    color: "#0D9488", stack: %w[Jekyll], url: "https://prasad.theme.rsynk.com",    pitch: "Portfolio and blog theme for developers." },
      { name: "Fleet", logo: "fleet.svg", icon: "html5",     color: "#5B54E6", stack: %w[HTML],   url: "https://fleet.theme.rsynk.com",     pitch: "Zero-build admin dashboard for self-hosted app fleets." },
      { name: "Bookaru", icon: "jekyll",   color: "#9333EA", stack: %w[Jekyll], url: "https://bookaru.theme.rsynk.com",   pitch: "Jekyll theme for selling your ebook." },
      { name: "Linkstack", icon: "jekyll", color: "#2563EB", stack: %w[Jekyll], url: "https://linkstack.theme.rsynk.com", pitch: "Jekyll link-in-bio theme." }
    ]
  }
}.freeze

# Palettes follow GitHub's own light and dark themes so cards blend into the page.
THEMES = {
  "light" => { bg: "#FFFFFF", border: "#D0D7DE", text: "#1F2328", muted: "#59636E", chip_bg: "#F6F8FA", chip_border: "#D0D7DE", glow: 0.10 },
  "dark"  => { bg: "#161B22", border: "#30363D", text: "#E6EDF3", muted: "#9198A1", chip_bg: "#21262D", chip_border: "#30363D", glow: 0.22 }
}.freeze

WIDTH = 320
HEIGHT = 172
FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif"
MONO = "ui-monospace, SFMono-Regular, Menlo, Consolas, monospace"
PITCH_CHARS = 39 # SVG has no text wrapping; ~39 chars of 14px text fit the card width

# Reads the single <path> from a Simple Icons file (24×24 viewBox).
#
# @param slug [String] e.g. "rubyonrails"
# @return [String] path data
# @raise [RuntimeError] if the icon file or its path is missing
def icon_path(slug)
  file = File.join(ROOT, "assets/icons", "#{slug}.svg")
  raise "Missing icon #{file}" unless File.exist?(file)

  File.read(file)[/<path d="([^"]+)"/, 1] || raise("No <path> in #{file}")
end

# The tile at the card's top-left: the project's own logo when it has one,
# otherwise its white stack mark on a brand-colour square.
#
# @param project [Hash] entry from PROJECTS
# @param palette [Hash] entry from THEMES
# @param id [String] card slug, used to keep SVG ids unique
# @return [String] SVG markup for a 40×40 tile at (20, 20)
def tile_svg(project, palette, id)
  unless project[:logo]
    return <<~TILE
      <rect x="20" y="20" width="40" height="40" rx="10" fill="#{project[:color]}" stroke="#{palette[:border]}"/>
      <path transform="translate(28 28)" d="#{icon_path(project[:icon])}" fill="#FFFFFF"/>
    TILE
  end

  file = File.join(ROOT, "assets/logos", project[:logo])
  raise "Missing logo #{file}" unless File.exist?(file)

  # Logos without their own background sit on a neutral tile, inset so they don't touch the edge.
  backing = %(<rect x="20" y="20" width="40" height="40" rx="10" fill="#{palette[:chip_bg]}" stroke="#{palette[:border]}"/>)
  x, y, size = project[:backed] ? [27, 27, 26] : [20, 20, 40]

  logo = if file.end_with?(".svg")
    source = File.read(file)
    view_box = source[/viewBox="([^"]+)"/, 1] || "0 0 #{source[/width="(\d+)"/, 1]} #{source[/height="(\d+)"/, 1]}"
    root_attrs = source[/<svg([^>]*)>/m, 1].scan(/\s(fill|stroke|stroke-width|stroke-linecap|stroke-linejoin)="([^"]*)"/).map { |k, v| %( #{k}="#{v}") }.join
    inner = source.sub(/\A.*?<svg[^>]*>/m, "").sub(%r{</svg>\s*\z}m, "").gsub(/<!--.*?-->/m, "")
    # Card SVGs are standalone documents, but prefix the logo's ids anyway so they can't collide with ours.
    inner = inner.gsub(/id="([^"]+)"/) { %(id="#{id}-#{Regexp.last_match(1)}") }.gsub(/url\(#([^)]+)\)/) { "url(##{id}-#{Regexp.last_match(1)})" }
    %(<svg x="#{x}" y="#{y}" width="#{size}" height="#{size}" viewBox="#{view_box}"#{root_attrs}>#{inner}</svg>)
  else
    # GitHub serves card SVGs as images, which can't load other files, so PNG logos are inlined.
    data = [File.binread(file)].pack("m0")
    %(<clipPath id="lc-#{id}"><rect x="#{x}" y="#{y}" width="#{size}" height="#{size}" rx="10"/></clipPath>) +
      %(<image x="#{x}" y="#{y}" width="#{size}" height="#{size}" clip-path="url(#lc-#{id})" href="data:image/png;base64,#{data}"/>)
  end

  project[:backed] ? "#{backing}\n#{logo}" : logo
end

# @param name [String] project name
# @return [String] file-safe slug, e.g. "Boardly (Ruby)" -> "boardly-ruby"
def slug(name)
  name.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
end

# Greedy word wrap, because SVG <text> does not wrap on its own.
#
# @param text [String]
# @param max [Integer] max characters per line
# @return [Array<String>] at most two lines
def wrap(text, max)
  lines = text.split.each_with_object([""]) do |word, acc|
    candidate = acc.last.empty? ? word : "#{acc.last} #{word}"
    candidate.length <= max ? acc[-1] = candidate : acc << word
  end
  raise "Pitch too long for two lines: #{text}" if lines.size > 2

  lines
end

# WCAG relative luminance of a "#RRGGBB" colour.
#
# @param hex [String]
# @return [Float] 0.0 (black) to 1.0 (white)
def luminance(hex)
  r, g, b = hex.delete("#").scan(/../).map { |c| c.to_i(16) / 255.0 }.map do |c|
    c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4
  end
  (0.2126 * r) + (0.7152 * g) + (0.0722 * b)
end

# @return [Float] WCAG contrast ratio between two colours
def contrast(a, b)
  hi, lo = [luminance(a), luminance(b)].minmax.reverse
  (hi + 0.05) / (lo + 0.05)
end

# Monospace chips are 12px, so width tracks character count closely.
#
# @param label [String]
# @return [Integer] chip width in px
def chip_width(label)
  (label.length * 6.7).round + 18
end

# @param project [Hash] entry from PROJECTS
# @param kind [String] section label shown under the name
# @param palette [Hash] entry from THEMES
# @return [String] SVG document
def card_svg(project, kind, palette)
  id = slug(project[:name])
  color = project[:color]
  e = ->(s) { CGI.escapeHTML(s) }
  # Dark brand colours (e.g. Kamandar's near-black) vanish on the dark card, so fall back to muted text below 3:1.
  label_color = contrast(color, palette[:bg]) >= 3 ? color : palette[:muted]

  chips_x = 20
  chips = project[:stack].map do |label|
    w = chip_width(label)
    svg = <<~CHIP
      <rect x="#{chips_x}" y="128" width="#{w}" height="24" rx="12" fill="#{palette[:chip_bg]}" stroke="#{palette[:chip_border]}"/>
      <text x="#{chips_x + (w / 2.0)}" y="144" text-anchor="middle" font-family="#{MONO}" font-size="11" fill="#{palette[:muted]}">#{e.(label)}</text>
    CHIP
    chips_x += w + 6
    svg
  end.join

  pitch = wrap(project[:pitch], PITCH_CHARS).each_with_index.map do |line, i|
    %(<text x="20" y="#{92 + (i * 19)}" font-family="#{FONT}" font-size="14" fill="#{palette[:text]}">#{e.(line)}</text>)
  end.join("\n")

  # Linked cards get an arrow so it's obvious they're clickable; app repos are private.
  arrow = if project[:url]
    %(<path d="M286 30 L296 20 M288 20 H296 V28" stroke="#{palette[:muted]}" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"/>)
  end

  <<~SVG
    <svg xmlns="http://www.w3.org/2000/svg" width="#{WIDTH}" height="#{HEIGHT}" viewBox="0 0 #{WIDTH} #{HEIGHT}" role="img" aria-labelledby="t-#{id}">
    <title id="t-#{id}">#{e.(project[:name])}: #{e.(project[:pitch])}</title>
    <defs>
      <clipPath id="c-#{id}"><rect x="1" y="1" width="#{WIDTH - 2}" height="#{HEIGHT - 2}" rx="16"/></clipPath>
      <radialGradient id="g-#{id}" cx="1" cy="0" r="1">
        <stop offset="0" stop-color="#{color}" stop-opacity="#{palette[:glow]}"/>
        <stop offset="1" stop-color="#{color}" stop-opacity="0"/>
      </radialGradient>
    </defs>
    <rect x="1" y="1" width="#{WIDTH - 2}" height="#{HEIGHT - 2}" rx="16" fill="#{palette[:bg]}" stroke="#{palette[:border]}" stroke-width="1.5"/>
    <g clip-path="url(#c-#{id})">
      <rect x="0" y="0" width="#{WIDTH}" height="#{HEIGHT}" fill="url(#g-#{id})"/>
      <rect x="0" y="0" width="#{WIDTH}" height="4" fill="#{color}"/>
    </g>
    #{tile_svg(project, palette, id)}
    <text x="72" y="37" font-family="#{FONT}" font-size="18" font-weight="700" fill="#{palette[:text]}">#{e.(project[:name])}</text>
    <text x="72" y="55" font-family="#{FONT}" font-size="11" font-weight="600" letter-spacing="0.6" fill="#{label_color}">#{e.(kind.upcase)}</text>
    #{arrow}
    #{pitch}
    #{chips}</svg>
  SVG
end

# @param project [Hash]
# @param versions [Hash{String => String}] content hash of each theme's card, keyed by theme
# @return [String] README markup: light/dark <picture>, wrapped in a link when the project has a URL
def card_html(project, versions)
  file = "#{slug(project[:name])}.svg"
  alt = "#{project[:name]}: #{project[:pitch]}"
  # Browsers cache these image URLs, so a changed card can keep showing the old one.
  # The ?v= content hash gives every new version of a card a new URL.
  src = ->(theme) { "assets/cards/#{theme}/#{file}?v=#{versions.fetch(theme)}" }
  picture = %(<picture><source media="(prefers-color-scheme: dark)" srcset="#{src.('dark')}"><img src="#{src.('light')}" width="32%" alt="#{CGI.escapeHTML(alt)}"></picture>)
  project[:url] ? %(<a href="#{project[:url]}">#{picture}</a>) : picture
end

THEMES.each_key { |t| FileUtils.mkdir_p(File.join(ROOT, "assets/cards", t)) }

readme_path = File.join(ROOT, "README.md")
readme = File.read(readme_path)

PROJECTS.each do |section, config|
  cards = config[:items].map do |project|
    versions = THEMES.to_h do |theme, palette|
      svg = card_svg(project, config[:kind], palette)
      File.write(File.join(ROOT, "assets/cards", theme, "#{slug(project[:name])}.svg"), svg)
      [theme, Digest::SHA256.hexdigest(svg)[0, 8]]
    end
    card_html(project, versions)
  end

  block = %(<p align="center">\n#{cards.join("\n")}\n</p>)
  pattern = /<!-- cards:#{section} -->.*?<!-- \/cards:#{section} -->/m
  raise "README is missing the <!-- cards:#{section} --> markers" unless readme.match?(pattern)

  readme = readme.sub(pattern) { "<!-- cards:#{section} -->\n#{block}\n<!-- /cards:#{section} -->" }
end

File.write(readme_path, readme)
puts "Built #{PROJECTS.values.sum { |c| c[:items].size }} cards × #{THEMES.size} themes"
