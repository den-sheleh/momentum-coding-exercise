Rails.application.routes.draw do
  resources :books, only: %i[index show create destroy], param: :serial_number do
    resource :borrowing, only: %i[create destroy]
  end
  resources :readers, only: %i[index show create], param: :card_number

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check
end
