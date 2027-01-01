# Create a sender domain in Postmark ahead of time, so a Mechanic shop can add and verify its DNS records while its
# current custom sender keeps sending (#123173). Changing the sender in Mechanic's settings switches at once: an approved
# new address with an unverified domain sends from the default address until the domain verifies. A domain that's already
# in Postmark and verified is picked up as it is on that save (EmailConcern#ensure_postmark_domain, "Domain already exists.").
#
# Runs in mechanic-api production through prod_read.sh, on Isaac's go each time (it's an outside write):
#   prod_read.sh mechanic …/mechanic_prepare_sender_domain.rb SHOP=<name>.myshopify.com DOMAIN=<domain>                   (says what it would do)
#   prod_read.sh mechanic …/mechanic_prepare_sender_domain.rb --write APPLY=1 SHOP=… DOMAIN=…                             (creates it, prints its records)
#   prod_read.sh mechanic …/mechanic_prepare_sender_domain.rb --write APPLY=1 VERIFY=<the domain id it printed> SHOP=… DOMAIN=…  (asks Postmark to check the records)
# It never saves the shop. DNS records are public by nature, so they're printed whole.
domain = ENV.fetch("DOMAIN").downcase
shop = Shop.find_by!(shopify_domain: ENV.fetch("SHOP"))
abort "REFUSED: not a bare domain: #{domain}" unless domain.match?(/\A[a-z0-9-]+(\.[a-z0-9-]+)+\z/)
abort "REFUSED: the shop isn't approved for email" unless shop.approved_for_email
# only the domain of the shop's own email, so the sender is approved as soon as the merchant saves it
email_domain = shop.shopify_email.to_s.split("@").last.to_s.downcase
abort "REFUSED: #{domain} isn't the domain of this shop's email" unless domain == email_domain
others = Shop.where.not(id: shop.id).where("lower(approved_email_from_address) LIKE ?", "%@#{domain}").count
puts "#{shop.shopify_domain}: sends from #{shop.email_from_address}; other shops with an approved sender at #{domain}: #{others}"
show = lambda do |d|
  puts "domain #{d[:name]} id=#{d[:id]} dkim_verified=#{d[:dkim_verified]} return_path_verified=#{d[:return_path_domain_verified]}"
  puts "TXT   #{d[:dkim_pending_host].presence || d[:dkim_host]}"
  puts "      #{d[:dkim_pending_text_value].presence || d[:dkim_text_value]}"
  puts "CNAME #{d[:return_path_domain]}"
  puts "      #{d[:return_path_domain_cname_value]}"
end
if ENV["APPLY"] != "1"
  puts "would create #{domain} in Postmark with return path mechanic-bounces.#{domain}; nothing done"
  exit
end
client = Postmark::AccountApiClient.new(ENV.fetch("POSTMARK_ACCOUNT_API_TOKEN"))
if ENV["VERIFY"]
  id = Integer(ENV["VERIFY"])
  found = client.get_domain(id)
  abort "REFUSED: domain #{id} is #{found[:name]}, not #{domain}" unless found[:name] == domain
  # both records have to verify before Mechanic sends from the domain; safe to run again
  [:verify_domain_dkim, :verify_domain_return_path].each do |check|
    client.public_send(check, id)
  rescue => error
    puts "#{check} didn't finish: #{error.class}: #{error.message}"
  end
  show.(client.get_domain(id))
else
  begin
    show.(client.create_domain(name: domain, return_path_domain: "mechanic-bounces.#{domain}"))
  rescue Postmark::ApiInputError => error
    abort "Postmark refused, nothing created: #{error.message}" unless error.message == "Domain already exists."
    # already there, maybe from a run whose answer was lost: find it the way the app does, and print its records
    found = client.domains.find { |d| d[:name] == domain }
    abort "Postmark says #{domain} exists, and its list doesn't show it" unless found
    puts "already in Postmark; nothing created by this run"
    show.(client.get_domain(found[:id]))
  rescue => error
    abort "no answer from Postmark (#{error.class}); it may have been created. Run the same command again to see"
  end
end
