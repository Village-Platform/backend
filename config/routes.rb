Rails.application.routes.draw do
  # Health check for load balancers and uptime monitors.
  get "up" => "rails/health#show", as: :rails_health_check

  # PWA for the admin dashboard (app/views/pwa/). Both files are scoped to /admin.
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Opening the bare domain goes to the admin dashboard.
  root to: redirect("/admin")

  # Files of the "database" Active Storage service (signed URLs that expire).
  get "files/:encoded_key/*filename", to: "stored_files#show", as: :stored_file, format: false

  # Called by the k8s CronJob (protected by CRON_SECRET).
  get "internal/cron/listing_expiry", to: "internal/cron#listing_expiry"

  # Public account-deletion page (the URL declared in Google Play's Data safety form).
  get  "account/delete", to: "account_deletions#new", as: :account_deletion
  post "account/delete", to: "account_deletions#create"

  # Admin dashboard (server-rendered, Arabic RTL) — super admins; admins read-only plus reviews.
  namespace :admin do
    get    "login",  to: "sessions#new",     as: :login
    post   "login",  to: "sessions#create"
    delete "logout", to: "sessions#destroy", as: :logout
    # Two-factor sign-in: the code step after the password, and setting up the authenticator app.
    resource :second_factor, only: %i[ new create ]
    resource :authenticator, only: %i[ new create ]

    root "dashboard#show"

    # Database and dev tools for super admins. Same check as Admin::BaseController (AdminSession):
    # an expired, revoked or half-finished (no second factor yet) session gets a 404 here.
    constraints ->(request) { AdminSession.find_admin(request.session)&.super_admin? } do
      mount PgHero::Engine, at: "pghero"
      # rails_devtools is in the :development group only; the constant is missing elsewhere.
      mount RailsDevtools::Engine => "/devtools" if Rails.env.development?
      mount SolidQueueDashboard::Engine, at: "/jobs"
    end

    patch "theme", to: "theme#update", as: :theme
    resource :push_device, only: :create # this browser's web push token (admin_push.js)
    get "search", to: "search#index", as: :search
    resources :reviews, only: :index

    resources :firms do
      collection do
        patch :bulk_approve
        delete :bulk_destroy
        patch :bulk_restore
      end
      member do
        patch :toggle_verified
        patch :approve
        patch :reject
        patch :suspend
        patch :restore
        delete :destroy_fully
      end
    end
    resources :firm_owner_roles, only: %i[ index create ] # single-firm owners become firm admins (Users::PromoteSingleFirmOwners)
    resources :firm_phones, only: %i[ index create ] # rewrite old firm phones (Firms::NormalizePhones)
    resources :categories do
      collection do
        patch :bulk_activate
        patch :bulk_deactivate
        delete :bulk_destroy
      end
      member do
        patch :toggle
      end
    end
    resources :home_banners, except: :show do
      delete :bulk_destroy, on: :collection
    end
    resources :firm_advertisements, except: :show do
      delete :bulk_destroy, on: :collection
    end
    resources :listings, only: %i[index show edit update destroy] do
      collection do
        patch :bulk_approve
        delete :bulk_destroy
        patch :bulk_restore
      end
      member do
        patch :approve
        patch :reject
        patch :inspection
        patch :republish
        patch :expire
        patch :mark_closed
        patch :restore
      end
    end
    resources :wanted_requests, only: %i[index show edit update destroy] do
      collection do
        patch :bulk_approve
        delete :bulk_destroy
      end
      member do
        patch :approve
        patch :reject
        patch :republish
        patch :mark_closed
      end
    end
    resources :listing_categories do
      collection do
        patch :bulk_activate
        patch :bulk_deactivate
        delete :bulk_destroy
      end
      member do
        patch :toggle
      end
    end
    resources :listing_reports, only: %i[index destroy] do
      delete :bulk_destroy, on: :collection
    end
    resources :saved_searches, only: :index
    resources :articles do
      collection do
        patch :bulk_approve
        delete :bulk_destroy
        patch :bulk_restore
      end
      member do
        patch :approve
        patch :reject
        patch :restore
        delete :destroy_fully
      end
    end
    resources :users do
      collection do
        delete :bulk_destroy
        patch :bulk_restore
      end
      member do
        patch :toggle_verified
        patch :restore
        delete :destroy_fully
      end
      resources :firms, only: %i[ create destroy ], controller: "user_firms" do
        patch :transfer, on: :collection
      end
    end
    resource :app_settings, only: %i[ show update ]
    resource :market_settings, only: %i[ show update ] # MarketSettings
    resources :feature_flags, except: :show do
      collection do
        patch :bulk_enable
        patch :bulk_disable
        delete :bulk_destroy
      end
      patch :toggle, on: :member
    end
    resources :emergency_numbers, except: :show do
      delete :bulk_destroy, on: :collection
    end
    resources :notifications, only: %i[ index show new create destroy ] do
      delete :bulk_destroy, on: :collection
    end
    resources :notification_campaigns, only: %i[ index show new create ] do
      patch :bulk_cancel, on: :collection
      patch :cancel, on: :member
    end
    resources :topics do
      delete :bulk_destroy, on: :collection
      resources :members, only: %i[ create destroy ], controller: "topic_members" do
        collection do
          post :bulk_create
          delete :bulk_destroy
        end
      end
    end
    resources :devices do
      delete :bulk_destroy, on: :collection
    end
  end

  namespace :api do
    namespace :v1 do
      # Comments on any Commentable model (CommentsController::PARENTS).
      concern :commentable do
        resources :comments, only: %i[index create update destroy]
      end
      # Save to favorites, for any Favoritable model (FavoritesController::PARENTS).
      concern :favoritable do
        resource :favorite, only: %i[create destroy]
      end
      # React (like / love / pray), for any Reactable model (ReactionsController::PARENTS).
      concern :reactable do
        resource :reaction, only: %i[update destroy]
      end

      post "auth/register", to: "auth#register"
      post "auth/login",    to: "auth#login"
      post "auth/guest",    to: "auth#guest"
      post "dorfsys/token", to: "dorfsys_tokens#create"
      post "dorfsys/events", to: "dorfsys_events#create"

      get "home", to: "home#show"

      resource :me, only: %i[show update destroy], controller: "me" do
        get :summary, to: "my_summary#show"
        resource :avatar, only: %i[update destroy] # PUT /me/avatar (multipart "avatar"), DELETE
        resources :listings, only: %i[index update destroy], controller: "my_listings" do
          member do
            post :sold
            post :renew
            post :rented
            post :available
          end
        end
        resources :wanted_requests, only: :index, controller: "my_wanted_requests" do
          post :close, on: :member
        end
        resources :saved_searches, only: %i[index create update destroy] do
          post :open, on: :member
        end
        resources :favorites, only: :index, controller: "my_favorites" # listings (the first kind; kept as is)
        get "favorites/firms", to: "my_favorites#firms"
        get "favorites/articles", to: "my_favorites#articles"
      end

      resources :listing_categories, only: :index do
        get :attributes, on: :member
      end
      resources :listings, only: %i[index show create], concerns: :favoritable do
        resource :report, only: :create, controller: "listing_reports"
      end
      # طلبات الشراء والإيجار: what residents are looking for. contact = "عندي اللي بيدوّر عليه".
      resources :wanted_requests, only: %i[index show create] do
        get :contact, on: :member
      end
      # Public profiles (UsersController#show); 404 for users with nothing public.
      resources :users, only: :show

      resources :categories do
        get :icon, on: :member
        resources :firms, only: :index
      end
      # approve / reject: admins and super admins review submissions (Firms::Review, Articles::Review).
      resources :firms, concerns: :favoritable do
        member do
          patch :approve
          patch :reject
        end
        resources :attachments, only: %i[create destroy], controller: "firm_attachments"
      end
      resources :articles, concerns: %i[ commentable favoritable reactable ] do
        member do
          patch :approve
          patch :reject
        end
        resources :attachments, only: %i[create destroy], controller: "article_attachments"
      end

      resources :home_banners, only: :index
      resources :emergency_numbers, only: :index
      get "firm_ads", to: "firm_ads#index"

      get "app_config", to: "app_config#show"
      resources :notifications, only: :index do
        patch :read, on: :member
        patch :read_all, on: :collection
      end
      resources :devices, only: :update, param: :installation_id do
        post :detach, on: :member
        resources :topics, only: %i[ update destroy ], param: :key, controller: "device_topics"
      end
      resources :topics, only: :index

      namespace :admin do
        resources :listings, only: %i[index show destroy] do
          member do
            patch :approve
            patch :reject
            patch :inspection
          end
        end
        resources :wanted_requests, only: %i[index show] do
          member do
            patch :approve
            patch :reject
          end
        end
        resources :users, only: %i[index update]
      end
    end
  end
end
