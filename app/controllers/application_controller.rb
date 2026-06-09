class ApplicationController < ActionController::API
  before_action :set_cors_headers

  # 옵시디언 플러그인(fetch) 대비 — localhost 전용 API라 전체 허용
  def set_cors_headers
    headers["Access-Control-Allow-Origin"]  = "*"
    headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
    headers["Access-Control-Allow-Headers"] = "Content-Type"
  end

  def preflight
    head :no_content
  end
end
