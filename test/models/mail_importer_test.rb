require "test_helper"

class MailImporterTest < ActiveSupport::TestCase
  setup do
    @importer = MailImporter.new(List.find_by_name('ruby-core'))
  end

  def mail(body = "Hello\n", **headers)
    headers = { subject: 'Hi', from: 'alice@example.com', date: 'Thu, 15 Dec 2005 19:32:40 +0900' }.merge(headers)
    "#{headers.map { |name, value| "#{name.to_s.dasherize}: #{value}\n" }.join}\n".b + body.b
  end

  # Imports the mails, and returns the errors and what was logged.
  def import(sources, importer = @importer)
    errors = nil
    _, log = capture_io { errors = importer.import(sources.keys) { sources[it] } }
    [errors, log]
  end

  def saved(list_seq, list_id: 3)
    Message.find_by!(list_id:, list_seq:)
  end

  test 'a plain message' do
    message = @importer.build(1, mail(message_id: '<1@example.com>'))

    assert_equal [3, 1, "Hello\n", 'Hi', 'alice@example.com', '1@example.com'],
                 message.values_at(:list_id, :list_seq, :body, :subject, :from, :message_id_header)
    assert_equal DateTime.parse('2005-12-15T19:32:40+09:00'), message.published_at
    assert_equal 200512, message.yyyymm
  end

  test 'the month is in UTC' do
    assert_equal 200511, @importer.build(1, mail(date: 'Thu, 1 Dec 2005 08:00:00 +0900')).yyyymm
  end

  test 'old Japanese encodings' do
    %w[ISO-2022-JP EUC-JP Shift_JIS].each do |encoding|
      message = @importer.build(1, mail('日本語の本文です'.encode(encoding), subject: '日本語の題名です'.encode(encoding).b))
      assert_equal %w[日本語の題名です 日本語の本文です], [message.subject, message.body], encoding
    end
  end

  test 'parts and attachments' do
    message = @importer.build(1, mail(<<~BODY, content_type: 'multipart/mixed; boundary="b"'))
      --b
      Content-Type: text/plain

      Text
      --b
      Content-Type: text/html

      <p>HTML</p>
      --b
      Content-Type: text/x-diff
      Content-Disposition: attachment; filename="a.patch"

      +patch
      --b
      Content-Type: application/octet-stream

      data
      --b
      Content-Type: application/pgp-signature

      signature
      --b--
    BODY
    message.save!

    assert_equal ['Text', '<p>HTML</p>'], [message.body, message.html_body].map(&:strip)
    assert_equal(%w[a.patch noname], message.attachments.map { it.filename.to_s })
    assert_equal(%w[+patch data], message.attachments.map { it.download.strip })
  end

  test 'compressed attachments' do
    data = Base64.encode64(ActiveSupport::Gzip.compress('Hello'))
    message = @importer.build(1, mail(data, content_type: 'application/octet-stream', content_transfer_encoding: 'x-gzip64'))
    message.save!

    assert_equal 'Hello', message.attachments.first.download
  end

  test 'an unknown content type is an error' do
    errors, = import(1 => mail(content_type: 'video/mpeg'))
    assert_match 'Unknown content_type: video/mpeg', errors.to_h[1].message
  end

  test 'finds the parent by In-Reply-To, or else by References' do
    import(1 => mail(message_id: '<1@x>'), 2 => mail(message_id: '<2@x>'),
           3 => mail(in_reply_to: 'Your message of "Thu" <1@x>', references: '<2@x>'),
           4 => mail(in_reply_to: '<unknown@x>', references: '<2@x>'),
           5 => mail(references: '<unknown@x> <2@x> <1@x>'),
           6 => mail(references: '<unknown@x>'))

    parents = [3, 4, 5, 6].map { saved(it).parent_id }
    assert_equal [saved(1).id, saved(2).id, saved(2).id, nil], parents
  end

  test 'ignores a parent in another list' do
    import({ 1 => mail(message_id: '<1@x>') }, MailImporter.new(List.find_by_name('ruby-talk')))

    assert_nil @importer.build(1, mail(in_reply_to: '<1@x>')).parent_id
  end

  def partial(id, number, body, **headers)
    mail(body, content_type: %(message/partial; id="#{id}"; number=#{number}; total=2), **headers)
  end

  test 'joins the parts of split messages' do
    a, b = %w[A B].map { mail("First half, second half\n", subject: it) }

    errors, log = import(1 => partial('a@x', 1, a[0, 90]), 2 => mail('Between'), 3 => partial('b@x', 2, b[90..]),
                         4 => partial('a@x', 1, a[0, 90]), 5 => partial('a@x', 2, a[90..]), 6 => partial('b@x', 1, b[0, 90]))

    assert_empty errors
    assert_equal [1, 2, 6], Message.where(list_id: 3).order(:list_seq).pluck(:list_seq)
    assert_equal ['A', "First half, second half\n"], saved(1).values_at(:subject, :body)
    assert_equal ['B', "First half, second half\n"], saved(6).values_at(:subject, :body)
    assert_match 'ruby-core:5 completes ruby-core:1', log
  end

  test 'parts without the others are errors' do
    errors, = import(1 => partial('a@x', 1, 'First'), 3 => partial('b@x', 2, 'Second'))
    assert_equal [1, 3], errors.map(&:first)
    assert_match 'missing', errors.first.last.message

    assert_empty import(4 => mail).first
  end

  test 'a part with a filename is an attachment' do
    message = @importer.build(1, partial('a@x', 1, 'First', content_disposition: 'attachment; filename="p.1"'))
    assert_equal(['p.1'], message.attachments.map { it.filename.to_s })
  end

  test 'mails that need special care' do
    assert_equal 'ab', @importer.build(5231, mail("a\0b")).body
    assert_equal "a\0b", @importer.build(5232, mail("a\0b")).body

    from = 'Иван'.encode('KOI8-R').b
    assert_equal 'Hi', MailImporter.new(List.find_by_name('ruby-list')).build(37565, mail(subject: 'Hi!')).subject
    assert_equal 'Иван', @importer.build(161, mail(from: from)).from
  end

  test 'goes on after mails that are missing, broken or already there' do
    import(2 => mail)
    errors, log = import(1 => mail, 2 => mail, 3 => nil, 4 => '', 5 => mail(content_type: 'video/mpeg'), 6 => mail)

    assert_equal [5], errors.map(&:first)
    assert_equal [1, 2, 6], Message.where(list_id: 3).order(:list_seq).pluck(:list_seq)
    assert_match 'ruby-core:2 already exists', log
    assert_match "ruby-core:3 doesn't exist", log
    assert_match 'ruby-core:4 is empty', log
  end

  test 'fetch_from_s3' do
    client = Aws::S3::Client.new(stub_responses: true, region: MailImporter::BUCKET_REGION)
    list = List.find_by_name('ruby-core')

    client.stub_responses(:get_object, ->(context) { { body: context.params.values_at(:bucket, :key).join(' ') } })
    assert_equal 'blade-data-vault ruby-core/12', MailImporter.fetch_from_s3(list, 12, client)

    client.stub_responses(:get_object, 'NoSuchKey')
    assert_nil MailImporter.fetch_from_s3(list, 12, client)
  end
end
