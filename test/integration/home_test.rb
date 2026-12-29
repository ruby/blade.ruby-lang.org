require "test_helper"

class HomeTest < ActionDispatch::IntegrationTest
  test 'the home page needs no other files' do
    get '/'

    assert_response :success
    assert_select 'dt', text: 'ruby-core'
    assert_select 'dd', text: 'For Ruby developers, EN'
    assert_select 'a, form, script, img, link', count: 0
    assert_nil response.headers['Set-Cookie']
  end

  test 'the home page is HTML for every client' do
    ['*/*', 'text/plain', 'application/json'].each do |accept|
      get '/', headers: { 'Accept' => accept }
      assert_response :success
      assert_equal 'text/html', response.media_type
    end
  end

  test 'the home page can be cached' do
    get '/'
    assert_equal 'max-age=86400, public', response.headers['Cache-Control']

    get '/', headers: { 'If-None-Match' => response.headers['ETag'] }
    assert_response :not_modified
  end
end
