module Reactions
  # Reaction counts per kind and the user's own reaction for a page of records of one Reactable
  # class, in two queries (not two per record). Serializers read it per record.
  class Summary
    EMPTY_COUNTS = Reaction.kinds.keys.index_with(0).freeze

    def self.load(records, user)
      records = Array(records)
      new(records.first&.class&.polymorphic_name, records.map(&:id), user)
    end

    def initialize(type, ids, user)
      scope = Reaction.where(reactable_type: type, reactable_id: ids)
      @counts = {}
      scope.group(:reactable_id, :kind).count.each do |(id, kind), n|
        (@counts[id] ||= EMPTY_COUNTS.dup)[kind] = n
      end
      @mine = user ? scope.where(user:).pluck(:reactable_id, :kind).to_h : {}
    end

    # { "like" => n, "love" => n, "pray" => n }, zeros included.
    def counts(id) = @counts.fetch(id, EMPTY_COUNTS)
    # The user's reaction key, nil if none (or a guest).
    def mine(id) = @mine[id]
  end
end
