import { Controller } from "@hotwired/stimulus"

// Connects to data-controller="thread"
export default class extends Controller {
  static targets = ["children", "icon"]

  connect() {
    // Initially hide children unless one is selected, or the thread was open in a page that Turbo restored
    if (this.hasChildrenTarget) {
      const restored = this.hasIconTarget && this.iconTarget.classList.contains("rotate-90")
      const open = restored || this.childrenTarget.querySelector('.message-selected') !== null

      this.childrenTarget.classList.toggle("hidden", !open)
      if (this.hasIconTarget) {
        this.iconTarget.classList.toggle("rotate-90", open)
      }
    }
  }

  toggle() {
    if (this.hasChildrenTarget) {
      this.childrenTarget.classList.toggle("hidden")

      // Rotate the icon
      if (this.hasIconTarget) {
        this.iconTarget.classList.toggle("rotate-90")
      }
    }
  }
}
