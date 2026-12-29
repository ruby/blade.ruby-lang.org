class MessagesController < ApplicationController
  PER_PAGE = 50

  # Common words match too many messages to sort in a reasonable time.
  class_attribute :search_timeout, default: 5.seconds

  # Turbo Frame requests get a page without the layout. The other two are what
  # Rails sets itself, but only on responses with a body, not on 304s.
  before_action { response.headers['Vary'] = 'Accept, X-Requested-With, Turbo-Frame' }

  # The page parameter is too large for Postgres
  rescue_from(ActiveRecord::RangeError) { head :not_found }

  # GET /ruby-dev
  def index(list_name:, yyyymm: nil, q: nil, page: nil)
    yyyymm = yyyymm.presence&.to_i
    @list = List.find_by_name list_name

    # The link may be from another list, which has messages in other months.
    # Look for threads too, as the cached months may lack one that was just imported.
    if q.blank? && yyyymm && yyyymms.any? && yyyymms.exclude?(yyyymm) && month_threads(yyyymm).none?
      return redirect_to list_path(@list, yyyymm: closest_yyyymm(yyyymm))
    end

    # HTTP caching for non-search requests
    if q.blank?
      expires_in 1.day, public: true
      latest = Message.where(list_id: @list, yyyymm: yyyymm || Message.where(list_id: @list).maximum(:yyyymm)).maximum(:updated_at)
      return unless stale?(etag: [@list.id, yyyymm, latest], last_modified: latest)
    end

    if q.blank?
      render_threads yyyymm: yyyymm, page: page
    else
      @searched_lists = [@list]
      search q, page: page
      render :search_all
    end
  end

  # GET /messages/search_all
  def search_all(q: nil, page: nil)
    @searched_lists = List.all.select { params[it.name] != '0' }
    return if q.blank?

    if @searched_lists.any?
      search q, page: page
    else
      flash.now[:notice] = 'Please select at least one list.'
    end
  end

  # GET /ruby-dev/1
  def show(list_name:, list_seq:)
    @list = List.find_by_name(list_name)
    @message = Message.find_by!(list_id: @list, list_seq: list_seq)

    # HTTP caching - messages are immutable after import
    expires_in 1.day, public: true
    return unless stale?(@message, template: turbo_frame_request? ? 'messages/show' : 'messages/index')

    @thread = MessageThread.new(@message)

    # A reply may have been sent in a later month than its thread started.
    @yyyymm = @thread.root.yyyymm
    @page = month_threads(@yyyymm).where('id < ?', @thread.root.id).count / PER_PAGE + 1

    # If this is a turbo frame request, just render the message
    return if turbo_frame_request?

    # The threads are slow to render, so the page loads them on its own
    @yyyymms = yyyymms
    render :index
  end

  private

  # The months with threads in this list, cached
  def yyyymms
    Rails.cache.fetch("list:#{@list.id}:yyyymms", expires_in: 1.hour) do
      Message.distinct.where(list_id: @list, parent_id: nil).order('yyyymm').pluck('yyyymm')
    end
  end

  def closest_yyyymm(yyyymm)
    months = ->(value) { value / 100 * 12 + value % 100 }
    yyyymms.min_by { (months[it] - months[yyyymm]).abs }
  end

  def month_threads(yyyymm)
    Message.where(list_id: @list, parent_id: nil, yyyymm: yyyymm).order(:id)
  end

  def render_threads(yyyymm: nil, page: nil)
    @yyyymms = yyyymms
    @yyyymm = yyyymm || @yyyymms.last

    @threads = month_threads(@yyyymm).page(page).per(PER_PAGE)
    @threads = @threads.page(@threads.total_pages).per(PER_PAGE) if @threads.out_of_range?
    @messages = MessageThread.load(@threads)

    render :index
  end

  # Finds the newest messages, or tells the user why it can't.
  def search(q, page:)
    @query = SearchQuery.new(q)
    unless @query.indexable?
      flash.now[:notice] = 'Please include a word with at least 3 letters or digits in a row.'
      return
    end

    Message.transaction(requires_new: true) do
      Message.connection.execute("SET LOCAL statement_timeout = #{search_timeout.in_milliseconds.to_i}")
      # Counting all the matches would be slow
      @messages = Message.containing(@query.terms).where(list_id: @searched_lists.map(&:id)).order(published_at: :desc, id: :desc)
        .page(page).per(PER_PAGE).without_count.load
    end
  rescue ActiveRecord::QueryCanceled
    flash.now[:notice] = 'The search took too long. Please add another word, or use a less common one.'
  end
end
