# Cookie session is used only by the admin dashboard; the mobile API uses JWT bearer tokens.
Rails.application.config.session_store :cookie_store,
  key: "_aghour_admin_session",
  same_site: :lax,
  secure: Rails.env.production?,
  httponly: true,
  # A persistent cookie, so a reviewer stays signed in across browser restarts. AdminSession::TTL
  # still ends the sign-in a week after the password, however often the cookie is refreshed.
  expire_after: 1.week
