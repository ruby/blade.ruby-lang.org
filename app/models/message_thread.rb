# The thread that a message is in, and the way to the messages and threads next to it.
class MessageThread
  # Loads the threads that start with the given messages, with replies in Message#children.
  # The messages come without their bodies, which are slow to load.
  def self.load(roots)
    messages = Message.with_replies(roots).select(Message.column_names - %w[body html_body])
    messages_by_id = messages.index_by(&:id)

    replies, threads = messages.partition { messages_by_id.key?(it.parent_id) }
    replies.each { (messages_by_id[it.parent_id].children ||= []) << it }
    threads.sort_by(&:id)
  end

  def initialize(message)
    @message = message
  end

  def root
    @root ||= Message.find(root_id)
  end

  def previous_root_seq
    other_roots.where('id < ?', root_id).order(id: :desc).pick(:list_seq)
  end

  def next_root_seq
    other_roots.where('id > ?', root_id).order(:id).pick(:list_seq)
  end

  def previous_message_seq
    list_seqs[index - 1] if index&.positive?
  end

  def next_message_seq
    list_seqs[index + 1] if index
  end

  private

  def root_id
    @root_id ||= Rails.cache.fetch("message:#{@message.id}:root_id") do
      root = @message
      root = Message.find(root.parent_id) while root.parent_id
      root.id
    end
  end

  def other_roots
    Message.where(list_id: @message.list_id, parent_id: nil)
  end

  def list_seqs
    @list_seqs ||= Rails.cache.fetch("thread:#{root_id}:list_seqs") do
      Message.with_replies(Message.where(id: root_id)).order(:id).pluck(:list_seq)
    end
  end

  # nil if the message came after the thread was cached
  def index
    @index ||= list_seqs.index(@message.list_seq)
  end
end
