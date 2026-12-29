class ApplicationController < ActionController::Base
  # Cached pages would otherwise keep the old layout, and refer to assets that are gone, after a release
  stale_when_importmap_changes
  etag do
    [ActionView::Digestor.digest(name: 'layouts/application', format: nil, finder: lookup_context), helpers.stylesheet_path('tailwind'), helpers.image_path('icons.svg')]
  end
end
