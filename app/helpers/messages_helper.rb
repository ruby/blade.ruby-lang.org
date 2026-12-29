module MessagesHelper
  def without_list_prefix(subject)
    subject&.sub(/^\[.+?\]\s*/, '')
  end

  MARGIN = 50
  def search_snippet(body, terms)
    pattern = Regexp.new(Regexp.union(terms).source, Regexp::IGNORECASE)
    snippet = ''

    offset = 0
    while (match = pattern.match(body, offset))
      start = [match.begin(0) - MARGIN, offset].max
      len = match[0].length + MARGIN
      snippet += body[start, len]
      offset = start + len
    end

    if snippet.empty?
      return body[0, MARGIN * 2]
    else
      snippet
    end
  end
end
