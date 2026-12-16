# Which locks does Locksmith's Liquid see on a product? Locksmith's theme code reads a product's applicable locks
# from the product's own `$app:locksmith.locks` metafield (written by SyncProductMetafieldsConcern
# #handle_product_locks_metafield, and per product by SyncSingleProductCollectionMembershipWorker after a
# products webhook), not from the database. So "this product in three locked collections behaves like it's in
# one" is settled by reading that metafield. For each handle this prints: the metafield's lock ids (each with its
# name and whether it's active in Locksmith now) and when Shopify last updated it; the product's collections that
# a Locksmith lock covers; and the lock ids a sync would write today from that membership (collection locks with
# "protects products inside" reaching the product, plus product locks), with the difference, if any.
#
# Shape only: ids, names, booleans, timestamps, handles. Never key conditions or secrets. Tag and vendor locks
# never go in this metafield (they're matched live in Liquid), so they're left out of "would write" too.
#
# Admin GraphQL queries only. Needs --shopify-read mode because getting a Shopify session can refresh the shop's
# token. Nothing is saved.
#   prod_read.sh locksmith …/locksmith_product_locks.rb --shopify-read SHOP=<name>.myshopify.com HANDLES=<a>:<b>
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
handles = ENV.fetch("HANDLES").split(":").reject(&:empty?)
abort "HANDLES is empty" if handles.empty?
client = shop.shopify_graphql_client
namespace = Shop::ResourceLockMetafieldDefinitionsConcern::LOCKSMITH_LOCKS_METAFIELD_NAMESPACE
key = Shop::ResourceLockMetafieldDefinitionsConcern::LOCKSMITH_LOCKS_METAFIELD_KEY

locks_by_id = shop.locks.index_by(&:id)
collection_lrs = shop.active_lock_resources_for(LockResource::ALL_COLLECTION_TYPES, with_lock_data: true).to_a
  .select { |lr| lr.lock.active_for_children? && shop.collection_row_reaches_products?(lr) }
product_lrs = shop.active_lock_resources_for("product", with_lock_data: true).to_a
locked_collection_ids = collection_lrs.map { |lr| lr.resource_id.to_i }.uniq
describe = ->(id) { (l = locks_by_id[id]) ? "#{id} #{(l.name.presence || "(unnamed)").inspect} active=#{l.active?}" : "#{id} (no such lock)" }

handles.each do |handle|
  q = <<~GQL
    query($q: String!) { products(first: 2, query: $q) { nodes {
      id handle status
      metafield(namespace: #{namespace.to_json}, key: #{key.to_json}) { value updatedAt }
      collections(first: 50) { nodes { id handle } }
    } } }
  GQL
  nodes = client.query(query: q, variables: { q: "handle:#{handle}" }).body.dig("data", "products", "nodes") || []
  node = nodes.find { |n| n["handle"] == handle }
  puts "== #{handle}"
  if node.nil?
    puts "  not found"
    next
  end
  product_id = node["id"].split("/").last.to_i
  puts "  status: #{node["status"]}"
  raw = node.dig("metafield", "value")
  stored = raw.present? ? Array(JSON.parse(raw)).map { |e| e["lock_id"].to_i } : nil
  puts "  metafield: #{stored.nil? ? "none" : "#{stored.size} lock(s)"}, updated #{node.dig("metafield", "updatedAt") || "-"}"
  Array(stored).each { |id| puts "    #{describe.(id)}" }
  member_ids = node.dig("collections", "nodes").map { |c| c["id"].split("/").last.to_i }
  locked_members = node.dig("collections", "nodes").select { |c| locked_collection_ids.include?(c["id"].split("/").last.to_i) }
  puts "  in locked collections: #{locked_members.map { |c| c["handle"] }.join(", ").presence || "none"} (of #{member_ids.size} collections)"
  want = collection_lrs.select { |lr| member_ids.include?(lr.resource_id.to_i) }.map(&:lock_id) +
    product_lrs.select { |lr| lr.resource_id.to_i == product_id }.map(&:lock_id)
  want = want.uniq.sort
  puts "  a sync today would write: #{want.empty? ? "none" : want.map { describe.(_1) }.join("; ")}"
  have = Array(stored).sort
  puts "  difference: #{want == have ? "none" : "missing #{(want - have).inspect}, extra #{(have - want).inspect}"}"
end
