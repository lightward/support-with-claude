# Remove Locksmith's automatic (scan) hiding definitions for one theme file from a theme's hiding profile, the way
# the profile editor's "Remove" does (a {"deleted": true} entry in price_hiding_customizations, keyed
# "file|block|inline"), then queue an install into that theme so the wraps come out. Runs in locksmith-api
# production through prod_read.sh:
#   prod_read.sh locksmith …/locksmith_profile_drop_automatic.rb [--write] SHOP=<name>.myshopify.com THEME=<id> \
#     FILE=sections/<file>.liquid [CATEGORY=price] [APPLY=1]
# CATEGORY is price (default) or buy_buttons. Without APPLY=1 it only prints what's there and what would change.
# Prints identities, flags and counts: no theme content, no secrets. Refuses if the file has no automatic
# definitions in that category, or if they're all already removed. A rolled-back run can save but never queues.
domain = ENV.fetch("SHOP")
theme_id = Integer(ENV.fetch("THEME"))
file = ENV.fetch("FILE")
category = ENV.fetch("CATEGORY", "price")
apply = ENV["APPLY"] == "1"
abort "CATEGORY must be one of #{Locksmith::PriceHidingScanner::CATEGORIES.inspect}" unless
  Locksmith::PriceHidingScanner::CATEGORIES.include?(category)

shop = Shop.find_by!(shopify_domain: domain)
profile = shop.theme_hiding_profiles.find_by(theme_id: theme_id)
abort "REFUSED: no hiding profile for theme #{theme_id}" if profile.nil?

theme = shop.shopify_themes&.find { |t| t.id == theme_id }
puts "theme #{theme_id}: role=#{theme&.role.inspect} profile enabled=#{profile.enabled.inspect}"
puts "categories in use by active locks: #{(shop.price_hiding_categories_in_use || []).inspect}"

Locksmith::PriceHidingScanner::CATEGORIES.each do |cat|
  defs = profile.price_hiding_scan&.dig(cat, "definitions") || []
  mine = defs.select { |d| d["file"] == file }
  overrides = profile.price_hiding_customizations&.dig(cat) || {}
  puts "#{cat}: #{defs.size} automatic definitions in this theme, #{mine.size} for #{file}"
  mine.each do |d|
    id = ThemeHidingProfile.price_hiding_definition_identity(d)
    puts "  #{id.inspect} current override=#{overrides[id].inspect}"
  end
end

defs = (profile.price_hiding_scan&.dig(category, "definitions") || []).select { |d| d["file"] == file }
abort "REFUSED: no automatic #{category} definitions for #{file} in theme #{theme_id}" if defs.empty?

customizations = (profile.price_hiding_customizations || {}).deep_dup
customizations[category] ||= {}
to_remove = defs.map { |d| ThemeHidingProfile.price_hiding_definition_identity(d) }
  .reject { |id| customizations[category].dig(id, "deleted") }
abort "REFUSED: every automatic #{category} definition for #{file} is already removed" if to_remove.empty?

to_remove.each { |id| customizations[category][id] = { "deleted" => true } }
puts "would mark removed (#{category}): #{to_remove.inspect}"
other_files = (profile.price_hiding_scan.dig(category, "definitions") || []).count { |d| d["file"] != file }
puts "left as they are: #{other_files} #{category} definitions in other files, and hand-written definitions " \
     "(#{profile.hiding_definitions.size}) untouched"

if !apply
  puts "dry run: nothing saved (APPLY=1 with --write saves and queues an install into theme #{theme_id})"
else
  profile.update!(price_hiding_customizations: customizations)
  fresh = ThemeHidingProfile.find_by!(shop_id: shop.id, theme_id: theme_id)
  remaining = fresh.customized_price_hiding_definitions(category).count { |d| d["file"] == file }
  puts "saved: #{file} now has #{remaining} active automatic #{category} definitions"

  if defined?(RolledBackReadGuard) || defined?(ShopifyReadGuard)
    puts "read-guarded run: install not queued (and this save rolls back)"
  else
    shop.enqueue_install_job!(theme_id: theme_id,
      comment: "automatic #{category} hiding removed from #{file} by Claude, with Isaac's go")
    puts "queued: install into theme #{theme_id}; check the installs page for its result"
  end
end
