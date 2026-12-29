# Words and "quoted phrases" to search messages for.
class SearchQuery
  attr_reader :terms

  def initialize(string)
    @terms = string.scan(/"([^"]+)"|([^[:space:]]+)/).map { |phrase, word| phrase || word }
  end

  # Without 3 letters or digits in a row, the trigram index on messages.body
  # finds too many candidates, or can't be used at all.
  def indexable?
    terms.any? { it.match?(/[[:alnum:]]{3}/) }
  end
end
