module MessagesHelper
  # The paths of 24x24 outlines
  ATTACHMENT_ICONS = {
    image: 'M4 16l4.586-4.586a2 2 0 012.828 0L16 16m-2-2l1.586-1.586a2 2 0 012.828 0L20 14m-6-6h.01M6 20h12a2 2 0 002-2V6a2 2 0 00-2-2H6a2 2 0 00-2 2v12a2 2 0 002 2z',
    text: 'M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z',
    pdf: 'M7 21h10a2 2 0 002-2V9.414a1 1 0 00-.293-.707l-5.414-5.414A1 1 0 0012.586 3H7a2 2 0 00-2 2v14a2 2 0 002 2z',
    archive: 'M5 19a2 2 0 01-2-2V7a2 2 0 012-2h4l2 2h4a2 2 0 012 2v1M5 19h14a2 2 0 002-2v-5a2 2 0 00-2-2H9a2 2 0 00-2 2v5a2 2 0 01-2 2z',
    other: 'M15.172 7l-6.586 6.586a2 2 0 102.828 2.828l6.414-6.586a4 4 0 00-5.656-5.656l-6.415 6.585a6 6 0 108.486 8.486L20.5 13',
  }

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
