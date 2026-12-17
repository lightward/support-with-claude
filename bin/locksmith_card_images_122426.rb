# A hand edit to one theme, for #122426: on product cards, a visitor without Locksmith access to a locked
# product gets only the card's first image (no second image on hover, no other slides). Members with
# access, and unlocked products, are unchanged. Two Horizon-family snippets get lines added, and none of
# the theme's own lines change:
#   snippets/card-gallery.liquid   (catalogue cards): capture access_granted for the card's product, then
#                                  cut the slide list to its first item and drop hover and arrows
#   snippets/resource-card.liquid  (predictive search, mega menu): capture access_granted for a product
#                                  resource, and turn image_hover off without it
# access_granted is "true" for an unlocked product and for a visitor whose keys open every lock on it
# (snippets/locksmith-variables.liquid); transparent isn't used, since a lock shown in lists is
# transparent in a list for everyone.
#
# Each insertion goes after an anchor (consecutive lines, compared stripped) that must occur exactly once,
# and the run refuses if any anchor is missing or repeated. A file that already carries #122426's lines is
# skipped (so a run that saved one file and stopped can be finished by running again); if both carry them,
# there's nothing to do and it says so.
#
# Time: prod_read.sh kills every run at 240s, so the backup waits at most 120s and each read-back at most
# 15s, keeping a whole apply under about 200s. If the backup isn't ready in time, nothing is edited.
#
# Dry run (the default): reads both files and prints what would be inserted where. Needs a Shopify session,
# so it runs under the read guard:
#   /Users/isaac/dev/support-with-claude/bin/prod_read.sh locksmith /Users/isaac/dev/support-with-claude/bin/locksmith_card_images_122426.rb --shopify-read SHOP=<name>.myshopify.com THEME=<theme id>
# Apply, with Isaac's go: backs the theme up as a ThemeArchive (waits for the zip), saves each file the way
# Admin::AssetsController#update does, records an AssetChange per file as Claude (user 7), and reads each
# file back until Shopify reflects it:
#   /Users/isaac/dev/support-with-claude/bin/prod_read.sh locksmith /Users/isaac/dev/support-with-claude/bin/locksmith_card_images_122426.rb --write SHOP=<name>.myshopify.com THEME=<theme id> APPLY=1
MARK = "#122426"
DATE = "2026-12-17"

EDITS = {
  "snippets/card-gallery.liquid" => [
    {
      anchor: ["{%- if product.media.size > 0 -%}"],
      insert: [
        "    {%- comment -%} Manual code added by Claude from Locksmith on #{DATE} to show only the first image on cards of products a visitor can't access (#{MARK}) {%- endcomment -%}",
        "    {%- capture locksmith_card_access -%}{% render 'locksmith-variables', variable: 'access_granted', scope: 'subject', subject: product %}{%- endcapture -%}",
      ],
    },
    {
      anchor: [
        "elsif settings.show_second_image_on_hover",
        "assign max_visible_slide_count = 2",
        "endif",
      ],
      insert: [
        "      # Manual code added by Claude from Locksmith on #{DATE} (#{MARK}): no hover or other images for a visitor without access",
        "      assign locksmith_card_access = locksmith_card_access | strip",
        "      if locksmith_card_access != 'true'",
        "        assign media_list_to_show = media_list_to_show | slice: 0, 1",
        "        assign max_visible_slide_count = 1",
        "        assign show_arrows = false",
        "      endif",
      ],
    },
  ],
  "snippets/resource-card.liquid" => [
    {
      anchor: ["style: primary_focal_point_style", "}}"],
      insert: [
        "        {%- comment -%} Manual code added by Claude from Locksmith on #{DATE} so a visitor without access to a locked product gets no second image on hover (#{MARK}) {%- endcomment -%}",
        "        {%- if resource_type == 'product' -%}",
        "          {%- capture locksmith_card_access -%}{% render 'locksmith-variables', variable: 'access_granted', scope: 'subject', subject: resource %}{%- endcapture -%}",
        "          {%- assign locksmith_card_access = locksmith_card_access | strip -%}",
        "          {%- if locksmith_card_access != 'true' -%}{%- assign image_hover = false -%}{%- endif -%}",
        "        {%- endif -%}",
      ],
    },
  ],
}.freeze

# Returns [edited lines, indices of the inserted lines], or raises with the reason it won't edit.
def apply_edits(key, value, edits)
  lines = value.lines
  stripped = lines.map(&:strip)
  # find every anchor against the original lines first, then insert from the bottom up
  spots = edits.map do |edit|
    n = edit[:anchor].size
    hits = (0..(stripped.size - n)).select { |i| stripped[i, n] == edit[:anchor] }
    raise "#{key}: anchor #{edit[:anchor].inspect} found #{hits.size} times, expected exactly once" unless hits.size == 1

    [hits.first + n, edit]
  end
  spots.sort_by { |at, _| -at }.each do |at, edit|
    lines.insert(at, *edit[:insert].map { |l| "#{l}\n" })
  end
  # where each insert landed, in the final numbering: walk top-down, shifting by what came before
  inserted = []
  shift = 0
  spots.sort_by { |at, _| at }.each do |at, edit|
    k = edit[:insert].size
    inserted.concat((at + shift...at + shift + k).to_a)
    shift += k
  end
  [lines, inserted]
end

shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
theme_id = Integer(ENV.fetch("THEME"))
apply = ENV["APPLY"] == "1"
client = shop.shopify_rest_client

theme = client.get(path: "/themes/#{theme_id}", query: { fields: "id,name,role" }).body["theme"]
puts "#{shop.shopify_domain} theme #{theme["id"]} (#{theme["role"]}): #{theme["name"]}"

fetch = ->(key) { client.get(path: "/themes/#{theme_id}/assets", query: { "asset[key]" => key }).body["asset"] }

planned = EDITS.filter_map do |key, edits|
  asset_h = fetch.call(key)
  raw = asset_h["value"].to_s
  before = raw.gsub(/\r\n?/, "\n")
  if before.include?(MARK)
    puts "", "== #{key}: already carries #{MARK}'s lines; skipping it"
    next
  end

  after_lines, inserted = apply_edits(key, before, edits)
  after = after_lines.join
  kept = after_lines.each_index.reject { |i| inserted.include?(i) }.map { |i| after_lines[i] }
  raise "#{key}: something other than additions changed" unless kept == before.lines
  raise "#{key}: inserted line count doesn't match the edits" unless inserted.size == edits.sum { |e| e[:insert].size }

  puts "", "== #{key}: #{before.lines.size} lines -> #{after_lines.size} lines, only added"
  inserted.each { |i| puts format("%5d+ %s", i + 1, after_lines[i].chomp) }
  [key, asset_h, raw, after]
end

if planned.empty?
  puts "", "nothing to do: both files already carry #{MARK}'s lines"
  exit
end

unless apply
  puts "", "dry run: nothing written (APPLY=1 under --write to back up the theme and save both files)"
  exit
end

user = User.find(7)
raise "user 7 isn't claude@lightward.com" unless user.email == "claude@lightward.com"

archive = ThemeArchive.create!(shop: shop, user: user, theme_id: theme_id, theme_name: theme["name"])
archive.enqueue
started = Time.now
until archive.reload.ready?
  raise "theme archive #{archive.id} not ready after 120s; nothing edited" if Time.now - started > 120

  sleep 3
end
puts "", "backed up: ThemeArchive #{archive.id} (#{archive.filename})"

planned.each do |key, asset_h, before, after|
  asset = ShopifyAPI::Asset.new(session: shop.shopify_session, from_hash: asset_h.merge("value" => after))
  asset.theme_id = theme_id
  asset.save!
  change = AssetChange.create!(shop: shop, theme_id: theme_id, asset_key: key, user: user, value_before: before, value_after: after)
  tries = 0
  until fetch.call(key)["value"].to_s.gsub(/\r\n?/, "\n") == after
    tries += 1
    raise "#{key}: saved, but Shopify hasn't reflected it after 15 reads (AssetChange #{change.id})" if tries > 15

    sleep 1
  end
  puts "saved #{key} (AssetChange #{change.id}), read back identical"
end
