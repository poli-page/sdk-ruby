require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

begin
  client.documents.get("doc_INV-001")
rescue PoliPage::Error => e
  case e.code
  when "ORGANIZATION_PAYMENT_GRACE" then warn "Subscription has unpaid invoices."
  when "ORGANIZATION_CANCELLED"     then warn "Subscription cancelled — service is read-only."
  when "ORGANIZATION_PURGED"        then warn "Organization has been purged."
  when "API_KEY_EXPIRED"            then warn "Key expired: create a new key in the dashboard and update POLI_PAGE_API_KEY."
  when "PROJECT_OUT_OF_SCOPE"       then warn "The key is restricted to other projects: use a key that includes this project."
  when "PROJECT_ROLE_REQUIRED"      then warn "Your role on this restricted project is too low (see requiredRole in the body): ask a maintainer of the project, or an owner or admin, for it."
  when "PROJECT_ACCESS_REQUIRES_PRO" then warn "Project-level access needs the Pro plan or above."
  when "DOCUMENT_NOT_FOUND"         then warn "Answer 404" # also a stored document outside a restricted key's projects
  when "DOCUMENT_GONE"              then warn "Answer 410" # deleted, or a sandbox document past 30 days
  else
    raise
  end
end
