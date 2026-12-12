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
      { name: "PasteN", logo: "pasten.svg", icon: "rubyonrails",     color: "#4560FF", stack: %w[Rails],          url: "https://pasten.rsynk.app", pitch: "End-to-end encrypted pastebin. One view, then gone." },
      { name: "Kromab", logo: "kromab.svg", icon: "cloudflare",     color: "#4F46E5", stack: ["Cloudflare Pages"], url: "https://kromab.rsynk.app", pitch: "Self-hosted bookmarks, entirely on Cloudflare Pages." }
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
# glow/mesh: brand-tint strength · edge: gradient-border strength · shine: top highlight ·
# shadow: drop-shadow colour and opacity · chip_tint: brand fill behind stack chips.
THEMES = {
  "light" => { bg: "#FFFFFF", border: "#D0D7DE", text: "#1F2328", muted: "#59636E", chip_bg: "#F6F8FA", chip_border: "#D0D7DE",
               glow: 0.16, mesh: 0.07, edge: 0.85, shine: 0.9, shadow: ["#1F2328", 0.10], chip_tint: 0.08 },
  "dark"  => { bg: "#12161D", border: "#30363D", text: "#E6EDF3", muted: "#9198A1", chip_bg: "#21262D", chip_border: "#30363D",
               glow: 0.30, mesh: 0.12, edge: 0.95, shine: 0.22, shadow: ["#000000", 0.55], chip_tint: 0.16 }
}.freeze

CARD_W = 320
BAR_H = 30 # browser-style URL bar across the top of each card
CARD_H = 182 + BAR_H
PAD_X = 6 # canvas margin around the card for the drop shadow
PAD_TOP = 4
PAD_BOTTOM = 10
WIDTH = CARD_W + (PAD_X * 2)
HEIGHT = CARD_H + PAD_TOP + PAD_BOTTOM
# Cards are served as images, which can't load web fonts, so this only names fonts the viewer
# already has: Monaco ships with macOS; elsewhere the closest installed monospace takes over.
FONT = "Monaco, Menlo, Consolas, 'Liberation Mono', 'DejaVu Sans Mono', monospace"
MONO = FONT
PITCH_SIZE = 12.5
PITCH_CHARS = 37 # SVG has no text wrapping; monospace at 12.5px is 7.5px a character, ~37 fit the card width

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
  (label.length * 6.6).round + 20
end

# @param project [Hash] entry from PROJECTS
# @param kind [String] section label shown under the name
# @param palette [Hash] entry from THEMES
# @return [String] SVG document
def card_svg(project, kind, palette)
  id = slug(project[:name])
  color = project[:color]
  e = ->(s) { CGI.escapeHTML(s) }
  # Brand colours that are too dark for the card (e.g. Kamandar's near-black on dark) fall back to
  # muted text; 4.5:1 because the label is small.
  label_color = contrast(color, palette[:bg]) >= 4.5 ? color : palette[:muted]
  # Monaco has no bold face, so browsers draw font-weight 700 as regular; a hairline stroke in the
  # text colour thickens the project name instead.
  shadow_color, shadow_opacity = palette[:shadow]
  w = CARD_W
  h = CARD_H

  chips_x = 20
  chips = project[:stack].map do |label|
    cw = chip_width(label)
    svg = <<~CHIP
      <rect x="#{chips_x}" y="150" width="#{cw}" height="22" rx="11" fill="#{color}" fill-opacity="#{palette[:chip_tint]}" stroke="#{color}" stroke-opacity="0.35"/>
      <text x="#{chips_x + (cw / 2.0)}" y="165" text-anchor="middle" font-family="#{MONO}" font-size="11" font-weight="500" fill="#{palette[:text]}" fill-opacity="0.8">#{e.(label)}</text>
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
      <circle cx="288" cy="34" r="13" fill="#{color}" fill-opacity="#{palette[:chip_tint]}" stroke="#{color}" stroke-opacity="0.35"/>
      <path d="M283.5 38.5 L292.5 29.5 M286 29.5 H292.5 V36" stroke="#{label_color}" stroke-width="1.8" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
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
      <clipPath id="c-#{id}"><rect width="#{w}" height="#{h}" rx="18"/></clipPath>
      <filter id="s-#{id}" x="-10%" y="-10%" width="120%" height="130%">
        <feDropShadow dx="0" dy="3" stdDeviation="3.5" flood-color="#{shadow_color}" flood-opacity="#{shadow_opacity}"/>
      </filter>
      <radialGradient id="g-#{id}" cx="0.92" cy="0" r="0.85">
        <stop offset="0" stop-color="#{color}" stop-opacity="#{palette[:glow]}"/>
        <stop offset="1" stop-color="#{color}" stop-opacity="0"/>
      </radialGradient>
      <radialGradient id="m-#{id}" cx="0" cy="1" r="0.7">
        <stop offset="0" stop-color="#{color}" stop-opacity="#{palette[:mesh]}"/>
        <stop offset="1" stop-color="#{color}" stop-opacity="0"/>
      </radialGradient>
      <linearGradient id="e-#{id}" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="#{color}" stop-opacity="#{palette[:edge]}"/>
        <stop offset="0.45" stop-color="#{palette[:border]}" stop-opacity="0.9"/>
        <stop offset="1" stop-color="#{color}" stop-opacity="0.35"/>
      </linearGradient>
      <linearGradient id="h-#{id}" x1="0" y1="0" x2="1" y2="0">
        <stop offset="0" stop-color="#FFFFFF" stop-opacity="0"/>
        <stop offset="0.5" stop-color="#FFFFFF" stop-opacity="#{palette[:shine]}"/>
        <stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>
      </linearGradient>
      <linearGradient id="d-#{id}" x1="0" y1="0" x2="1" y2="0">
        <stop offset="0" stop-color="#{color}" stop-opacity="0.45"/>
        <stop offset="0.6" stop-color="#{palette[:border]}" stop-opacity="0.8"/>
        <stop offset="1" stop-color="#{palette[:border]}" stop-opacity="0"/>
      </linearGradient>
    </defs>
    <g transform="translate(#{PAD_X} #{PAD_TOP})">
    <rect width="#{w}" height="#{h}" rx="18" fill="#{palette[:bg]}" filter="url(#s-#{id})"/>
    <g clip-path="url(#c-#{id})">
      <rect width="#{w}" height="#{h}" fill="url(#g-#{id})"/>
      <rect width="#{w}" height="#{h}" fill="url(#m-#{id})"/>
      #{url_bar}
      <rect x="40" y="0" width="#{w - 80}" height="1.2" fill="url(#h-#{id})"/>
    </g>
    <rect x="0.6" y="0.6" width="#{w - 1.2}" height="#{h - 1.2}" rx="17.4" fill="none" stroke="url(#e-#{id})" stroke-width="1.2"/>
    <g transform="translate(0 #{BAR_H})">
    #{tile_svg(project, palette, id, at: [20, 22], size: 44)}
    <text x="76" y="42" font-family="#{FONT}" font-size="18" font-weight="700" letter-spacing="-0.2" fill="#{palette[:text]}" stroke="#{palette[:text]}" stroke-width="0.7" stroke-linejoin="round">#{e.(project[:name])}</text>
    <text x="76" y="60" font-family="#{FONT}" font-size="10.5" font-weight="700" letter-spacing="1.1" fill="#{label_color}">#{e.(kind.upcase)}</text>
    #{arrow}
    #{pitch}
    <rect x="20" y="137" width="#{w - 40}" height="1" fill="url(#d-#{id})"/>
    #{chips}</g></g></svg>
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
