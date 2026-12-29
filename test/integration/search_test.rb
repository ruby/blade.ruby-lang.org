require "test_helper"

class SearchTest < ActionDispatch::IntegrationTest
  def create_message(list_seq, body, list_id: 3, published_at: '2020-01-01', **attributes)
    Message.create!(list_id:, list_seq:, body:, subject: "Mail#{list_seq}", from: 'From', published_at:, yyyymm: 202001, **attributes)
  end

  def found(q, path = '/messages/search_all', **params)
    get path, params: { q:, **params }
    assert_response :success
    css_select("main a[href^='/ruby-']").map { it['href'] }.uniq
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

  test 'searches threads in a list' do
    root = create_message(1, 'ractor')
    create_message 2, 'a reply', parent_id: root.id
    create_message 3, 'something else'
    create_message 4, 'ractor', list_id: 4
    create_message 5, 'ractor', published_at: '2020-01-02'

    assert_equal %w[/ruby-core/5 /ruby-core/1 /ruby-core/2], found('ractor', '/ruby-core').grep_v(/yyyymm|\A\/ruby-[a-z]+\z/)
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
