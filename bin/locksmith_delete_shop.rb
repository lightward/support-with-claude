# Delete an uninstalled store's Locksmith record now, for a merchant who asks for deletion before the 25 days are up.
# Runs in locksmith-api production through prod_read.sh, with SHOP in the environment, on Isaac's go:
#   prod_read.sh locksmith …/locksmith_delete_shop.rb SHOP=<name>.myshopify.com            (dry run: counts, no delete)
#   prod_read.sh locksmith …/locksmith_delete_shop.rb --write APPLY=1 SHOP=<name>.myshopify.com
# It deletes the way the daily vacuum does (Shop#delete_with_receipt!), so the same receipt stays behind, and that
# method itself refuses a store that is installed or subscribed. This refuses first, and says why. It can't be undone.
# Prints counts and dates only.
domain = ENV.fetch("SHOP")
shop = Shop.find_by(shopify_domain: domain)

if shop.nil?
  puts "#{domain}: no record; nothing to delete"
  puts "receipts are kept by Shopify's store id, not by domain, so this can't say whether one exists"
else
  puts "#{domain}: shop #{shop.id}, uninstalled=#{shop.uninstalled?} uninstalled_at=#{shop.uninstalled_at&.iso8601.inspect} " \
       "subscriber=#{shop.subscriber?}"
  puts "locks=#{shop.locks.count} keys=#{shop.keys.count} input_lists=#{shop.input_lists.count} " \
       "input_list_items=#{InputListItem.where(input_list_id: shop.input_lists.select(:id)).count}"

  if !shop.uninstalled?
    puts "REFUSED: Locksmith is still installed there, as far as our record shows"
  elsif shop.subscriber?
    puts "REFUSED: the record still shows a subscription"
  elsif ENV["APPLY"] != "1" || defined?(RolledBackReadGuard) || defined?(ShopifyReadGuard)
    puts "dry run: nothing deleted"
  else
    shop_id = shop.id
    receipt = shop.delete_with_receipt!
    # read back from the database, not from the call's own account of itself
    puts "record still there: #{Shop.exists?(id: shop_id)}"
    puts "receipt: #{receipt ? "deleted_at=#{receipt.reload.deleted_at.iso8601}" : "none (the delete declined; nothing changed)"}"
  end
end
