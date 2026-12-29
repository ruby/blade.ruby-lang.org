require "test_helper"

class RoutesTest < ActionDispatch::IntegrationTest
  test 'health check' do
    get '/up'
    assert_response :success
  end

  test 'searching all lists' do
    message = messages(:message1)

    get '/messages/search_all'
    assert_response :success

    get '/messages/search_all', params: { q: message.body }
    assert_response :success
    assert_select "a[href='/#{message.list.name}/#{message.list_seq}']"
  end

  test 'unknown list' do
    get '/ruby-unknown'
    assert_response :not_found

    get '/ruby-unknown/1'
    assert_response :not_found
  end
end
