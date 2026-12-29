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
        assert_includes response.headers['Vary'].split(/,\s*/), 'Turbo-Frame'

        get path, headers: headers.merge('If-None-Match' => response.headers['ETag'])
        assert_response :not_modified
        assert_includes response.headers['Vary'].split(/,\s*/), 'Turbo-Frame'
      end
    end
  end

  test 'cached pages are stale when their templates change' do
    view_paths = ActionController::Base.view_paths

    %w[layouts/application messages/index shared/_search_form].each do |template|
      %w[/ruby-dev /ruby-dev/234].each do |path|
        get path
        etag = response.headers['ETag']

        Dir.mktmpdir do |dir|
          FileUtils.mkdir_p "#{dir}/#{File.dirname(template)}"
          File.write "#{dir}/#{template}.html.erb", 'changed'
          [ActionController::Base, ApplicationController, MessagesController].each { it.prepend_view_path dir }
          ActionView::LookupContext::DetailsKey.clear

          get path, headers: { 'If-None-Match' => etag }
          assert_response :success, "#{path} with another #{template}"
        ensure
          [ActionController::Base, ApplicationController, MessagesController].each { it.view_paths = view_paths }
          ActionView::LookupContext::DetailsKey.clear
        end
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

  test 'a new reply updates its thread in the list' do
    root = messages(:message2)
    get '/ruby-dev'
    assert_select '.message-item', text: /1 message\b/
    assert_select '[data-thread-target=icon]', count: 0

    Message.create!(list_id: root.list_id, list_seq: 235, parent_id: root.id, subject: 'Re: Mail2', from: 'From3',
                    body: 'Body3', published_at: root.published_at, yyyymm: root.yyyymm)
    get '/ruby-dev'
    assert_select '.message-item', text: /2 messages/
    assert_select '[data-thread-target=icon]', count: 1
  end

  test 'a month imported after the months were cached is shown' do
    Rails.cache, cache = ActiveSupport::Cache::MemoryStore.new, Rails.cache
    get '/ruby-dev'
    Message.create!(list_id: 2, list_seq: 235, subject: 'Mail3', from: 'From3', body: 'Body3', published_at: '1997-08-01', yyyymm: 199708)

    get '/ruby-dev', params: { yyyymm: 199708 }
    assert_response :success
    assert_select '.message-item', text: /Mail3/

    get '/ruby-dev', params: { yyyymm: 199709 }
    assert_redirected_to '/ruby-dev?yyyymm=199707'

    travel 2.hours
    get '/ruby-dev', params: { yyyymm: 199708 }
    assert_select '#yyyymm_selector a', text: '8'
  ensure
    Rails.cache = cache
  end
end
