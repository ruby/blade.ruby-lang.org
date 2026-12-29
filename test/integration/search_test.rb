require "test_helper"

class SearchTest < ActionDispatch::IntegrationTest
  def create_message(list_seq, body, list_id: 3, published_at: '2020-01-01', **attributes)
    Message.create!(list_id:, list_seq:, body:, subject: "Mail#{list_seq}", from: 'From', published_at:, yyyymm: 202001, **attributes)
  end

  def found(q, path = '/messages/search_all', **params)
    get path, params: { q:, **params }
    assert_response :success
    css_select("main h3 a[href^='/ruby-'], main #threads .message-item").map { it['href'] }.uniq
  end

  def assert_searches(label, *lists)
    assert_select 'header summary', text: /#{label}/
    checked = css_select('header details input[checked]')
    assert_equal lists.presence || [label], checked.pluck('name')
  end

  test 'offers to search the list being read, or all of them' do
    create_message 1, 'Body'

    get '/ruby-core'
    assert_searches 'ruby-core'
    assert_select 'h1', text: 'ruby-core'
    assert_select 'header nav [aria-current]', text: /ruby-core/

    get '/messages/search_all'
    assert_searches 'All lists', *List.all.map(&:name)

    get '/messages/search_all', params: { q: 'ractor', 'ruby-list' => '0', 'ruby-dev' => '0' }
    assert_searches '2 lists', 'ruby-core', 'ruby-talk'
  end

  test 'asks for a list when none is selected' do
    create_message 1, 'ractor'

    assert_empty found('ractor', **List.all.to_h { [it.name, '0'] })
    assert_select 'main', text: /at least one list/
  end

  test 'finds the exact text, ignoring case' do
    create_message 1, 'Call Object_ID on it'
    create_message 2, 'Call objectXid on it'
    create_message 3, 'object and identity'

    assert_equal ['/ruby-core/1'], found('object_id')
  end

  test 'finds Japanese words inside sentences' do
    create_message 1, '長い文字列を連結する'
    create_message 2, '長い文字の列を連結する'

    assert_equal ['/ruby-core/1'], found('文字列')
  end

  test 'requires every word, and keeps quoted phrases together' do
    create_message 1, 'frozen string literal'
    create_message 2, 'a literal that is frozen'
    create_message 3, 'frozen food'

    assert_equal %w[/ruby-core/1 /ruby-core/2], found('frozen literal').sort
    assert_equal %w[/ruby-core/1 /ruby-core/2], found('frozen　literal').sort
    assert_equal ['/ruby-core/1'], found('"string literal"')
  end

  test 'shows the newest messages first' do
    create_message 1, 'ractor', published_at: '2021-01-01'
    create_message 2, 'ractor', published_at: '2023-01-01'
    create_message 3, 'ractor', published_at: '2022-01-01'

    assert_equal %w[/ruby-core/2 /ruby-core/3 /ruby-core/1], found('ractor')
  end

  test 'searches the selected lists' do
    create_message 1, 'ractor'
    create_message 1, 'ractor', list_id: 4

    assert_equal ['/ruby-talk/1'], found('ractor', 'ruby-core' => '0')
  end

  test 'searches one list, including replies' do
    root = create_message(1, 'a question')
    create_message 2, 'ractor', parent_id: root.id
    create_message 3, 'ractor', published_at: '2020-01-02'
    create_message 4, 'ractor', list_id: 4

    assert_equal %w[/ruby-core/3 /ruby-core/2], found('ractor', '/ruby-core')
    assert_select 'title', text: 'ractor - Search ruby-core'
    assert_searches 'ruby-core'
    assert_select 'h1', text: 'Mailing lists'
    assert_select 'header nav [aria-current]', count: 0
  end

  test 'shows the text around the matches' do
    create_message 1, "#{'before ' * 50}\nuse <b>Ractor</b>.new\n#{'after ' * 50}and ractor again"

    found('ractor new')
    assert_select 'main mark', text: 'Ractor'
    assert_select 'main mark', text: 'ractor'
    assert_select 'main', text: %r{before before use <b>Ractor</b>\.new after (after )+… after (after )+and ractor again}
  end

  test 'joins excerpts next to each other' do
    create_message 1, "a ractor #{'word ' * 10}and another ractor"

    found('ractor')
    assert_select 'main', text: /a ractor (word ){10}and another ractor/
  end

  test 'shows every term in the excerpts' do
    create_message 1, "#{'ractor and more ' * 20}then frozen"
    create_message 2, 'rubygems, foo  bar'

    found('ractor frozen')
    assert_select 'main mark', text: 'frozen'

    found('ruby rubygems "foo  bar"')
    assert_equal ['rubygems', 'foo bar'], css_select('main mark').map(&:text)
  end

  test 'a page number that is too large is not found' do
    get '/ruby-core', params: { q: 'ractor', page: 10**20 }
    assert_response :not_found
  end

  test 'pages through the results' do
    51.times { |i| create_message i + 1, 'ractor', published_at: Date.new(2020, 1, 1) + i }

    ['/messages/search_all', '/ruby-core'].each do |path|
      assert_equal (2..51).map { "/ruby-core/#{it}" }.reverse, found('ractor', path, 'ruby-talk' => '0')
      assert_select 'main a[rel=prev]', count: 0

      get css_select('main a[rel=next]').first['href']
      assert_select "main h3 a[href='/ruby-core/1']"
      assert_select 'main h3', count: 1
      assert_select 'main a[rel=next]', count: 0
      assert_select 'main a[rel=prev]', count: 1
    end
  end

  test 'asks for a word that the index can look up' do
    create_message 1, '例外 GC C++ to_s'

    %w[例外 GC C++ to_s].each do |q|
      ['/messages/search_all', '/ruby-core'].each do |path|
        assert_empty found(q, path)
        assert_select 'main', text: /at least 3 letters or digits/
      end
    end
  end

  test 'gives up on slow searches' do
    create_message 1, 'x' * 20_000_000
    MessagesController.search_timeout = 0.001.seconds

    ['/messages/search_all', '/ruby-core'].each do |path|
      assert_empty found('ractor', path)
      assert_select 'main', text: /took too long/
    end
  ensure
    MessagesController.search_timeout = 5.seconds
  end

  test 'an empty search shows the list' do
    create_message 1, 'ractor'

    assert_equal ['/ruby-core/1'], found('', '/ruby-core')
    assert_empty found('')
  end
end
