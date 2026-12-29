require "test_helper"

class MessagesIntegrationTest < ActionDispatch::IntegrationTest
  test 'showing a message in a Turbo Frame' do
    message = messages(:message2)

    get "/#{message.list.name}/#{message.list_seq}", headers: { 'Turbo-Frame' => 'message_content' }

    assert_response :success
    assert_select 'turbo-frame#message_content', text: /#{Regexp.escape(message.body.strip)}/
  end
end
