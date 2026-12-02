# Add a theme file to a Locksmith shop's Liquid asset blocklist, or take one off it ("Liquid assets to ignore", under
# Advanced on the merchant's own Settings page). Runs in locksmith-api production through prod_read.sh:
#   prod_read.sh locksmith …/locksmith_asset_blocklist.rb [--write] SHOP=<name>.myshopify.com KEY=sections/cart.liquid ACTION=add|remove
# Prints the list before and what it would become. The save's own after_commit does the rest: adding a key resets that
# file in the theme (ResetThemeAssetsWorker), removing one queues a standard install. A dry run can't save (saving a
# shop reaches Shopify through its install hook, which the rolled-back guard refuses), so it says what the save would
# make and stops. Under --write it saves, then reads the shop afresh after the commit (a reload inside the same
# transaction would clear the change the after_commit looks for: #120856) and, for a removal, prints the install it
# queued, so the outside effect is checked rather than assumed. Refuses an add that's already there or a remove that
# isn't, and Locksmith's own snippets (the model drops those itself).
domain = ENV.fetch("SHOP")
key = ENV.fetch("KEY").strip
action = ENV.fetch("ACTION")
abort "ACTION must be add or remove" unless %w[add remove].include?(action)
abort "KEY looks like a theme file: <dir>/<name>.liquid" unless key.match?(%r{\A[a-z_-]+/[\w.-]+\.liquid\z})
abort "Locksmith's own snippets can't be blocklisted" if key.start_with?("snippets/locksmith")

shop = Shop.find_by!(shopify_domain: domain)
before = shop.liquid_asset_blocklist.to_a
puts "before: blocklist=#{before.inspect}"
if action == "add" && before.include?(key)
  puts "REFUSED: #{key} is already on the blocklist"
elsif action == "remove" && !before.include?(key)
  puts "REFUSED: #{key} isn't on the blocklist"
else
  after = action == "add" ? before + [key] : before - [key]
  effect = action == "add" ? "reset #{key} in the theme (ResetThemeAssetsWorker)" : "queue a standard install"
  if defined?(RolledBackReadGuard) || defined?(ShopifyReadGuard) # either read mode is a dry run; only --write saves
    puts "dry run, not saved: would set blocklist=#{after.inspect}, and the save would #{effect}"
  else
    started = Time.current
    shop.update!(liquid_asset_blocklist: after)
    fresh = Shop.find_by!(shopify_domain: domain)
    puts "after: blocklist=#{fresh.liquid_asset_blocklist.to_a.inspect}"
    if action == "remove"
      queued = fresh.installs.where("created_at >= ?", started).order(:created_at).map { "#{it.theme_id} #{it.comment.inspect}" }
      puts "installs queued since the save: #{queued.any? ? queued.join("; ") : "NONE (check: the after_commit should have queued one)"}"
    end
  end
end
