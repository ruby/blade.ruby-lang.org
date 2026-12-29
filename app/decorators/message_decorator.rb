# frozen_string_literal: true

module MessageDecorator
  def from
    super&.gsub(/@[a-zA-Z.\-]+/, '@...')
  end

  def published_date
    published_at.strftime('%Y/%m/%d')
  end
end
