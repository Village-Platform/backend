# Checks an image the apps upload: PNG, JPEG or WEBP (formats Android decodes without extra
# libraries) under a size cap. The API's upload actions set the type from the file's bytes first
# (ImageUploadParam), so what the client declared does not count.
module ImageValidation
  CONTENT_TYPES = %w[ image/png image/jpg image/jpeg image/webp ].freeze

  private

  # `size_label` is the cap as people read it ("4MB"), for the error message.
  def validate_image(attribute, blob, max_size:, size_label:)
    errors.add(attribute, I18n.t("errors.api.invalid_image_type")) unless CONTENT_TYPES.include?(blob.content_type)
    errors.add(attribute, I18n.t("errors.api.file_too_large", size: size_label)) if blob.byte_size > max_size
  end
end
