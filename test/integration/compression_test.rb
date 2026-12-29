require "test_helper"

class CompressionTest < ActionDispatch::IntegrationTest
  test 'pages are compressed for clients that accept gzip' do
    get '/ruby-dev/234', headers: { 'Accept-Encoding' => 'gzip' }

    assert_response :success
    assert_equal 'gzip', response.headers['Content-Encoding']
    assert_includes response.headers['Vary'], 'Accept-Encoding'
    assert_includes response.headers['Vary'], 'Turbo-Frame'
    assert_includes ActiveSupport::Gzip.decompress(response.body), messages(:message2).body

    get '/ruby-dev/234', headers: { 'Accept-Encoding' => 'gzip', 'If-None-Match' => response.headers['ETag'] }
    assert_response :not_modified
  end

  test 'pages are not compressed for other clients' do
    get '/ruby-dev/234'

    assert_nil response.headers['Content-Encoding']
    assert_includes response.body, messages(:message2).body
  end
end
