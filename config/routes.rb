Rails.application.routes.draw do
  resources :books, only: %i[index show create destroy], param: :serial_number
  resources :readers, only: %i[index create]

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check
end
