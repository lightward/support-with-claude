# Does one theme file survive Locksmith's install? Fetches the asset from Shopify, runs Locksmith's processing and
# stripping on it in memory, and prints whether stripping gives the original back (the install's idempotence check,
# liquid_assets_concern.rb), with the diffs when it doesn't. "Failed to process <file>" on the installs page is any
# exception for that file (its real error is in Rollbar with asset_key); this checks the one cause that's a
# round-trip mismatch, whose diff the stored error doesn't keep (#121717). Prints theme code, the merchant's and not a
# secret. Writes nothing; it needs a Shopify session, so it runs under the Shopify read guard:
#   prod_read.sh locksmith bin/locksmith_asset_roundtrip.rb --shopify-read SHOP=<name>.myshopify.com KEY=sections/cart.liquid [THEME=<id>]
# SHOW=1 prints the original -> processed diff even when the round trip holds: for a file Shopify refuses on save, whose
# error (in Rollbar) is about the processed text (#123126).
# THEME defaults to the main theme. When a file can't round-trip, the shop's Liquid asset blocklist ("Liquid assets to
# ignore", Settings > Advanced) lets installs skip it meanwhile; removing it from the list queues a reinstall.
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
key = ENV.fetch("KEY")
theme = ENV["THEME"].present? ? Integer(ENV["THEME"]) : shop.main_shopify_theme&.id
raise "no main theme" unless theme
asset = shop.shopify_rest_client.get(path: "/themes/#{theme}/assets", query: { "asset[key]" => key }).body["asset"]
raise "no such asset" unless asset
original = asset["value"].to_s
integration = shop.main_theme_integration
processed = integration.process_liquid(original.dup, key)
stripped = integration.strip_liquid(processed)
puts "#{key} on theme #{theme}: #{original.bytesize} bytes, #{original.lines.size} lines, ends with a newline: #{original.end_with?("\n")}"
puts "blocklisted on this shop: #{shop.liquid_asset_key_blocklisted?(key)}"
puts "processing changes it: #{processed != original}; stripping gives the original back: #{stripped == original}"
if stripped != original || ENV["SHOW"] == "1"
  opts = ["--unchanged-line-format=", "--old-line-format=[line %dn -] %L\n", "--new-line-format=[line %dn +] %L"]
  puts "--- original -> processed"
  puts Diffy::Diff.new(original, processed, diff: opts).to_s.strip[0, 4000]
  puts "--- original -> processed, then stripped"
  puts Diffy::Diff.new(original, stripped, diff: opts).to_s.strip[0, 4000]
end
