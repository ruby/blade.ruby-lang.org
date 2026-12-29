require 'kconv'

class Message < ApplicationRecord
  # Not really sure we will utlize this configuration,
  # but I don't want to make this column.
  # https://blade.ruby-lang.org/ruby-talk/1 is JST.
  # https://blade.ruby-lang.org/ruby-talk/410000 is not.
  self.skip_time_zone_conversion_for_attributes = [:published_at]

  has_many_attached :attachments

  attr_accessor :children

  # Messages whose body contains all the terms, ignoring case.
  scope :containing, ->(terms) {
    terms.inject(all) { |messages, term| messages.where(arel_table[:body].matches("%#{sanitize_sql_like(term)}%")) }
  }

  # The given messages, and all the replies below them.
  scope :with_replies, ->(messages) {
    with_recursive(messages_and_replies: [messages, Message.joins('inner join messages_and_replies on messages.parent_id = messages_and_replies.id')])
      .joins('inner join messages_and_replies on messages_and_replies.id = messages.id')
  }

  class << self
    def from_string(str)
      # There are a few hacks to import messages from blade.ruby-lang.org's
      # S3 bucket.

      # Need to call String#b. There are messages that have headers in non-UTF8,
      # but the body is in UTF-8, such as ruby-list:2882.
      headers_str, body = str.b.split(/\n\n/, 2)

      # ruby-list:2840 doesn't have a proper From header.
      headers_str = Kconv.toutf8(headers_str).gsub(/\r\n/, '')

      headers = headers_str.split(/\n/).map { |line|
        line.split(/:\s+/, 2)
      }.to_h

      published_at = DateTime.strptime(headers['Date'], '%Y-%m-%dT%H:%M:%S%:z')

      self.new(
        body: Kconv.toutf8(body),
        subject: headers['Subject'],
        from: headers['From'],
        published_at: published_at,
      )
    end
  end

  def list
    @list ||= List.find(list_id)
  end

  def to_param
    #NOTE: This value isn't unique system-wide. Ideally, this should return a combination of list_name and list_seq
    list_seq
  end

  def count_recursively(count = 0)
    count + 1 + (children&.sum(&:count_recursively) || 0)
  end
end
