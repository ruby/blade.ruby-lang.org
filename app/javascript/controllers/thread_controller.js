import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="thread"
export default class extends Controller {
  static targets = ["children", "icon"]

  connect() {
    // Initially hide children unless one is selected, or the thread was open in a page that Turbo restored
    if (this.hasChildrenTarget) {
      const restored = this.hasIconTarget && this.iconTarget.classList.contains("rotate-90")
      this.setOpen(restored || this.childrenTarget.querySelector('.message-selected') !== null)
    }
  }

  // Unfolds the thread if the element is in one of its replies
  reveal(element) {
    if (this.hasChildrenTarget && this.childrenTarget.contains(element)) this.setOpen(true)
  }

  toggle() {
    if (this.hasChildrenTarget) this.setOpen(this.childrenTarget.classList.contains("hidden"))
  }

  setOpen(open) {
    this.childrenTarget.classList.toggle("hidden", !open)
    if (this.hasIconTarget) this.iconTarget.classList.toggle("rotate-90", open)
  }
}
