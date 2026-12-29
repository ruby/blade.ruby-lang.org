import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["threads"]
  static outlets = ["thread"]

  connect() {
    // The threads may have loaded before this. The delay lets them fold first.
    setTimeout(() => this.showOpenMessage(), 100)

    // Listen for turbo frame loads to update selection
    this.handleFrameLoad = this.handleFrameLoad.bind(this)
    document.addEventListener('turbo:frame-load', this.handleFrameLoad)
  }

  disconnect() {
    document.removeEventListener('turbo:frame-load', this.handleFrameLoad)
  }

  handleFrameLoad(event) {
    if (event.target.id === 'threads') {
      event.target.parentElement.scrollTop = 0
    }

    if (event.target.id === 'message_content') {
      // The link may have been at the end of a long message
      event.target.scrollIntoView()
      this.showOpenMessage() || this.loadThreadsOfOpenMessage()
    } else if (event.target.id === 'threads') {
      this.showOpenMessage()
    }
  }

  // The threads come with a header for their month. Replacing one for the same month would only close its menu.
  keepHeader(event) {
    const current = document.getElementById(event.target.target)
    const replacement = event.target.templateContent.firstElementChild

    if (current && current.dataset.yyyymm === replacement.dataset.yyyymm) event.preventDefault()
  }

  get openMessage() {
    return this.element.querySelector('[data-list-seq]')
  }

  // Selects the open message in the threads. Returns false if it isn't there.
  showOpenMessage() {
    if (!this.openMessage || !this.hasThreadsTarget) return false

    const messageItem = this.threadsTarget.querySelector(`.message-item[href$="/${this.openMessage.dataset.listSeq}"]`)
    if (!messageItem) return false

    this.threadOutlets.forEach(thread => thread.reveal(messageItem))
    this.selectMessage(messageItem)

    // Only scroll the threads, as on narrow screens they are below the message
    const pane = this.threadsTarget.parentElement
    const offset = messageItem.getBoundingClientRect().top - pane.getBoundingClientRect().top
    pane.scrollBy({top: offset - (pane.clientHeight - messageItem.offsetHeight) / 2, behavior: 'smooth'})
    return true
  }

  // The message is on another page of threads
  loadThreadsOfOpenMessage() {
    if (this.openMessage && this.hasThreadsTarget) this.threadsTarget.src = this.openMessage.dataset.threadsUrl
  }

  select(event) {
    // The arrow in the link only unfolds the thread
    if (event.defaultPrevented) return

    this.selectMessage(event.currentTarget)
  }

  selectMessage(messageElement) {
    // Remove highlight from previously selected message
    const previousSelected = this.element.querySelector('.message-selected')
    if (previousSelected) {
      previousSelected.classList.remove('message-selected')
    }

    // Add highlight to clicked message
    if (messageElement) {
      messageElement.classList.add('message-selected')
    }
  }
}
