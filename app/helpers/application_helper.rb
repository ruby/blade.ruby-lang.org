module ApplicationHelper
  # An icon by its name in Heroicons. icons/build.js lists the ones that are available.
  def icon(name, **attributes)
    @icons_path ||= image_path('icons.svg')
    tag.svg(tag.use(href: "#{@icons_path}##{name}"), aria: {hidden: true}, **attributes)
  end
end
