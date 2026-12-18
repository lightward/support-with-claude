# Removes one secret link condition from a key that holds two or more, keeping the one whose code the merchant named,
# then queues the reinstall the admin queues after a lock save. For #122631: a key holding two secret link conditions
# needs a visitor to have arrived through both links (conditions in a key are ANDed), and the merchant asked us to keep
# the one their emails use and remove the other.
#
# Prints shape only: how many secret link conditions the key holds, which one equals KEEP (by position), and lengths.
# Never a code, and never a code's characters. KEEP arrives on the command line because the merchant sent it to us.
#
# Refuses unless: the key belongs to SHOP; it holds at least two secret link conditions; exactly one equals KEEP; and
# exactly one other secret link condition would be removed. Nothing else on the key changes.
#
# Dry run (rolled back, the default; the removal happens and rolls back, and no install is queued):
#   /Users/isaac/dev/support-with-claude/bin/prod_read.sh locksmith /Users/isaac/dev/support-with-claude/bin/locksmith_remove_secret_link_condition.rb SHOP=<name>.myshopify.com KEY=<key id> KEEP=<code>
# Apply, with Isaac's go:
#   …same… --write … APPLY=1   (LOCK=<lock id> asserts the key's lock)
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
key = shop.keys.find(Integer(ENV.fetch("KEY")))
raise "refusing: key #{key.id} is on lock #{key.lock_id}, not LOCK=#{ENV["LOCK"]}" if ENV["LOCK"] && key.lock_id != Integer(ENV["LOCK"])
keep = ENV.fetch("KEEP").to_s.strip
# a condition opens for a link whose query is ?ls=KEEP when its stored code is the whole query, one of its components,
# or the ls param (secret_link.rb, remote_condition): so a stored code may be KEEP itself or "ls=KEEP" (#122631's two
# were both the latter, and the first dry run refused for comparing only the bare code)
opens_for_keep = ->(code) { [keep, "ls=#{keep}"].include?(code.to_s.strip) }
apply = ENV["APPLY"] == "1"
raise "KEEP is empty" if keep.empty?

lock = key.lock
puts "#{shop.shopify_domain} lock #{lock.id} #{lock.name.inspect}, key #{key.id}"

# other settings: values only for these, names only for anything else (a condition retyped from a passcode can still
# carry passcodes in its settings, which must never print; a reader's catch, 2026-12-17)
SHOWN = %w[customer_autotag passcode_customer_autotag customer_remember secret_link_remember_customer automatic_timeout].freeze
shown = ->(c) {
  rest = c.settings.to_h.except("secret_link_code")
  rest.map { |k, v| SHOWN.include?(k) ? "#{k}=#{v.inspect}" : k }.join(", ").then { it.empty? ? "none" : it }
}

conditions = key.conditions.order(:id).to_a
links = conditions.select { it.type == "secret_link" } # the column is `type` (STI is off, key_condition.rb ~136)
puts "conditions on the key: #{conditions.size}; secret link conditions: #{links.size}"
links.each_with_index do |c, i|
  code = c.secret_link_code.to_s.strip
  rest = shown.call(c)
  puts "  secret link #{i + 1} (condition #{c.id}): length #{code.length}, opens for ?ls=KEEP: #{opens_for_keep.call(code)}, inverse: #{c.inverse.inspect}, other settings: #{rest.empty? ? "none" : rest}"
end

raise "refusing: an inverse (\"unless\") secret link condition is on this key" if links.any?(&:inverse)
matching = links.select { opens_for_keep.call(it.secret_link_code) }
others = links - matching
raise "refusing: the key holds #{links.size} secret link condition(s); expected at least two" if links.size < 2
raise "refusing: #{matching.size} secret link conditions open for ?ls=KEEP; expected exactly one" unless matching.size == 1
raise "refusing: #{others.size} other secret link conditions; expected exactly one to remove" unless others.size == 1

removing = others.first
# a setting only the removed condition carries (customer_autotag, say) goes with it: say so, so the reply can
dropped = removing.settings.to_h.except("secret_link_code").to_a - matching.first.settings.to_h.except("secret_link_code").to_a
puts "", "settings only the removed condition carries (they go with it): #{dropped.empty? ? "none" : dropped.map { |k, v| SHOWN.include?(k) ? "#{k}=#{v.inspect}" : k }.join(", ")}"
puts "", "would remove condition #{removing.id} (secret link #{links.index(removing) + 1}); keeping condition #{matching.first.id}"
# without APPLY=1 the removal is rolled back here, whichever mode prod_read.sh runs in (a reader's catch: under
# --write alone it would otherwise have committed with no reinstall queued)
KeyCondition.transaction do
  removing.destroy!
  remaining = KeyCondition.where(key_id: key.id).order(:id).pluck(:id)
  puts "conditions on the key after: #{remaining.size} (#{remaining.join(", ")})"
  raise ActiveRecord::Rollback unless apply
end

unless apply
  puts "", "rolled back; nothing saved and no reinstall queued (APPLY=1 under --write saves it and queues the reinstall)"
  exit
end
puts "saved: conditions on the key now: #{KeyCondition.where(key_id: key.id).count}"

shop.enqueue_standard_install_job!(comment: "removed a duplicate secret link condition from key #{key.id} for #122631, by Claude with Isaac's go")
puts "queued the reinstall"
