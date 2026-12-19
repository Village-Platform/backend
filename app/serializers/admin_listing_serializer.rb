# A listing as a reviewer sees it: ListingSerializer plus the seller (with phone), the reports and
# the review fields. Expects :owner and :reports to be preloaded on collections, besides what
# ListingSerializer needs.
class AdminListingSerializer
  def self.render(listing)
    reports = listing.reports.sort_by(&:created_at)
    ListingSerializer.render(listing).merge(
      owner: { id: listing.owner.id, name: listing.owner.name, phone: listing.owner.phone },
      attribute_rows: listing.attribute_rows,
      flagged_at: listing.flagged_at,
      flag_reason: listing.flag_reason,
      reviewed_at: listing.reviewed_at,
      reports_count: reports.size,
      reports: reports.map do |report|
        { reason: report.reason, label: I18n.t("enums.listing_report.reason.#{report.reason}"),
          note: report.note, created_at: report.created_at }
      end
    )
  end
end
