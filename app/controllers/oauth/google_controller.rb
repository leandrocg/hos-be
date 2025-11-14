module Oauth
  class GoogleController < ActionController::API
    # POST /oauth/google/start
    # body: { session_id: "..." }
    def start
      session_id = params[:session_id].to_s
      if session_id.blank?
        render json: { error: "missing session_id" }, status: :bad_request
        return
      end

      # If a valid token already exists for this session, short-circuit with a friendly response.
      existing = OauthToken.find_by(session_id: session_id, provider: "google")
      if existing && (existing.expires_at.blank? || existing.expires_at.future?)
        render json: {
          authenticated: true,
          message: "Token already available for this session.",
          expires_at: existing.expires_at&.iso8601
        }
        return
      end

      client_id = ENV["GOOGLE_OAUTH_CLIENT_ID"]
      redirect_uri = ENV["OAUTH_REDIRECT_URI"]
      if client_id.blank? || redirect_uri.blank?
        render json: { error: "server_not_configured" }, status: :internal_server_error
        return
      end

      scope = "https://www.googleapis.com/auth/webmasters.readonly"
      query = URI.encode_www_form(
        client_id: client_id,
        redirect_uri: redirect_uri,
        response_type: "code",
        scope: scope,
        access_type: "offline",
        include_granted_scopes: "true",
        prompt: "consent",
        state: session_id
      )
      auth_url = "https://accounts.google.com/o/oauth2/v2/auth?#{query}"
      render json: { auth_url: auth_url }
    end

    # GET /oauth/google/callback?code=...&state=...
    def callback
      code = params[:code]
      state = params[:state]

      if code.blank? || state.blank?
        render plain: "Missing code or state", status: :bad_request
        return
      end

      session_id = state # For now, treat state as the sessionId. Improve by signing/encoding later.

      token_resp = Faraday.post("https://oauth2.googleapis.com/token") do |req|
        req.headers["Content-Type"] = "application/x-www-form-urlencoded"
        req.body = URI.encode_www_form(
          code: code,
          client_id: ENV["GOOGLE_OAUTH_CLIENT_ID"],
          client_secret: ENV["GOOGLE_OAUTH_CLIENT_SECRET"],
          grant_type: "authorization_code",
          redirect_uri: ENV["OAUTH_REDIRECT_URI"]
          # Optional PKCE support: add code_verifier: <lookup_by_session_id>
        )
      end

      unless token_resp.success?
        Rails.logger.error("Google token exchange failed: status=#{token_resp.status} body=#{token_resp.body}")
        render plain: "Authentication failed", status: :bad_gateway
        return
      end

      json = JSON.parse(token_resp.body)
      expires_at = json["expires_in"].to_i.positive? ? Time.current + json["expires_in"].to_i.seconds : nil

      token = OauthToken.find_or_initialize_by(session_id: session_id, provider: "google")
      token.access_token = json["access_token"]
      token.refresh_token = json["refresh_token"] if json["refresh_token"].present?
      token.expires_at = expires_at
      token.save!

      if ENV["SUCCESS_REDIRECT_URL"].present?
        redirect_to ENV["SUCCESS_REDIRECT_URL"]
      else
        render plain: "Authenticated. You can return to the app."
      end
    end

    # GET /oauth/google/status?session_id=...
    def status
      sid = params[:session_id]
      if sid.blank?
        render json: { authenticated: false, error: "missing session_id" }, status: :bad_request
        return
      end
      token = OauthToken.find_by(session_id: sid, provider: "google")
      if token.present?
        render json: { authenticated: true, expires_at: token.expires_at&.iso8601 }
      else
        render json: { authenticated: false }
      end
    end
  end
end


