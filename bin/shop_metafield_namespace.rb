# A shop's own metafields in one namespace (not Locksmith's), for when another app's settings decide what a storefront
# shows. For #122736: a theme gating content on shop.metafields.simplee.memberships (Appstle Memberships' old theme
# snippet), where what matters is whether that gate is active and which pages and tags its rules name.
#
# Prints each metafield's key, type and length. Values print only when NAMESPACE is in SHOWN (an app's config the
# merchant set up, not secrets): JSON whole, text up to 120 characters. Any other namespace prints no values at all, and
# Locksmith's own namespace is refused outright, since it holds the signing key (a reader's catch, 2026-12-19).
#
# Read-only GraphQL, under the Shopify read guard, a standing go:
#   /Users/isaac/dev/support-with-claude/bin/prod_read.sh locksmith /Users/isaac/dev/support-with-claude/bin/shop_metafield_namespace.rb --shopify-read SHOP=<name>.myshopify.com NAMESPACE=<namespace>
SHOWN = %w[simplee].freeze
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
ns = ENV.fetch("NAMESPACE").downcase
raise "NAMESPACE must be a plain word" unless ns.match?(/\A[a-z0-9_-]+\z/)
raise "refusing the locksmith namespace: it holds the signing key" if ns.start_with?("locksmith") || ns.include?("app--")

body = shop.shopify_graphql_client.query(
  query: "query($ns: String!) { shop { metafields(first: 50, namespace: $ns) { nodes { key type value } pageInfo { hasNextPage } } } }",
  variables: { ns: ns },
).body
raise "GraphQL errors: #{Array(body["errors"]).map { it["message"] }.join("; ")}" if body["errors"].present?
mfs = body.dig("data", "shop", "metafields") or raise "no metafields in the response"
nodes = mfs["nodes"] || []
puts "#{shop.shopify_domain}: #{nodes.size} metafield(s) in namespace #{ns.inspect}#{mfs.dig("pageInfo", "hasNextPage") ? " (first 50 only; more exist)" : ""}"
nodes.each do |m|
  v = m["value"].to_s
  shown = if !SHOWN.include?(ns) then "(value not printed)"
          elsif m["type"].to_s.include?("json") then v
          else v.gsub(/\s+/, " ")[0, 120]
          end
  puts "- #{m["key"]} (#{m["type"]}, #{v.length} chars): #{shown}"
end
