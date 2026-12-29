import { Controller } from "@hotwired/stimulus"

// A details element that closes like a menu
export default class extends Controller {
  connect() {
    // It may be open in a page that Turbo restored
    this.close()
  }

  close() {
    // Keep the keyboard focus, which may be on something in the menu
    if (this.element.open && this.element.contains(document.activeElement)) {
      this.element.querySelector('summary').focus()
    }
    this.element.open = false
  }

  closeOutside(event) {
    if (!this.element.contains(event.target)) this.close()
  }
}
