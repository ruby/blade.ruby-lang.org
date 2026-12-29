import { Controller } from "@hotwired/stimulus"

// Pages through years that don't fit in one row
export default class extends Controller {
  static targets = ["years", "previous", "next"]

  connect() {
    this.resize()

    const selected = this.yearsTarget.querySelector('[aria-current]')
    if (selected) {
      this.yearsTarget.scrollLeft = selected.offsetLeft - (this.yearsTarget.clientWidth - selected.offsetWidth) / 2
    }
  }

  previous() {
    this.scroll(-1)
  }

  next() {
    this.scroll(1)
  }

  scroll(pages) {
    // Keep the year at the edge visible
    const year = this.yearsTarget.firstElementChild.offsetWidth
    this.yearsTarget.scrollBy({left: pages * Math.max(this.yearsTarget.clientWidth - year, year), behavior: 'smooth'})
  }

  resize() {
    // Measure without the buttons, as they take up space too
    this.previousTarget.hidden = this.nextTarget.hidden = true
    this.previousTarget.hidden = this.nextTarget.hidden = this.yearsTarget.scrollWidth <= this.yearsTarget.clientWidth
    this.update()
  }

  update() {
    const { scrollLeft, clientWidth, scrollWidth } = this.yearsTarget
    // Unlike disabled, this keeps the keyboard focus on the button
    this.previousTarget.ariaDisabled = scrollLeft <= 0
    this.nextTarget.ariaDisabled = scrollLeft + clientWidth >= scrollWidth - 1
  }
}
