class MessagesController < ApplicationController
  PER_PAGE = 50

  # Common words match too many messages to sort in a reasonable time.
  class_attribute :search_timeout, default: 5.seconds

  # Turbo Frame requests get a page without the layout. The other two are what
  # Rails sets itself, but only on responses with a body, not on 304s.
  before_action { response.headers['Vary'] = 'Accept, X-Requested-With, Turbo-Frame' }

  # GET /ruby-dev
  def index(list_name: nil, yyyymm: nil, q: nil, page: nil)
    yyyymm = yyyymm&.to_i
    if list_name
      @list = List.find_by_name list_name

      # HTTP caching for non-search requests
      if q.blank?
        expires_in 1.day, public: true
        latest = Message.where(list_id: @list, yyyymm: yyyymm || Message.where(list_id: @list).maximum(:yyyymm)).maximum(:updated_at)
        return unless stale?(etag: [@list.id, yyyymm, latest], last_modified: latest)
      end

      if q.blank?
        render_threads yyyymm: yyyymm, page: page
      else
        @messages = []
        search(q) { load_found_threads }
      end
    else
      redirect_to List.find_by_name('ruby-core')
    end
  end

  # GET /messages/search_all
  def search_all(q: nil, page: nil)
    @messages = []
    search(q) { @messages = search_messages(page) } if q.present?
  end

  # GET /ruby-dev/1
  def show(list_name:, list_seq:)
    @list = List.find_by_name(list_name)
    @message = Message.find_by!(list_id: @list, list_seq: list_seq)

    # HTTP caching - messages are immutable after import
    expires_in 1.day, public: true
    return unless stale?(@message)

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

  def month_threads
    Message.where(list_id: @list, parent_id: nil, yyyymm: @yyyymm).order(:id)
  end

  def render_threads(yyyymm: nil, page: nil)
    # Cache YYYYMM list per mailing list
    @yyyymms = Rails.cache.fetch("list:#{@list.id}:yyyymms") do
      Message.distinct.where(list_id: @list, parent_id: nil).order('yyyymm').pluck('yyyymm')
    end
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

  # Runs the block with a time limit, or tells the user why it can't.
  def search(q)
    @query = SearchQuery.new(q)
    unless @query.indexable?
      flash.now[:notice] = 'Please include a word with at least 3 letters or digits in a row.'
      return
    end

    Message.transaction(requires_new: true) do
      Message.connection.execute("SET LOCAL statement_timeout = #{search_timeout.in_milliseconds.to_i}")
      yield
    end
  rescue ActiveRecord::QueryCanceled
    flash.now[:notice] = 'The search took too long. Please add another word, or use a less common one.'
  end

  def search_messages(page)
    lists = List.all.select { params[it.name] != '0' }
    raise "Need to select at least one list" if lists.empty?

    found_messages.where(list_id: lists.map(&:id)).offset(page.to_i * PER_PAGE).limit(PER_PAGE).load
  end

  def load_found_threads
    threads = load_threads(found_messages.where(list_id: @list, parent_id: nil).limit(PER_PAGE))
    @yyyymms = threads.map { it.yyyymm }.uniq
    @yyyymm = @yyyymms.last
    @messages = threads.reverse
  end

  def found_messages
    Message.containing(@query.terms).order(published_at: :desc, id: :desc)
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
