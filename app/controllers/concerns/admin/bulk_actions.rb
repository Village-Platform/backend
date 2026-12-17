module Admin
  # The "apply to the selected rows" actions on index pages. Each record goes through the same
  # code as its single-row action, one at a time, so a refusal on one (already approved, delete
  # restricted by a dependent) skips that record and the rest still go through.
  module BulkActions
    # One page is at most 50 rows (Pagination); this bounds a hand-crafted request.
    MAX_IDS = 100

    private

    # The ids the index page's checkboxes sent, as integers; junk values are dropped.
    def bulk_ids
      Array(params[:ids]).filter_map { |id| Integer(id, exception: false) }.uniq.first(MAX_IDS)
    end

    # Yields every selected record in `scope`; the block returns whether it succeeded. Ends with
    # one flash counting both, e.g. "تم حذف 3 من 4." Ids missing from the scope count as failures.
    def bulk_apply(scope, label:, fallback:)
      ids = bulk_ids
      return redirect_back_or_to(fallback, alert: "لم يتم تحديد أي عنصر.") if ids.empty?

      done = scope.where(id: ids).to_a.count { |record| yield(record) }
      message = "تم #{label} #{done} من #{ids.size}."
      flash_type = done.zero? ? :alert : :notice
      redirect_back_or_to fallback, flash_type => message
    end

    # Soft delete (or plain delete) through the model, so restrict_with_error still applies.
    # Already soft-deleted rows are excluded: destroying one again would delete it for good.
    def bulk_destroy_in(scope, fallback:)
      model = scope.klass
      scope = scope.where(deleted_at: nil) if model.respond_to?(:paranoid?) && model.paranoid?
      bulk_apply(scope, label: "حذف", fallback:) { |record| record.destroy.present? }
    end

    # Brings soft-deleted rows back, each through `recover` like the row's own restore button.
    def bulk_restore_in(scope, fallback:)
      bulk_apply(scope.only_deleted, label: "استعادة", fallback:) { |record| record.recover.present? }
    end
  end
end
