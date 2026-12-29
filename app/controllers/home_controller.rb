class HomeController < ApplicationController
  # GET /
  def index
    expires_in 1.day, public: true
    render formats: :html, layout: false
  end
end
