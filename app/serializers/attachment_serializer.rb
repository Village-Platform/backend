# An uploaded image (a firm's or an article's attachment, or a user's avatar).
#
# `url` is a relative path to Active Storage's proxy, which needs no token: image loaders fetch
# without the API's headers. It carries the blob's signed id, so it can't be guessed from a record
# id, never changes for a given file (served with a cache-forever header), and a new upload gets a
# new URL. Whoever holds it can fetch the image until the file is removed.
class AttachmentSerializer
  # Expects the blob to be preloaded on collections (`attachments_attachments: :blob`).
  def self.render(attachment)
    { id: attachment.id, url: path(attachment), content_type: attachment.content_type }
  end

  def self.path(attachment)
    Rails.application.routes.url_helpers.rails_storage_proxy_path(attachment, only_path: true)
  end
end
