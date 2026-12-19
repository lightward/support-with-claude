# Whether a shop's Locksmith signing-key metafields (locksmith.client_key, locksmith.client_key_previous) carry
# per-language translations, and whether each translation equals the current key, the previous one, or neither. For
# #122660 / locksmith-api #3055 (Ken's finding): a French translation of locksmith.client_key makes /fr/ pages check
# Locksmith's approvals against the wrong key, so locks never open there.
#
# Prints shape only: locales, and equality booleans. Never a key or a translation's value.
#
# Needs the shop to have granted read_translations; says so if it hasn't. Read-only GraphQL (queries only), so it runs
# under the Shopify read guard, a standing go:
#   /Users/isaac/dev/support-with-claude/bin/prod_read.sh locksmith /Users/isaac/dev/support-with-claude/bin/locksmith_key_translations.rb --shopify-read SHOP=<name>.myshopify.com
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
puts shop.shopify_domain
granted = shop.shopify_access_scopes_granted.to_s
puts "read_translations granted: #{granted.include?("read_translations")}"

client = shop.shopify_graphql_client
mf = client.query(query: <<~GQL).body.dig("data", "shop") || {}
  { shop { current: metafield(namespace: "locksmith", key: "client_key") { id value }
           previous: metafield(namespace: "locksmith", key: "client_key_previous") { id value } } }
GQL

# compared with the metafields' own base values (what Shopify serves the primary language), never Locksmith's cache,
# so this reads Shopify and writes nothing anywhere
current = mf.dig("current", "value").to_s
previous = mf.dig("previous", "value").to_s

%w[current previous].each do |which|
  m = mf[which]
  if m.nil?
    puts "#{which} key metafield: none"
    next
  end
  puts "#{which} key metafield: present, length #{m["value"].to_s.length}"
  unless granted.include?("read_translations")
    puts "  translations: can't read (no read_translations)"
    next
  end
  locales = client.query(query: "{ shopLocales { locale primary published } }").body.dig("data", "shopLocales") || []
  locales.reject { it["primary"] }.each do |loc|
    tr = client.query(
      query: "query($id: ID!, $l: String!) { translatableResource(resourceId: $id) { translations(locale: $l) { key value outdated } } }",
      variables: { id: m["id"], l: loc["locale"] },
    ).body.dig("data", "translatableResource", "translations") || []
    if tr.empty?
      puts "  #{loc["locale"]} (published: #{loc["published"]}): no translation"
    else
      tr.each do |t|
        v = t["value"].to_s
        puts "  #{loc["locale"]} (published: #{loc["published"]}): translation of #{t["key"]}, outdated: #{t["outdated"]}, equals current key: #{v == current}, previous: #{previous.present? && v == previous}, length #{v.length}"
      end
    end
  end
end
