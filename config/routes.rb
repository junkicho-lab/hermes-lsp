Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # 지식 언어 서버 — LSP 메서드 모양의 localhost API
  post "completion"  => "lsp#completion"
  post "diagnostics" => "lsp#diagnostics"
  get  "references"  => "lsp#references"
  get  "search"      => "lsp#search"
  get  "health"      => "lsp#health"
  match "*path", to: "lsp#preflight", via: :options
end
