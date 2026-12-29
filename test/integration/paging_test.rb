require "test_helper"

class PagingTest < ActionDispatch::IntegrationTest
  setup do
    # 120 threads in August 2006, and a reply to the 60th sent in September
    @threads = (1..120).map { |i| create_message(i, 200608) }
    @reply = create_message(121, 200609, parent_id: @threads[59].id)
    create_message 122, 200609
  end

  def create_message(list_seq, yyyymm, **attributes)
    Message.create!(list_id: 4, list_seq:, yyyymm:, subject: "Mail#{list_seq}", from: 'From', body: 'Body',
                    published_at: Date.strptime(yyyymm.to_s, '%Y%m'), **attributes)
  end

  def sidebar
    css_select('turbo-frame#threads .message-item').map { it['href'].split('/').last.to_i }
  end

  # Loads the threads next to a message, like Turbo does.
  def load_threads
    get css_select('turbo-frame#threads').first['src'], headers: { 'Turbo-Frame' => 'threads' }
    assert_response :success
  end

  test 'a month shows 50 threads per page' do
    get '/ruby-talk', params: { yyyymm: 200608 }
    assert_equal (1..50).to_a, sidebar
    assert_select 'nav', text: %r{Page 1 of 3}
    assert_select 'nav a[rel=prev]', count: 0

    get css_select('nav a[rel=next]').first['href']
    assert_equal [*51..60, 121, *61..100], sidebar

    get css_select('nav a[rel=next]').first['href']
    assert_equal (101..120).to_a, sidebar
    assert_select 'nav a[rel=next]', count: 0
  end

  test 'the threads have the page to themselves until a message is open' do
    get '/ruby-talk', params: { yyyymm: 200608 }
    assert_select 'turbo-frame#message_content', count: 0
    assert_select 'turbo-frame#threads[target=_top]'
    assert_select 'nav a[rel=next][data-turbo-frame=_top]'

    get '/ruby-talk/1'
    assert_select 'turbo-frame#message_content', count: 1
    assert_select 'turbo-frame#threads[target=message_content]'

    load_threads
    assert_select 'nav a[rel=next][data-turbo-frame=threads]'
  end

  test 'a message opens the page with its thread' do
    { 1 => 1, 50 => 1, 51 => 2, 100 => 2, 101 => 3 }.each do |list_seq, page|
      get "/ruby-talk/#{list_seq}"
      load_threads
      assert_select 'nav', text: /Page #{page} of 3/
      assert_includes sidebar, list_seq
    end
  end

  test 'a reply from a later month opens the page where its thread started' do
    get "/ruby-talk/#{@reply.list_seq}"
    load_threads
    assert_select 'nav', text: %r{Page 2 of 3}
    assert_includes sidebar, @reply.list_seq
  end

  test 'a message page links to its threads instead of having them' do
    get '/ruby-talk/101'
    assert_empty sidebar
    assert_select 'head meta[name=turbo-cache-control][content=no-cache]'
    assert_select "#threads a[href='/ruby-talk?page=3&yyyymm=200608'][data-turbo-frame=_top]", text: 'Threads in 2006/8'
    # Narrow screens only show the thread of the message, which links to the others
    assert_select "#message_content a[href='/ruby-talk?page=3&yyyymm=200608'][data-turbo-frame=_top]", text: '‹ Threads in 2006/8'
  end

  test 'a message in a Turbo Frame tells where its thread is' do
    get '/ruby-talk/101', headers: { 'Turbo-Frame' => 'message_content' }
    assert_select "[data-threads-url='/ruby-talk?page=3&yyyymm=200608']"
  end

  test 'a page past the end shows the last page' do
    [4, 999_999_999_999_999_999].each do |page|
      get '/ruby-talk', params: { yyyymm: 200608, page: }
      assert_response :success
      assert_equal (101..120).to_a, sidebar
    end
  end

  test 'a month with one page has no pager' do
    get '/ruby-talk', params: { yyyymm: 200609 }
    assert_equal [122], sidebar
    assert_select 'main nav', count: 0
  end
end
