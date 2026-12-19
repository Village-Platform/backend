# A wanted request (طلبات الشراء والإيجار). Never carries the requester's phone: that comes only from
# GET /wanted_requests/:id/contact, for signed-in users. Expects
# `category: [ :attribute_definitions, { parent: :attribute_definitions } ]` preloaded on lists.
class WantedRequestSerializer
  def self.render(request, user: nil)
    policy = WantedRequestPolicy.new(user, request)
    {
      id: request.id,
      title: request.title,
      details: request.details,
      deal_type: request.deal_type,
      category: ListingSerializer.category(request.category),
      sub_type: request.sub_type,
      budget_max: request.budget_max,
      area_min_m2: request.area_min_m2&.to_f,
      area_max_m2: request.area_max_m2&.to_f,
      attributes: request.specs,
      facts: request.facts,
      status: request.status,
      rejection_reason: policy.close? ? request.rejection_reason : nil,
      created_at: request.created_at,
      approved_at: request.approved_at,
      expires_at: request.expires_at,
      closed_at: request.closed_at,
      mine: user.present? && request.owner_id == user.id,
      can: { close: policy.close?, contact: policy.contact?, review: policy.review? }
    }
  end
end
