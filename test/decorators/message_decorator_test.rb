# frozen_string_literal: true

require 'test_helper'

class MessageDecoratorTest < ActiveSupport::TestCase
  def decorate(**attributes)
    Message.new(attributes).extend MessageDecorator
  end

  test 'from hides the domains of email addresses' do
    assert_equal 'Alice <alice@...>', decorate(from: 'Alice <alice@mail.example-1.com>').from
    assert_nil decorate(from: nil).from
  end

  test 'published_date' do
    assert_equal '2005/12/15', decorate(published_at: '2005-12-15T19:32:40+09:00').published_date
  end
end
