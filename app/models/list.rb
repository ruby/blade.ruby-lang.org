class List
  include ActiveModel::Model

  def initialize(id, name, description)
    @id, @name, @description = id, name, description
    nil # rubocop:disable Lint/Void
  end

  attr_reader :id, :name, :description

  # Ordered by the established dates. ruby-list was started in 1995.
  LISTS = [
    List.new(1, 'ruby-list', 'For Ruby users, JA'),
    List.new(2, 'ruby-dev', 'For Ruby developers, JA'),
    List.new(3, 'ruby-core', 'For Ruby developers, EN'),
    List.new(4, 'ruby-talk', 'For Ruby users, EN')
  ]

  class << self
    def find_by_id(id)
      List.all.detect { |list| list.id == id }
    end

    alias find find_by_id

    def find_by_name(name)
      List.all.detect { |list| list.name == name }
    end

    def all
      List::LISTS
    end
  end

  def label
    "#{name} (#{description})"
  end

  def to_param
    name
  end

  def persisted?
    true
  end
end
