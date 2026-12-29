require "test_helper"

class TitleTest < ActionDispatch::IntegrationTest
  setup do
    51.times do |i|
      Message.create!(list_id: 4, list_seq: i + 1, subject: "[ruby-talk:#{i + 1}] Mail & <b>more</b>", from: 'From', body: 'Body',
                      published_at: '2006-08-01', yyyymm: 200608)
    end
  end

  test 'the threads have their month in the title' do
    get '/ruby-talk'
    assert_select 'title', text: 'ruby-talk 2006/8'

    get '/ruby-talk', params: { yyyymm: 200608, page: 2 }
    assert_select 'title', text: 'ruby-talk 2006/8, page 2'
  end

  test 'a message has its subject in the title' do
    get '/ruby-talk/1'
    assert_select 'title', text: 'Mail & <b>more</b> - ruby-talk #1'

    get '/ruby-talk/2', headers: { 'Turbo-Frame' => 'message_content' }
    assert_equal 'Mail &amp; &lt;b&gt;more&lt;/b&gt; - ruby-talk #2',
                 response.body[%r{<turbo-stream action="update" targets="title"><template>(.*?)</template>}, 1]
  end

  test 'a message without a subject' do
    Message.where(list_id: 4, list_seq: 1).update_all(subject: nil)
    get '/ruby-talk/1'
    assert_select 'title', text: '(no subject) - ruby-talk #1'
  end

  test 'search results have the query in the title' do
    get '/messages/search_all', params: { q: 'matz' }
    assert_select 'title', text: 'matz - Search All lists'
  end
end
