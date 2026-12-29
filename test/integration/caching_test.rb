require "test_helper"

class CachingTest < ActionDispatch::IntegrationTest
  # The test environment turns these off.
  setup do
    @forgery_protection, @perform_caching, @cache_store =
      ActionController::Base.allow_forgery_protection, ActionController::Base.perform_caching, ActionController::Base.cache_store
    ActionController::Base.allow_forgery_protection = true
    ActionController::Base.perform_caching = true
    ActionController::Base.cache_store = :memory_store
  end

  teardown do
    ActionController::Base.allow_forgery_protection = @forgery_protection
    ActionController::Base.perform_caching = @perform_caching
    ActionController::Base.cache_store = @cache_store
  end

  test 'caches keep a page and its Turbo Frame apart' do
    %w[/ruby-dev /ruby-dev/234].each do |path|
      [{}, { 'Turbo-Frame' => 'message_content' }].each do |headers|
        get path, headers: headers
        assert_response :success
        assert_includes response.headers['Vary'].split(', '), 'Turbo-Frame'

        get path, headers: headers.merge('If-None-Match' => response.headers['ETag'])
        assert_response :not_modified
        assert_includes response.headers['Vary'].split(', '), 'Turbo-Frame'
      end
    end
  end

  test 'cached pages set no cookies' do
    %w[/ruby-dev /ruby-dev/234].each do |path|
      get path
      assert_response :success
      assert_includes response.headers['Cache-Control'], 'public'
      assert_nil response.headers['Set-Cookie']
    end
  end
end
