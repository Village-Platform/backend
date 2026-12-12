class ListingCategorySerializer
  def self.render(category)
    { id: category.id, name: category.name, icon: category.icon, position: category.position }
  end
end
