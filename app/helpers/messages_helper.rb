module MessagesHelper
  # Old attachments are often in EUC-JP, Shift_JIS or ISO-2022-JP, and rarely say so.
  # Kconv only knows Japanese encodings, and drops letters from text in others. Its guess
  # can still be wrong when a European text happens to be valid Shift_JIS.
  def attachment_text(attachment)
    data = attachment.download
    text = data.dup.force_encoding(Encoding::UTF_8)
    return text if text.valid_encoding? && !text.include?("\e$")

    if data.dup.force_encoding(Kconv.guess(data)).valid_encoding?
      Kconv.toutf8(data).scrub
    else
      data.encode(Encoding::UTF_8, Encoding::Windows_1252, invalid: :replace, undef: :replace)
    end
  end

  def without_list_prefix(subject)
    subject&.sub(/^\[.+?\]\s*/, '')
  end

  def message_title(message)
    "#{without_list_prefix(message.subject).presence || '(no subject)'} - #{message.list.name} ##{message.list_seq}"
  end

  def threads_title(list, yyyymm, page)
    title = [list.name, yyyymm&.divmod(100)&.join('/')].compact.join(' ')
    page > 1 ? "#{title}, page #{page}" : title
  end

  # Short enough to show the first match in 3 lines of Japanese on a phone
  MARGIN = 40
  MAX_MATCHES = 3

  # The text around the first few matches, with the matches marked.
  def search_snippet(body, terms)
    text = excerpt_ranges(body, terms.first(MAX_MATCHES)).map { body[it].squish }.join(' … ')

    # The longest term comes first, as the first one that matches is marked.
    # Splitting by a pattern with a group puts the matches at odd positions.
    pattern = /(#{Regexp.union(terms.map(&:squish).sort_by { -it.length }).source})/i
    safe_join(text.split(pattern).map.with_index { |part, i|
      i.odd? ? tag.mark(part, class: 'rounded-sm bg-amber-100 dark:bg-amber-900/60 text-inherit') : part
    })
  end

  private def excerpt_ranges(body, terms)
    # Share the matches between the terms, so that each of them is shown
    matches = terms.flat_map { first_matches(body, it, MAX_MATCHES.ceildiv(terms.size)) }

    matches.sort.each_with_object([]) do |(match_start, match_end), ranges|
      # Leave out words cut in half
      from = [match_start - MARGIN, 0].max
      from += body[from...match_start][/\A\w*/].length if from > 0 && body[from - 1].match?(/\w/)
      to = [match_end + MARGIN, body.length].min
      to -= body[match_end...to][/\w*\z/].length if to < body.length && body[to].match?(/\w/)

      if ranges.any? && from <= ranges.last.end
        ranges[-1] = ranges.last.begin...[ranges.last.end, to].max
      else
        ranges << (from...to)
      end
    end
  end

  private def first_matches(body, term, count)
    pattern = /#{Regexp.escape(term)}/i
    matches = []
    while matches.size < count && (match = pattern.match(body, matches.last&.last || 0))
      matches << match.offset(0)
    end
    matches
  end

  def search_lists_label(lists)
    case lists.size
    when List.all.size then 'All lists'
    when 1 then lists.first.name
    else "#{lists.size} lists"
    end
  end

  # The current page of search results, but with another page number.
  def search_page_path(page)
    "#{request.path}?#{request.query_parameters.merge('page' => page).to_query}"
  end
end
