# Cancel a shop's Locksmith subscription the way the Settings page's "Cancel subscription" does
# (Api::IntegrationsController#cancel_shopify_subscription_charge): appSubscriptionCancel on the shop's current
# charge (no proration, so it ends at once), then extend the trial over the rest of the paid period, then clear the
# charge fields. For a merchant who asked us to cancel. Runs through prod_read.sh:
#   prod_read.sh locksmith …/locksmith_cancel_subscription.rb --shopify-read SHOP=<name>.myshopify.com   (dry run)
#   prod_read.sh locksmith …/locksmith_cancel_subscription.rb --write SHOP=<name>.myshopify.com APPLY=1
# The dry run reads the shop's active subscriptions from Shopify and prints what it would do. Prints ids, names,
# statuses, prices and dates only. Refuses a shop with no current charge, or whose charge isn't ACTIVE at Shopify.
domain = ENV.fetch("SHOP")
apply = ENV["APPLY"] == "1"
shop = Shop.find_by!(shopify_domain: domain)
charge_id = shop.subscription_charge_id
abort "REFUSED: #{domain} has no current subscription charge on record" if charge_id.blank?

read = shop.shopify_graphql_client.query(query: <<~GQL).body
  { currentAppInstallation { activeSubscriptions { id name status createdAt currentPeriodEnd
      lineItems { plan { pricingDetails { ... on AppRecurringPricing { price { amount currencyCode } interval } } } } } } }
GQL
subs = read.dig("data", "currentAppInstallation", "activeSubscriptions") || []
gid = "gid://shopify/AppSubscription/#{charge_id}"
puts "on record: charge #{charge_id}, price #{shop.subscription_price.inspect}, trial_ends_at #{shop.trial_ends_at.inspect}"
subs.each do |s|
  price = s.dig("lineItems", 0, "plan", "pricingDetails", "price")
  puts "at Shopify: #{s["id"]} #{s["name"].inspect} #{s["status"]} since #{s["createdAt"]}, period ends " \
       "#{s["currentPeriodEnd"]}, #{price&.values_at("amount", "currencyCode")&.join(" ")}"
end
current = subs.find { |s| s["id"] == gid }
abort "REFUSED: charge #{charge_id} isn't among the shop's active subscriptions at Shopify" if current.nil?
abort "REFUSED: charge #{charge_id} is #{current["status"]}, not ACTIVE" unless current["status"] == "ACTIVE"

unless apply
  puts "dry run: would cancel #{gid} (ends at once, no proration), extend the trial over the rest of the paid " \
       "period, and clear the charge fields (APPLY=1 with --write does it)"
  exit
end

result = shop.shopify_graphql_client.query(query: <<~GQL).body
  mutation { appSubscriptionCancel(id: #{gid.to_json}) { appSubscription { id status } userErrors { field message } } }
GQL
errors = result.dig("data", "appSubscriptionCancel", "userErrors")
abort "FAILED at Shopify: #{errors.inspect}" if errors.present?
puts "cancelled at Shopify: #{result.dig("data", "appSubscriptionCancel", "appSubscription", "status")}"
shop.extend_trial_for_cancelled_subscription(charge_id)
shop.update!(subscription_charge_id: nil, subscription_price: nil)
fresh = Shop.find(shop.id)
puts "after: charge #{fresh.subscription_charge_id.inspect}, trial_ends_at #{fresh.trial_ends_at.inspect}"
