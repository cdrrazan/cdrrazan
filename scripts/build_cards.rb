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
      { name: "Trackaru", logo: "trackaru.png", icon: "react",   color: "#8856F7", stack: %w[React Supabase], url: "https://trackaru.com", pitch: "Every subscription in one place — never miss a payment." },
      { name: "Trovaru", logo: "trovaru.png", icon: "rubyonrails",    color: "#0F6E56", stack: %w[Rails],          url: "https://trovaru.com", pitch: "Domain & SSL ops across every registrar, one dashboard." },
      { name: "ColumnBird", icon: "rubyonrails", color: "#1D9BF0", stack: %w[Rails],          url: "https://columnbird.com", pitch: "Keyboard-first social media dashboard, every stream side by side." },
      { name: "Linkaru", logo: "linkaru.png", icon: "typescript",    color: "#C85C3B", stack: %w[TypeScript],     url: "https://linkaru.com", pitch: "Short links, analytics, and QR codes." },
      { name: "Linkart", logo: "linkart.svg", icon: "rubyonrails",    color: "#E6B422", stack: %w[Rails],          url: "https://linkart.rsynk.app", pitch: "Unlimited link-in-bio pages on your own domain." },
      { name: "Keeparu", logo: "keeparu.svg", icon: "rubyonrails",    color: "#4F46E5", stack: %w[Rails],          url: "https://keeparu.rsynk.app", pitch: "A private writing vault — publish an entry when you choose." },
      { name: "devis.im", icon: "ruby",   color: "#0EA5E9", stack: %w[Ruby],           url: "https://devis.im", pitch: "Claim a free name.devis.im subdomain and email alias." },
      { name: "Roost", logo: "fleet.svg", icon: "go",      color: "#5B54E6", stack: %w[Go],             url: "https://roost.rsynk.app", pitch: "Local apps live on your own domain, from one config file." },
      { name: "Kamandar", logo: "kamandar.png", backed: true, icon: "ruby",   color: "#A0603F", stack: %w[Ruby],           url: "https://kamandar.rsynk.app", pitch: "Personal GitHub command center." },
      { name: "Everest", logo: "everest.svg", icon: "typescript",    color: "#4EA1FF", stack: %w[TypeScript],     url: "https://everest.rsynk.app", pitch: "Personal Jarvis-style voice assistant OS." },
      { name: "PasteN", logo: "pasten.svg", icon: "rubyonrails",     color: "#4560FF", border: "#FFD166", stack: %w[Rails],          url: "https://pasten.rsynk.app", pitch: "End-to-end encrypted pastebin. One view, then gone." },
      { name: "Kromab", logo: "kromab.svg", icon: "cloudflare",     color: "#4F46E5", stack: ["Cloudflare Pages"], url: "https://kromab.rsynk.app", pitch: "Self-hosted bookmarks, entirely on Cloudflare Pages." }
    ]
  },
  "tools" => {
    kind: "Open source",
    items: [
      { name: "Keel", icon: "gnubash",           color: "#334155", stack: %w[Bash],                  url: "https://github.com/cdrrazan/Keel",         pitch: "Keep a codebase trustworthy after thousands of AI-agent edits." },
      { name: "Boardly", logo: "boardly.svg", icon: "githubactions",        color: "#8B7BFF", stack: ["GitHub Action"],         url: "https://boardly-gh.pages.dev",             pitch: "Config-driven GitHub Action for GitHub Projects." },
      { name: "Boardly (Ruby)", logo: "boardly.svg", icon: "ruby", color: "#8B7BFF", border: "#37E0C8", stack: ["Ruby", "GitHub Action"], url: "https://github.com/cdrrazan/Boardly-ruby", pitch: "The Ruby edition of the Boardly action." }
    ]
  },
  "themes" => {
    kind: "Theme",
    items: [
      { name: "showARU", icon: "jekyll",   color: "#F59E0B", stack: %w[Jekyll], url: "https://showaru.theme.rsynk.com",   pitch: "A fast and minimal link hub theme." },
      { name: "Prasad", icon: "jekyll",    color: "#0D9488", stack: %w[Jekyll], url: "https://prasad.theme.rsynk.com",    pitch: "Portfolio and blog theme for developers." },
      { name: "Fleet", logo: "fleet.svg", icon: "html5",     color: "#5B54E6", stack: %w[HTML],   url: "https://fleet.theme.rsynk.com",     pitch: "Zero-build admin dashboard for self-hosted app fleets." },
      { name: "Bookaru", icon: "jekyll",   color: "#DB2777", stack: %w[Jekyll], url: "https://bookaru.theme.rsynk.com",   pitch: "Jekyll theme for selling your ebook." },
      { name: "Linkstack", icon: "jekyll", color: "#2563EB", stack: %w[Jekyll], url: "https://linkstack.theme.rsynk.com", pitch: "Jekyll link-in-bio theme." }
    ]
  }
}.freeze

# Palettes are GitHub's own canvas, border and text colours, so cards read as native boxes.
THEMES = {
  "light" => { bg: "#FFFFFF", border: "#D0D7DE", text: "#1F2328", muted: "#59636E", chip_bg: "#F6F8FA", chip_border: "#D0D7DE" },
  "dark"  => { bg: "#0D1117", border: "#30363D", text: "#E6EDF3", muted: "#9198A1", chip_bg: "#151B23", chip_border: "#30363D" }
}.freeze

CARD_W = 320
BAR_H = 30 # browser-style URL bar across the top of each card
CARD_H = 182 + BAR_H
RADIUS = 16
PAD_X = 6 # canvas margin around the card, so neighbouring cards don't touch
PAD_TOP = 4
PAD_BOTTOM = 10
WIDTH = CARD_W + (PAD_X * 2)
HEIGHT = CARD_H + PAD_TOP + PAD_BOTTOM
FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif"
MONO = "ui-monospace, SFMono-Regular, Menlo, Consolas, monospace"
PITCH_SIZE = 14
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
# @param at [Array(Integer, Integer)] tile's top-left corner
# @param size [Integer] tile edge length
# @return [String] SVG markup for the tile
def tile_svg(project, palette, id, at: [20, 20], size: 40)
  tx, ty = at
  radius = (size * 0.27).round(1)
  unless project[:logo]
    return <<~TILE
      <rect x="#{tx}" y="#{ty}" width="#{size}" height="#{size}" rx="#{radius}" fill="#{project[:color]}"/>
      <path transform="translate(#{tx + (size * 0.2)} #{ty + (size * 0.2)}) scale(#{(size * 0.6 / 24.0).round(3)})" d="#{icon_path(project[:icon])}" fill="#FFFFFF"/>
    TILE
  end

  file = File.join(ROOT, "assets/logos", project[:logo])
  raise "Missing logo #{file}" unless File.exist?(file)

  # Logos without their own background sit on a neutral tile, inset so they don't touch the edge.
  backing = %(<rect x="#{tx}" y="#{ty}" width="#{size}" height="#{size}" rx="#{radius}" fill="#{palette[:chip_bg]}" stroke="#{palette[:border]}"/>)
  inset = project[:backed] ? (size * 0.175).round(1) : 0
  x = tx + inset
  y = ty + inset
  logo_size = size - (inset * 2)

  logo = if file.end_with?(".svg")
    source = File.read(file)
    view_box = source[/viewBox="([^"]+)"/, 1] || "0 0 #{source[/width="(\d+)"/, 1]} #{source[/height="(\d+)"/, 1]}"
    root_attrs = source[/<svg([^>]*)>/m, 1].scan(/\s(fill|stroke|stroke-width|stroke-linecap|stroke-linejoin)="([^"]*)"/).map { |k, v| %( #{k}="#{v}") }.join
    inner = source.sub(/\A.*?<svg[^>]*>/m, "").sub(%r{</svg>\s*\z}m, "").gsub(/<!--.*?-->/m, "")
    # Card SVGs are standalone documents, but prefix the logo's ids anyway so they can't collide with ours.
    inner = inner.gsub(/id="([^"]+)"/) { %(id="#{id}-#{Regexp.last_match(1)}") }.gsub(/url\(#([^)]+)\)/) { "url(##{id}-#{Regexp.last_match(1)})" }
    %(<svg x="#{x}" y="#{y}" width="#{logo_size}" height="#{logo_size}" viewBox="#{view_box}"#{root_attrs}>#{inner}</svg>)
  else
    # GitHub serves card SVGs as images, which can't load other files, so PNG logos are inlined.
    data = [File.binread(file)].pack("m0")
    %(<clipPath id="lc-#{id}"><rect x="#{x}" y="#{y}" width="#{logo_size}" height="#{logo_size}" rx="#{radius}"/></clipPath>) +
      %(<image x="#{x}" y="#{y}" width="#{logo_size}" height="#{logo_size}" clip-path="url(#lc-#{id})" href="data:image/png;base64,#{data}"/>)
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

# The card's border colour: the logo's colour (`color`), or `border:` when a project needs another
# colour from its logo so it doesn't repeat its neighbour's.
#
# @param project [Hash]
# @return [String] "#RRGGBB"
def border_color(project)
  project[:border] || project[:color]
end

# Straight-line distance between two colours in RGB space (0 = identical, ~441 = black vs white).
#
# @param a [String] "#RRGGBB"
# @param b [String] "#RRGGBB"
# @return [Float]
def color_distance(a, b)
  rgb = ->(hex) { hex.delete("#").scan(/../).map { |c| c.to_i(16) } }
  Math.sqrt(rgb.(a).zip(rgb.(b)).sum { |x, y| (x - y)**2 })
end

MIN_BORDER_DISTANCE = 90 # below this, neighbouring borders read as the same colour

# Monospace chips are 12px, so width tracks character count closely.
#
# @param label [String]
# @return [Integer] chip width in px
def chip_width(label)
  (label.length * 6.6).round + 20
end

# @param project [Hash] entry from PROJECTS
# @param kind [String] section label shown under the name
# @param palette [Hash] entry from THEMES
# @return [String] SVG document
def card_svg(project, kind, palette)
  id = slug(project[:name])
  e = ->(s) { CGI.escapeHTML(s) }
  w = CARD_W
  h = CARD_H

  chips_x = 20
  chips = project[:stack].map do |label|
    cw = chip_width(label)
    svg = <<~CHIP
      <rect x="#{chips_x}" y="150" width="#{cw}" height="22" rx="11" fill="#{palette[:chip_bg]}" stroke="#{palette[:chip_border]}"/>
      <text x="#{chips_x + (cw / 2.0)}" y="165" text-anchor="middle" font-family="#{MONO}" font-size="11" fill="#{palette[:muted]}">#{e.(label)}</text>
    CHIP
    chips_x += cw + 6
    svg
  end.join

  pitch = wrap(project[:pitch], PITCH_CHARS).each_with_index.map do |line, i|
    %(<text x="20" y="#{100 + (i * 19)}" font-family="#{FONT}" font-size="#{PITCH_SIZE}" fill="#{palette[:text]}" fill-opacity="0.88">#{e.(line)}</text>)
  end.join("\n")

  # Linked cards get a round arrow button so it's obvious they're clickable.
  arrow = if project[:url]
    <<~ARROW
      <circle cx="288" cy="34" r="13" fill="#{palette[:chip_bg]}" stroke="#{palette[:chip_border]}"/>
      <path d="M283.5 38.5 L292.5 29.5 M286 29.5 H292.5 V36" stroke="#{palette[:muted]}" stroke-width="1.8" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
    ARROW
  end

  # URL bar: shows the project's address, or "private" for a project with no public URL.
  address = project[:url] ? project[:url].sub(%r{\Ahttps?://}, "").chomp("/") : "private"
  pill_x = 58
  pill_w = w - pill_x - 16
  lock = <<~LOCK
    <rect x="#{pill_x + 10}" y="#{14.5}" width="7" height="5.5" rx="1.2" fill="#{palette[:muted]}"/>
    <path d="M#{pill_x + 11.5} 14.5 V12.8 a2 2 0 0 1 4 0 V14.5" fill="none" stroke="#{palette[:muted]}" stroke-width="1.2"/>
  LOCK
  url_bar = <<~BAR
    <rect width="#{w}" height="#{BAR_H}" fill="#{palette[:chip_bg]}" fill-opacity="0.6"/>
    <rect y="#{BAR_H - 1}" width="#{w}" height="1" fill="#{palette[:border]}" fill-opacity="0.7"/>
    <circle cx="20" cy="15" r="4" fill="#FF5F57"/>
    <circle cx="32" cy="15" r="4" fill="#FEBC2E"/>
    <circle cx="44" cy="15" r="4" fill="#28C840"/>
    <rect x="#{pill_x}" y="7" width="#{pill_w}" height="16" rx="8" fill="#{palette[:bg]}" stroke="#{palette[:border]}" stroke-opacity="0.8"/>
    #{lock}<text x="#{pill_x + 23}" y="18.6" font-family="#{FONT}" font-size="10" fill="#{palette[:muted]}">#{e.(address)}</text>
  BAR

  <<~SVG
    <svg xmlns="http://www.w3.org/2000/svg" width="#{WIDTH}" height="#{HEIGHT}" viewBox="0 0 #{WIDTH} #{HEIGHT}" role="img" aria-labelledby="t-#{id}">
    <title id="t-#{id}">#{e.(project[:name])}: #{e.(project[:pitch])}</title>
    <defs>
      <clipPath id="c-#{id}"><rect width="#{w}" height="#{h}" rx="#{RADIUS}"/></clipPath>
    </defs>
    <g transform="translate(#{PAD_X} #{PAD_TOP})">
    <rect width="#{w}" height="#{h}" rx="#{RADIUS}" fill="#{palette[:bg]}"/>
    <g clip-path="url(#c-#{id})">
      #{url_bar}
    </g>
    <rect x="0.75" y="0.75" width="#{w - 1.5}" height="#{h - 1.5}" rx="#{RADIUS - 0.75}" fill="none" stroke="#{border_color(project)}" stroke-opacity="0.5" stroke-width="1.5"/>
    <g transform="translate(0 #{BAR_H})">
    #{tile_svg(project, palette, id, at: [20, 22], size: 44)}
    <text x="76" y="42" font-family="#{FONT}" font-size="18" font-weight="700" letter-spacing="-0.2" fill="#{palette[:text]}">#{e.(project[:name])}</text>
    <text x="76" y="60" font-family="#{FONT}" font-size="10.5" font-weight="700" letter-spacing="1.1" fill="#{palette[:muted]}">#{e.(kind.upcase)}</text>
    #{arrow}
    #{pitch}
    <rect x="20" y="137" width="#{w - 40}" height="1" fill="#{palette[:border]}"/>
    #{chips}</g></g></svg>
  SVG
end

# @param project [Hash]
# @param files [Hash{String => String}] each theme's card file name, keyed by theme
# @return [String] README markup: light/dark <picture>, wrapped in a link when the project has a URL
def card_html(project, files)
  alt = "#{project[:name]}: #{project[:pitch]}"
  src = ->(theme) { "assets/cards/#{theme}/#{files.fetch(theme)}" }
  picture = %(<picture><source media="(prefers-color-scheme: dark)" srcset="#{src.('dark')}"><img src="#{src.('light')}" width="32%" alt="#{CGI.escapeHTML(alt)}"></picture>)
  project[:url] ? %(<a href="#{project[:url]}">#{picture}</a>) : picture
end

THEMES.each_key { |t| FileUtils.mkdir_p(File.join(ROOT, "assets/cards", t)) }

built = []
readme_path = File.join(ROOT, "README.md")
readme = File.read(readme_path)

PROJECTS.each do |section, config|
  # No two consecutive cards may share a border colour; set `border:` to another colour from the logo.
  config[:items].each_cons(2) do |a, b|
    next if color_distance(border_color(a), border_color(b)) >= MIN_BORDER_DISTANCE

    raise "#{a[:name]} and #{b[:name]} have near-identical borders (#{border_color(a)} vs #{border_color(b)})"
  end

  cards = config[:items].map do |project|
    files = THEMES.to_h do |theme, palette|
      svg = card_svg(project, config[:kind], palette)
      # GitHub and browsers both cache card images for minutes by URL, and GitHub ignores query
      # strings, so the content hash goes in the file name: a changed card is a new file.
      file = "#{slug(project[:name])}-#{Digest::SHA256.hexdigest(svg)[0, 8]}.svg"
      File.write(File.join(ROOT, "assets/cards", theme, file), svg)
      built << File.join(theme, file)
      [theme, file]
    end
    card_html(project, files)
  end

  block = %(<p align="center">\n#{cards.join("\n")}\n</p>)
  pattern = /<!-- cards:#{section} -->.*?<!-- \/cards:#{section} -->/m
  raise "README is missing the <!-- cards:#{section} --> markers" unless readme.match?(pattern)

  readme = readme.sub(pattern) { "<!-- cards:#{section} -->\n#{block}\n<!-- /cards:#{section} -->" }
end

File.write(readme_path, readme)

# Remove card files from earlier builds; only the ones the README now points at stay.
Dir.glob(File.join(ROOT, "assets/cards", "*", "*.svg")).each do |path|
  File.delete(path) unless built.include?(path.delete_prefix(File.join(ROOT, "assets/cards", "")))
end
puts "Built #{PROJECTS.values.sum { |c| c[:items].size }} cards × #{THEMES.size} themes"
