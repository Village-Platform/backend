# Reads uploaded files from a multipart request. A missing part, or a plain string in its place
# (which Active Storage would take for a signed blob id), is a 400 bad_request.
#
# The declared content type is replaced by one read from the bytes alone. Active Storage falls back
# to the client's claim when the bytes carry no known signature, so without this a text or HTML file
# sent as "image/png" would pass ImageValidation and be served as an image.
module ImageUploadParam
  private

  def image_upload(key)
    file = params.require(key)
    raise ActionController::ParameterMissing, key unless file.is_a?(ActionDispatch::Http::UploadedFile)

    sniff_content_type(file)
  end

  def image_upload_list(key, ids: false, strip_metadata: false)
    return unless params.key?(key)

    list = params[key]
    raise ActionController::ParameterMissing, key unless list.is_a?(Array)

    list.map do |item|
      if item.is_a?(ActionDispatch::Http::UploadedFile)
        file = sniff_content_type(item)
        strip_metadata ? ImageMetadata.strip_upload!(file) : file
      elsif ids && item.to_s.match?(/\A\d+\z/)
        item.to_s
      else
        raise ActionController::ParameterMissing, key
      end
    end
  end

  def sniff_content_type(file)
    file.content_type = Marcel::MimeType.for(file.tempfile)
    file.tempfile.rewind
    file
  end
end
