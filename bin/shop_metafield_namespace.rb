# A shop's own metafields in one namespace (not Locksmith's), for when another app's settings decide what a storefront
# shows. For #122736: a theme gating content on shop.metafields.simplee.memberships (Appstle Memberships' old theme
# snippet), where what matters is whether that gate is active and which pages and tags its rules name.
#
# Prints each metafield's key, type and length; JSON values are printed whole only when NAMESPACE is in SHOWN (an app's
# config the merchant set up, not secrets); others print their first 120 characters with whitespace collapsed.
#
# Read-only GraphQL, under the Shopify read guard, a standing go:
#   /Users/isaac/dev/support-with-claude/bin/prod_read.sh locksmith /Users/isaac/dev/support-with-claude/bin/shop_metafield_namespace.rb --shopify-read SHOP=<name>.myshopify.com NAMESPACE=<namespace>
SHOWN = %w[simplee].freeze
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
ns = ENV.fetch("NAMESPACE")
raise "NAMESPACE must be a plain word" unless ns.match?(/\A[a-z0-9_-]+\z/i)

nodes = shop.shopify_graphql_client.query(
  query: "query($ns: String!) { shop { metafields(first: 50, namespace: $ns) { nodes { key type value } } } }",
  variables: { ns: ns },
).body.dig("data", "shop", "metafields", "nodes") || []
puts "#{shop.shopify_domain}: #{nodes.size} metafield(s) in namespace #{ns.inspect}"
nodes.each do |m|
  v = m["value"].to_s
  shown = SHOWN.include?(ns) && m["type"].to_s.include?("json") ? v : v.gsub(/\s+/, " ")[0, 120]
  puts "- #{m["key"]} (#{m["type"]}, #{v.length} chars): #{shown}"
end
