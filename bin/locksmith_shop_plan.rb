# A shop's Shopify plan as Shopify states it now: the display name, and the booleans partnerDevelopment and
# shopifyPlus from shop.plan. For the hundred-year trial's test (Isaac, 2026-12-19, #121526): a store qualifies when
# Shopify says partnerDevelopment is true, read live, not inferred from a plan name ("basic" in our records can be
# "Basic App Development" on Shopify's side).
#
# Read-only GraphQL, under the Shopify read guard, a standing go:
#   /Users/isaac/dev/support-with-claude/bin/prod_read.sh locksmith /Users/isaac/dev/support-with-claude/bin/locksmith_shop_plan.rb --shopify-read SHOP=<name>.myshopify.com
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
plan = shop.shopify_graphql_client.query(query: "{ shop { plan { displayName partnerDevelopment shopifyPlus } } }")
  .body.dig("data", "shop", "plan") || {}
puts "#{shop.shopify_domain}: our record's plan name #{shop.shopify_plan_name.inspect}"
puts "Shopify says: displayName #{plan["displayName"].inspect}, partnerDevelopment #{plan["partnerDevelopment"].inspect}, shopifyPlus #{plan["shopifyPlus"].inspect}"
