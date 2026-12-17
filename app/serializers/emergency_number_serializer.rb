class EmergencyNumberSerializer
  def self.render(number)
    {
      id: number.id,
      name: number.name,
      number: number.number,
      alternative_number: number.alternative_number,
      icon: number.icon,
      tags: number.tags,
      show_on_home: number.show_on_home,
      home_label: number.home_title
    }
  end

  # GET /api/v1/emergency_numbers: the sections in CATEGORIES order (empty ones left out), each with
  # its numbers in position order, and the filter chips that match at least one number.
  def self.directory(numbers)
    by_category = numbers.group_by(&:category)
    used_tags = numbers.flat_map(&:tags).to_set
    {
      categories: EmergencyNumber::CATEGORIES.filter_map do |key|
        next unless by_category[key]

        { key:, name: EmergencyNumber.category_name(key), numbers: by_category[key].map { render(_1) } }
      end,
      filters: EmergencyNumber::TAGS.select { used_tags.include?(_1) }.map { { key: _1, name: EmergencyNumber.tag_name(_1) } }
    }
  end
end
