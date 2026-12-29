require 'kconv'
require 'mail/encodings/x_gzip64'

# Saves raw mails of a mailing list as messages.
class MailImporter
  BUCKET_REGION = 'ap-northeast-1'
  BUCKET_NAME = 'blade-data-vault'

  # Mails that need special care, by the names of their lists and their numbers.
  NULL_CHARACTERS_IN_BODY = {
    'ruby-list' => [29637, 29711, 30148],
    'ruby-dev' => [13859, 26229, 39731, 39734],
    'ruby-core' => [5231],
    'ruby-talk' => [5198, 61316]
  }
  EXTRA_CHARACTER_IN_SUBJECT = { 'ruby-list' => [37565, 38116, 43106] }
  UNDECODABLE_SUBJECT = { 'ruby-list' => [41850, 43710] }
  FROM_IN_KOI8_R = { 'ruby-core' => [161] }

  def self.fetch_from_s3(list, list_seq, client)
    client.get_object(bucket: BUCKET_NAME, key: "#{list.name}/#{list_seq}").body.read.b
  rescue Aws::S3::Errors::NoSuchKey
    nil
  end

  def initialize(list)
    @list = list
    # The parts of split messages that aren't complete yet: { id => { part number => [list_seq, source] } }
    @partials = Hash.new { |partials, id| partials[id] = {} }
  end

  # Saves the mails with the numbers. The block returns the source of each, or nil if there is none.
  # Returns the numbers that failed, with their errors.
  def import(list_seqs)
    errors = []
    list_seqs.each do |list_seq|
      source = yield list_seq
      if source.blank?
        warn "#{@list.name}:#{list_seq} #{source ? 'is empty' : "doesn't exist"}"
        next
      end

      next unless (message = build(list_seq, source))

      message.save!
      warn "#{@list.name}:#{list_seq} completes #{@list.name}:#{message.list_seq}" if message.list_seq != list_seq
    rescue ActiveRecord::RecordNotUnique
      warn "#{@list.name}:#{list_seq} already exists in Postgres"
    rescue StandardError => e
      errors << [list_seq, e]
      warn "failed to import #{@list.name}:#{list_seq}: #{e}"
    end
    errors + incomplete_partials
  end

  # Returns nil for a part of a split message, until all its parts are there.
  # The message then gets the number of its first part.
  def build(list_seq, source)
    mail = Mail.read_from_string(source)

    part = mail.content_type&.downcase&.match(/message\/partial; id="(?<id>.*?)"; number=(?<number>\d); total=(?<total>\d)/)
    if part && !mail.attachment?
      parts = @partials[part[:id]]
      parts[part[:number].to_i] ||= [list_seq, mail.body.raw_source]
      return if parts.size < part[:total].to_i

      @partials.delete part[:id]
      return build(parts[1].first, Kconv.toutf8(parts.sort.map { |_, (_, body)| body }.join))
    end

    message = Message.new(list_id: @list.id, list_seq: list_seq, published_at: mail.date)
    # The month in UTC, unlike that of mail.date
    message.yyyymm = message.published_at.strftime('%Y%m')
    add_part message, mail
    message.body.delete!("\u0000") if listed?(NULL_CHARACTERS_IN_BODY, list_seq)
    message.subject = subject(mail, list_seq)
    message.from = from(mail, list_seq)
    message.message_id_header = mail.message_id&.encode Encoding::UTF_8, invalid: :replace, undef: :replace
    message.parent_id = find_parent_id(mail)
    message
  end

  private

  # Forgets the parts of messages that are still incomplete, and returns them as errors.
  def incomplete_partials
    errors = @partials.flat_map { |id, parts|
      parts.values.map { |list_seq, _| [list_seq, RuntimeError.new("The other parts of #{id} are missing")] }
    }
    @partials.clear
    errors.each { |list_seq, e| warn "failed to import #{@list.name}:#{list_seq}: #{e}" }
  end

  def listed?(list_seqs, list_seq)
    list_seqs[@list.name]&.include?(list_seq)
  end

  def add_part(message, part)
    if part.multipart?
      part.parts.each { add_part message, it }
    elsif part.attachment?
      attach message, part
    else
      case part.content_type&.downcase
      when 'application/pgp-signature'
        # ignore
      when /^text\/plain/, /text\/enriched;/, 'message/rfc822', nil
        # body.decoded: handles Content-Transfer-Encoding (base64, quoted-printable)
        # Kconv.toutf8: auto-detects charset (handles mislabeled charsets in legacy emails)
        (message.body ||= ''.dup) << Kconv.toutf8(part.body.decoded)
      when /^text\/html/
        (message.html_body ||= ''.dup) << Kconv.toutf8(part.body.decoded)
      when 'application/ms-tnef', 'application/octet-stream', 'image/gif', 'application/rtf', 'message/delivery-status'
        # there can be an attachment with nil part.filename (which is equivalent to part.attachment?).
        attach message, part
      else
        raise "Unknown content_type: #{part.content_type}"
      end
    end
  end

  def attach(message, part)
    message.attachments.attach(io: StringIO.new(part.decoded), filename: part.filename || 'noname', content_type: part.content_type)
  end

  def subject(mail, list_seq)
    header = mail.header[:subject]
    header.value.chop! if listed?(EXTRA_CHARACTER_IN_SUBJECT, list_seq)
    header.value = Kconv.toutf8(header.value) if listed?(UNDECODABLE_SUBJECT, list_seq)
    mail.subject&.then { Kconv.toutf8 it }
  end

  def from(mail, list_seq)
    if (address = mail.from_address&.raw)
      Kconv.toutf8 address
    elsif listed?(FROM_IN_KOI8_R, list_seq)
      mail.from.encode Encoding::UTF_8, Encoding::KOI8_R
    end
  end

  def find_parent_id(mail)
    # mail.in_reply_to returns strange Array object in some cases (?), so let's use the raw value
    in_reply_to = mail.header[:in_reply_to]&.value&.slice(/<([^>]+)>/, 1)

    [in_reply_to, *mail.references].compact.each do |message_id|
      id = Message.where(list_id: @list.id, message_id_header: message_id).pick(:id)
      return id if id
    end
    nil
  end
end
