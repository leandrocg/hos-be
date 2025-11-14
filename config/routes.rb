Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Defines the root path route ("/")
  # root "posts#index"

  # Simple health endpoint
  get "healthz", to: "health#index"

  # OAuth callback + status
  namespace :oauth do
    post "google/start", to: "google#start"
    get "google/callback", to: "google#callback"
    get "google/status", to: "google#status"
  end

  # GSC API proxy
  get "gsc/sites", to: "gsc#sites"
end
