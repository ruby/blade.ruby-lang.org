import { Controller } from "@hotwired/stimulus"

// The menu to choose which lists to search
export default class extends Controller {
  static targets = ["label", "allRow", "all", "list", "submit"]

  connect() {
    this.allRowTarget.hidden = false
    this.update()
  }

  toggleAll() {
    this.listTargets.forEach(list => list.checked = this.allTarget.checked)
    this.update()
  }

  update() {
    const checked = this.listTargets.filter(list => list.checked)
    const all = checked.length === this.listTargets.length

    this.allTarget.checked = all
    this.allTarget.indeterminate = checked.length > 0 && !all
    this.submitTarget.disabled = checked.length === 0

    if (all) {
      this.labelTarget.textContent = 'All lists'
    } else if (checked.length === 1) {
      this.labelTarget.textContent = checked[0].dataset.name
    } else {
      this.labelTarget.textContent = `${checked.length} lists`
    }
  }
}
