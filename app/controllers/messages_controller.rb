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

    # The link may be from another list, which has messages in other months
    if q.blank? && yyyymm && yyyymms.any? && yyyymms.exclude?(yyyymm)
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

    # Calculate navigation links
    calculate_navigation_links

    # A reply may have been sent in a later month than its thread started.
    @yyyymm = @thread_root.yyyymm
    @page = month_threads.where('id < ?', @thread_root.id).count / PER_PAGE + 1

    # If this is a turbo frame request, just render the message
    return if turbo_frame_request?

    render_threads yyyymm: @yyyymm, page: @page
  end

  private

  def calculate_navigation_links
    # Find root of current thread (cached)
    root_id = Rails.cache.fetch("message:#{@message.id}:root_id") do
      root = @message
      root = Message.find(root.parent_id) while root.parent_id
      root.id
    end
    @thread_root = Message.find(root_id)

    # Find previous/next thread (root messages)
    @prev_thread_seq = Message.where(list_id: @list, parent_id: nil).where('id < ?', root_id).order(id: :desc).pick(:list_seq)
    @next_thread_seq = Message.where(list_id: @list, parent_id: nil).where('id > ?', root_id).order(:id).pick(:list_seq)

    # Get all messages in this thread (cached)
    thread_messages = Rails.cache.fetch("thread:#{root_id}:messages") do
      Message.with_recursive(
        thread_msgs: [
          Message.where(id: root_id),
          Message.joins('inner join thread_msgs on messages.parent_id = thread_msgs.id')
        ]
      ).joins('inner join thread_msgs on thread_msgs.id = messages.id').order(:id).pluck(:id, :list_seq)
    end

    # Find previous/next message in thread
    current_index = thread_messages.index {|(id, _)| id == @message.id }
    @prev_message_in_thread_seq = thread_messages[current_index - 1]&.last if current_index && current_index > 0
    @next_message_in_thread_seq = thread_messages[current_index + 1]&.last if current_index
  end

  # The months with threads in this list, cached
  def yyyymms
    Rails.cache.fetch("list:#{@list.id}:yyyymms") do
      Message.distinct.where(list_id: @list, parent_id: nil).order('yyyymm').pluck('yyyymm')
    end
  end

  def closest_yyyymm(yyyymm)
    months = ->(value) { value / 100 * 12 + value % 100 }
    yyyymms.min_by { (months[it] - months[yyyymm]).abs }
  end

  def month_threads
    Message.where(list_id: @list, parent_id: nil, yyyymm: @yyyymm).order(:id)
  end

  def render_threads(yyyymm: nil, page: nil)
    @yyyymms = yyyymms
    @yyyymm = yyyymm || @yyyymms.last

    @threads = month_threads.page(page).per(PER_PAGE)
    @threads = @threads.page(@threads.total_pages).per(PER_PAGE) if @threads.out_of_range?
    @messages = load_threads(@threads)

    render :index
  end

  def load_threads(roots)
    messages = Message.with_recursive(parent_and_children: [roots, Message.joins('inner join parent_and_children on messages.parent_id = parent_and_children.id')])
      .joins('inner join parent_and_children on parent_and_children.id = messages.id')

    compose_tree(messages)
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

  def compose_tree(messages)
    messages_by_id = messages.index_by(&:id)
    [].tap do |ret|
      messages.each do |m|
        if m.parent_id && (parent = messages_by_id[m.parent_id])
          (parent.children ||= []) << m
        else
          ret << m
        end
      end
      ret.sort_by!(&:id)
    end
  end
end
