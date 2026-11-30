require "rails_helper"

RSpec.describe "Firm and article attachments API", type: :request do
  def png = fixture_file_upload("receipt.png", "image/png")

  def add_image(path, user, file = png)
    post "#{path}/attachments", params: { file: }, headers: auth_headers(user)
  end

  # Attaches without the API, for setting up a record that already has images.
  def attach_images(record, count)
    count.times { record.attachments.attach(io: file_fixture("receipt.png").open, filename: "image.png") }
  end

  describe "firms" do
    let(:owner) { create(:user, :subscribed) }
    let(:firm) { create(:firm, owner:) }
    let(:path) { "/api/v1/firms/#{firm.id}" }

    it "adds an image and answers with the firm and its attachments" do
      add_image(path, owner)

      expect(response).to have_http_status(:created)
      attachment = json.dig("data", "attachments").sole
      expect(attachment).to include("id" => firm.attachments.sole.id, "content_type" => "image/png")

      get attachment["url"]
      follow_redirect! while response.redirect?
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("image/png")
    end

    it "lists the attachments in the firm JSON, in show and in the index" do
      attach_images(firm, 2)

      get path
      expect(json.dig("data", "attachments").size).to eq(2)

      get "/api/v1/firms"
      expect(json["data"].sole["attachments"].map { _1["id"] }).to match_array(firm.attachments.ids)
    end

    it "refuses a sixth image" do
      attach_images(firm, ImageAttachments::MAX)
      add_image(path, owner)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details", "attachments").first).to include(ImageAttachments::MAX.to_s)
      expect(firm.reload.attachments.count).to eq(ImageAttachments::MAX)
    end

    it "refuses a file that is not an image" do
      add_image(path, owner, fixture_file_upload("receipt.txt", "image/jpeg"))

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details")).to have_key("attachments")
      expect(firm.reload.attachments).to be_empty
    end

    it "refuses an image over the size limit" do
      stub_const("ImageAttachments::MAX_SIZE", 10)
      add_image(path, owner)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig("error", "details", "attachments").first).to include("4MB")
    end

    it "answers 400 without the multipart part" do
      post "#{path}/attachments", headers: auth_headers(owner)
      expect(response).to have_http_status(:bad_request)
    end

    it "lets only those who may edit the firm change its images" do
      add_image(path, create(:user, :subscribed))
      expect(response).to have_http_status(:forbidden)

      post "#{path}/attachments", params: { file: png }
      expect(response).to have_http_status(:unauthorized)

      add_image(path, create(:user, :super_admin))
      expect(response).to have_http_status(:created)
    end

    it "sends an approved firm back to review when an owner who cannot publish directly adds an image" do
      unsubscribed = create(:user)
      firm = create(:firm, owner: unsubscribed)
      add_image("/api/v1/firms/#{firm.id}", unsubscribed)

      expect(response).to have_http_status(:created)
      expect(json.dig("data", "status")).to eq("pending")
      expect(firm.reload).to be_pending
    end

    it "keeps the status when a subscribed owner adds an image" do
      add_image(path, owner)

      expect(json.dig("data", "status")).to eq("active")
    end

    it "removes an image without sending the firm to review" do
      unsubscribed = create(:user)
      firm = create(:firm, owner: unsubscribed)
      attach_images(firm, 2)
      gone, kept = firm.attachments.to_a

      delete "/api/v1/firms/#{firm.id}/attachments/#{gone.id}", headers: auth_headers(unsubscribed)

      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "attachments").map { _1["id"] }).to eq([ kept.id ])
      expect(json.dig("data", "status")).to eq("active")
    end

    it "does not reach another firm's image" do
      other = create(:firm)
      attach_images(other, 1)

      delete "#{path}/attachments/#{other.attachments.sole.id}", headers: auth_headers(owner)

      expect(response).to have_http_status(:not_found)
      expect(other.reload.attachments.count).to eq(1)
    end

    it "purges the images when the firm is deleted" do
      attach_images(firm, 2)

      expect { firm.destroy! }.to have_enqueued_job(ActiveStorage::PurgeJob).twice
      expect(ActiveStorage::Attachment.where(record_type: "Firm", record_id: firm.id)).to be_empty
    end
  end

  describe "articles" do
    let(:author) { create(:user, :super_admin) }
    let(:article) { create(:article, author:) }
    let(:path) { "/api/v1/articles/#{article.id}" }

    it "adds and removes an image" do
      add_image(path, author)

      expect(response).to have_http_status(:created)
      id = json.dig("data", "attachments").sole["id"]

      get "/api/v1/articles"
      expect(json["data"].sole["attachments"].map { _1["id"] }).to eq([ id ])

      delete "#{path}/attachments/#{id}", headers: auth_headers(author)
      expect(response).to have_http_status(:ok)
      expect(json.dig("data", "attachments")).to eq([])
    end

    it "sends an approved article back to review when an author who cannot publish directly adds an image" do
      writer = create(:user)
      article = create(:article, author: writer)
      add_image("/api/v1/articles/#{article.id}", writer)

      expect(response).to have_http_status(:created)
      expect(json.dig("data", "review_status")).to eq("pending")
    end

    it "refuses a sixth image" do
      attach_images(article, ImageAttachments::MAX)
      add_image(path, author)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "lets only the author or a super admin change the images" do
      add_image(path, create(:user))
      expect(response).to have_http_status(:forbidden)
    end
  end
end
