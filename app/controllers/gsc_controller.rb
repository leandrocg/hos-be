class GscController < ActionController::API
  GOOGLE_SITES_ENDPOINT = "https://www.googleapis.com/webmasters/v3/sites".freeze
  TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token".freeze

  # GET /gsc/sites?session_id=...
  def sites
    session_id = params[:session_id].to_s
    if session_id.blank?
      render json: { error: "missing session_id" }, status: :bad_request
      return
    end

    token = OauthToken.find_by(session_id: session_id, provider: "google")
    unless token
      render json: { error: "not_authenticated" }, status: :unauthorized
      return
    end

    ensure_valid_access_token!(token)

    resp = Faraday.get(GOOGLE_SITES_ENDPOINT) do |req|
      req.headers["Authorization"] = "Bearer #{token.access_token}"
      req.headers["Accept"] = "application/json"
    end

    if resp.status == 401 && token.refresh_token.present?
      # Access token likely expired; try refresh once then retry the API call
      refreshed = refresh_token!(token)
      if refreshed
        resp = Faraday.get(GOOGLE_SITES_ENDPOINT) do |req|
          req.headers["Authorization"] = "Bearer #{token.access_token}"
          req.headers["Accept"] = "application/json"
        end
      end
    end

    unless resp.success?
      Rails.logger.error("GSC sites.list failed: status=#{resp.status} body=#{resp.body}")
      render json: { error: "gsc_request_failed", status: resp.status }, status: :bad_gateway
      return
    end

    body = JSON.parse(resp.body)
    # Response shape: { "siteEntry": [ { "siteUrl": "...", "permissionLevel": "siteOwner" }, ... ] }
    entries = Array(body["siteEntry"]).map do |e|
      { siteUrl: e["siteUrl"], permissionLevel: e["permissionLevel"] }
    end

    render json: { sites: entries }
  end

  private

  def ensure_valid_access_token!(token)
    return if token.expires_at.blank? || token.expires_at.future?
    refresh_token!(token)
  end

  def refresh_token!(token)
    return false if token.refresh_token.blank?
    cid = ENV["GOOGLE_OAUTH_CLIENT_ID"]
    csec = ENV["GOOGLE_OAUTH_CLIENT_SECRET"]
    if cid.blank? || csec.blank?
      Rails.logger.error("Cannot refresh token: missing GOOGLE_OAUTH_CLIENT_ID/SECRET")
      return false
    end
    resp = Faraday.post(TOKEN_ENDPOINT) do |req|
      req.headers["Content-Type"] = "application/x-www-form-urlencoded"
      req.body = URI.encode_www_form(
        client_id: cid,
        client_secret: csec,
        grant_type: "refresh_token",
        refresh_token: token.refresh_token
      )
    end
    return false unless resp.success?
    json = JSON.parse(resp.body)
    token.access_token = json["access_token"] if json["access_token"].present?
    if json["expires_in"].to_i.positive?
      token.expires_at = Time.current + json["expires_in"].to_i.seconds
    end
    token.save!
    true
  rescue => e
    Rails.logger.error("Token refresh failed: #{e.class}: #{e.message}")
    false
  end
end


