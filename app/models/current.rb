# Per-request state, reset by Rails around every request and job.
class Current < ActiveSupport::CurrentAttributes
  # Dorfsys::Availability for this request: the food_ordering flag and DorfSys's restaurant list are
  # read once, not once per firm in a list.
  attribute :dorfsys_availability
end
