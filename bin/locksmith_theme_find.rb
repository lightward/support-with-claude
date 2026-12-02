# Where a theme draws prices and buy buttons: each Liquid file's matching lines, by file and line number, for outlining
# manual price and add-to-cart hiding before anyone edits (#121791: a merchant's Eurus theme had none, and the outline the
# merchant consents to has to name each file). Read only. Prints file keys, line numbers and the matching line
# trimmed to 160 characters (a theme's own code, which the team reads and edits as routine Locksmith work), never
# anything from the shop's records. Reads from Locksmith's asset cache by checksum first, Shopify only for misses,
# paced and capped like locksmith_theme_compare.rb.
#   prod_read.sh locksmith …/locksmith_theme_find.rb --shopify-read SHOP=<name>.myshopify.com THEME=<theme id> [WHAT=price|buy|both] [MAX_FETCH=80]
WHAT = ENV.fetch("WHAT", "both")
abort "WHAT is price, buy or both" unless %w[price buy both].include?(WHAT)
PATTERNS = {
  "price" => /render\s+['"][\w-]*price[\w-]*['"]|\|\s*money\b|\b(?:product|variant|item|card_product|product_card)\.(?:price|compare_at_price|price_min|price_max)\b/,
  "buy" => /\{%-?\s*form\s+['"]product['"]|name=["']add["']|add[-_]to[-_]cart|quick[-_]add|payment_button|buy[-_]buttons?\b|product[-_]form\b/
}.freeze
patterns = WHAT == "both" ? PATTERNS : PATTERNS.slice(WHAT)
IGNORED = Locksmith::ThemeIntegration::AssetsConcern::ASSET_KEY_SUFFIXES_TO_IGNORE

shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
theme = Integer(ENV.fetch("THEME"))
client = shop.shopify_rest_client
max_fetch = Integer(ENV.fetch("MAX_FETCH", "80"))
fetched = 0
capped = []

cached = lambda do |checksum|
  next nil if checksum.blank?
  bin = AssetCache.where(shopify_checksum: checksum).pick(:value_compressed)
  bin && Zlib::Inflate.inflate(bin).force_encoding(Encoding::UTF_8)
end

t = Array(shop.shopify_themes(raw: true)).find { |th| th["id"].to_i == theme }
assets = client.get(path: "/themes/#{theme}/assets", query: { fields: "key,checksum" }).body["assets"]
liquid = assets.select { |a| a["key"].end_with?(".liquid") && IGNORED.none? { |s| a["key"].end_with?(s) } && !a["key"].start_with?("snippets/locksmith") }
puts "theme #{theme}#{t ? " #{t["name"].inspect} (#{t["role"]})" : ""}: #{liquid.size} Liquid files; looking for #{patterns.keys.join(" and ")}"
found = 0
liquid.sort_by { it["key"] }.each do |a|
  v = cached.(a["checksum"])
  if v.nil?
    if fetched >= max_fetch
      capped << a["key"]
      next
    end
    sleep 0.5
    fetched += 1
    begin
      v = client.get(path: "/themes/#{theme}/assets", query: { "asset[key]" => a["key"], fields: "value" }).body.dig("asset", "value").to_s
    rescue ShopifyAPI::Errors::HttpResponseError => e
      puts "  (#{a["key"]} could not be read: HTTP #{e.code})"
      next
    end
  end
  hits = v.scrub.lines.each_with_index.filter_map do |line, i|
    kinds = patterns.select { |_, re| line.match?(re) }.keys
    "    #{i + 1} [#{kinds.join(",")}] #{line.strip[0, 160]}" if kinds.any?
  end
  next if hits.empty?
  found += 1
  puts "  #{a["key"]} (#{hits.size})", *hits
end
puts "#{found} file(s) with matches; fetched #{fetched} from Shopify, the rest from Locksmith's asset cache"
puts "FETCH CAP REACHED: #{capped.size} file(s) unread: #{capped.first(20).join(", ")}#{" …" if capped.size > 20}" if capped.any?
