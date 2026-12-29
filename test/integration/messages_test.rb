require "test_helper"

class MessagesIntegrationTest < ActionDispatch::IntegrationTest
  test 'showing a message in a Turbo Frame' do
    message = messages(:message2)

    get "/#{message.list.name}/#{message.list_seq}", headers: { 'Turbo-Frame' => 'message_content' }

    assert_response :success
    assert_select 'turbo-frame#message_content', text: /#{Regexp.escape(message.body.strip)}/
  end

  test 'shows text attachments in old encodings' do
    message = messages(:message1)
    message.update! body: '日本語の本文'
    texts = {
      'EUC-JP' => '日本語の添付', 'Shift_JIS' => '日本語の添付', 'ISO-2022-JP' => '日本語の添付',
      'UTF-8' => 'é and 日本語', 'Windows-1252' => 'clean.gsub!(’, "")'
    }
    texts.each do |encoding, text|
      message.attachments.attach io: StringIO.new(text.encode(encoding).b), filename: "#{encoding}.txt", content_type: 'text/plain'
    end

    get "/#{message.list.name}/#{message.list_seq}"

    assert_response :success
    assert_equal texts.values, css_select('pre').map(&:text).last(texts.size)
  end
end
