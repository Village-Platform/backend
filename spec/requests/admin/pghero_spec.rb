require "rails_helper"

# PgHero can run EXPLAIN and cancel queries, so it gets the dashboard's own sign-in rules
# (AdminSession.find_admin) and super admins only. Anyone else meets a 404, not a login page.
RSpec.describe "Admin PgHero", type: :request do
  it "opens for a signed-in super admin" do
    # PgHero probes pg_stat_statements and rescues the error, which aborts the spec's wrapping
    # transaction (not an issue outside tests). The test database has no such extension anyway.
    allow_any_instance_of(PgHero::Database).to receive(:query_stats_enabled?).and_return(false)
    sign_in_admin
    get "/admin/pghero/space"

    expect(response).to have_http_status(:ok)
  end

  it "is not there without a dashboard session" do
    get "/admin/pghero/space"

    expect(response).to have_http_status(:not_found)
  end

  it "is not there for an admin reviewer" do
    sign_in_admin(create(:user, :admin, password: "password123"))
    get "/admin/pghero/space"

    expect(response).to have_http_status(:not_found)
  end

  it "closes when the session expires" do
    sign_in_admin
    travel AdminSession::TTL + 1.minute
    get "/admin/pghero/space"

    expect(response).to have_http_status(:not_found)
  end

  it "closes when the password changes elsewhere (token version bumped)" do
    admin = sign_in_admin
    admin.update!(password: "a-new-password-1")
    get "/admin/pghero/space"

    expect(response).to have_http_status(:not_found)
  end

  it "stays closed between the password and the authenticator code", reviewer_mfa: "required" do
    sign_in_admin
    get "/admin/pghero/space"

    expect(response).to have_http_status(:not_found)
  end
end
