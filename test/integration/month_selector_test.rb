require "test_helper"

class MonthSelectorTest < ActionDispatch::IntegrationTest
  test 'years are in order, with the current one marked' do
    [200103, 199805, 200012].each.with_index(1) do |yyyymm, i|
      Message.create!(list_id: 4, list_seq: i, yyyymm:, subject: "Mail#{i}", from: 'From', body: 'Body',
                      published_at: Date.strptime(yyyymm.to_s, '%Y%m'))
    end

    get '/ruby-talk', params: { yyyymm: 200012 }

    assert_equal %w[1998 2000 2001], css_select('[data-year-pager-target=years] a').map(&:text)
    assert_select '[data-year-pager-target=years] a[aria-current]', text: '2000', count: 1
  end
end
