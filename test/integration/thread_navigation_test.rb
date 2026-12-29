require "test_helper"

class ThreadNavigationTest < ActionDispatch::IntegrationTest
  # Two threads around 2 > (3 > 5, 4)
  setup do
    [nil, nil, 2, 2, 3, nil].each.with_index(1) { |parent_seq, list_seq| create_message list_seq, parent_seq }
    create_message 7, nil, list_id: 3
  end

  def create_message(list_seq, parent_seq, list_id: 4)
    parent = Message.find_by!(list_id:, list_seq: parent_seq) if parent_seq
    Message.create!(list_id:, list_seq:, parent_id: parent&.id, subject: "Mail#{list_seq}", from: 'From', body: 'Body',
                    published_at: '2006-08-01', yyyymm: 200608)
  end

  def links
    css_select('[data-nav]').to_h { [it['data-nav'], it['href']] }
  end

  test 'a message links to the ones next to it, and to the threads next to its own' do
    get '/ruby-talk/3'
    assert_equal({ 'prev-thread' => '/ruby-talk/1', 'next-thread' => '/ruby-talk/6',
                   'prev-message' => '/ruby-talk/2', 'next-message' => '/ruby-talk/4' }, links)

    get '/ruby-talk/1'
    assert_equal({ 'next-thread' => '/ruby-talk/2' }, links)

    get '/ruby-talk/5'
    assert_equal({ 'prev-thread' => '/ruby-talk/1', 'next-thread' => '/ruby-talk/6', 'prev-message' => '/ruby-talk/4' }, links)
  end

  test 'replies are nested under what they reply to' do
    get '/ruby-talk'

    nesting = css_select('.message-item').to_h { [it['href'][/\d+\z/].to_i, it.ancestors('.thread-message').size] }
    assert_equal({ 1 => 1, 2 => 1, 3 => 2, 5 => 3, 4 => 2, 6 => 1 }, nesting)
  end
end
