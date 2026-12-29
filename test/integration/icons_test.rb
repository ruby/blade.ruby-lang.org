require "test_helper"

class IconsTest < ActionDispatch::IntegrationTest
  test 'every icon is in icons.svg' do
    message = messages(:message2)
    %w[image/png text/plain application/pdf application/zip application/octet-stream].each do |content_type|
      message.attachments.attach io: StringIO.new('data'), filename: 'file', content_type:, identify: false
    end
    Message.create!(list_id: 2, list_seq: 235, parent_id: message.id, subject: 'Re: Mail2', from: 'From3', body: 'Body3',
                    published_at: message.published_at, yyyymm: message.yyyymm)

    hrefs = ['/ruby-dev', '/ruby-dev/234', '/messages/search_all?q=nothing'].flat_map do |path|
      get path
      css_select('svg use').pluck('href')
    end
    paths, names = hrefs.map { it.split('#') }.transpose.map(&:uniq)

    get paths.sole
    assert_response :success
    assert_equal css_select('symbol').pluck('id').sort, names.sort
  end
end
