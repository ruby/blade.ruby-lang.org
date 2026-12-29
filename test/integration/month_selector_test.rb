require "test_helper"

class MonthSelectorTest < ActionDispatch::IntegrationTest
  def create_messages(list_id, *yyyymms)
    yyyymms.each.with_index(1) do |yyyymm, i|
      Message.create!(list_id:, list_seq: i, yyyymm:, subject: "Mail#{i}", from: 'From', body: 'Body',
                      published_at: Date.strptime(yyyymm.to_s, '%Y%m'))
    end
  end

  test 'years are in order, with the current one marked' do
    create_messages 4, 200103, 199805, 200012

    get '/ruby-talk', params: { yyyymm: 200012 }

    assert_equal %w[1998 2000 2001], css_select('[data-year-pager-target=years] a').map(&:text)
    assert_select '[data-year-pager-target=years] a[aria-current]', text: '2000', count: 1

    get '/ruby-talk/3'
    assert_select '#yyyymm_selector a[aria-current]', text: '2000', count: 1

    get '/ruby-talk', params: { yyyymm: 200103 }, headers: { 'Turbo-Frame' => 'threads' }

    selector = Nokogiri::HTML4.fragment(css_select('#threads turbo-stream[target=yyyymm_selector]').to_s)
    assert_equal %w[2001 3], selector.css('a[class*=bg-red]').map(&:text)
  end

  test 'an empty month is the newest one' do
    create_messages 4, 199901, 200012

    get '/ruby-talk?yyyymm='
    assert_select '#yyyymm_selector [aria-current]', text: '2000'
  end

  test 'switching lists keeps the month, or goes to the closest one' do
    create_messages 3, 200012, 200103
    create_messages 4, 199901, 200012, 200110

    get '/ruby-core', params: { yyyymm: 200012 }
    get css_select("#list_menu a[href^='/ruby-talk']").first['href']
    assert_response :success
    assert_select '#yyyymm_selector [aria-current]', text: '2000'

    get '/ruby-core', params: { yyyymm: 200103 }
    get css_select("#list_menu a[href^='/ruby-talk']").first['href']
    assert_redirected_to '/ruby-talk?yyyymm=200012'
  end
end
