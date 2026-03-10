// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
import jspreadsheet from "jspreadsheet-ce"
import jSuites from "jsuites"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/resto_sheet_ai"
import topbar from "../vendor/topbar"

window.jSuites = jSuites

const debounce = (callback, wait) => {
  let timeoutId

  return (...args) => {
    window.clearTimeout(timeoutId)
    timeoutId = window.setTimeout(() => callback(...args), wait)
  }
}

const maxColumns = (data) => data.reduce((width, row) => Math.max(width, row.length), 0)

const SpreadsheetHook = {
  mounted() {
    this.isApplyingRemote = false
    this.lastServerPayload = this.el.dataset.workbook
    this.debouncedPush = debounce(() => this.pushWorkbook(), 250)
    this.workbook = this.parseWorkbook(this.el.dataset.workbook)

    this.handleEvent("sheet:apply_patch", ({workbook}) => {
      this.lastServerPayload = JSON.stringify(workbook)
      this.render(workbook)
    })

    this.render(this.workbook)
  },

  updated() {
    const payload = this.el.dataset.workbook

    if (payload && payload !== this.lastServerPayload) {
      this.lastServerPayload = payload
      this.render(this.parseWorkbook(payload))
    }
  },

  destroyed() {
    if (this.el.spreadsheet) {
      jspreadsheet.destroy(this.el)
    }
  },

  parseWorkbook(payload) {
    try {
      return JSON.parse(payload)
    } catch (_error) {
      return {active_sheet_id: null, worksheets: []}
    }
  },

  render(workbook) {
    this.isApplyingRemote = true
    this.workbook = workbook

    if (this.el.spreadsheet) {
      jspreadsheet.destroy(this.el)
    }

    const worksheets = (workbook.worksheets || []).map((sheet) => ({
      worksheetName: sheet.name,
      data: sheet.data || [[""]],
      minDimensions: [
        Math.max(maxColumns(sheet.data || [[""]]), 8),
        Math.max((sheet.data || [[""]]).length + 8, 16),
      ],
      tableOverflow: true,
      tableWidth: "100%",
      tableHeight: "calc(100vh - 13rem)",
      onafterchanges: () => this.debouncedPush(),
    }))

    jspreadsheet(this.el, {
      tabs: true,
      toolbar: false,
      worksheets,
      oncreateworksheet: () => this.debouncedPush(),
      ondeleteworksheet: () => this.debouncedPush(),
      onload: () => window.requestAnimationFrame(() => {
        this.isApplyingRemote = false
      }),
    })

    window.setTimeout(() => {
      this.isApplyingRemote = false
    }, 150)
  },

  pushWorkbook() {
    if (this.isApplyingRemote || !this.el.spreadsheet) {
      return
    }

    const spreadsheet = this.el.spreadsheet
    const activeIndex = spreadsheet.getWorksheetActive ? spreadsheet.getWorksheetActive() : 0

    const worksheets = (spreadsheet.worksheets || []).map((sheet, index) => {
      const previous = (this.workbook.worksheets || [])[index] || {}

      return {
        id: previous.id || `sheet-${index + 1}`,
        name: sheet.options.worksheetName || previous.name || `Sheet ${index + 1}`,
        data: sheet.getData ? sheet.getData() : sheet.options.data || [[""]],
        formats: previous.formats || {},
      }
    })

    const activeSheet = worksheets[activeIndex] || worksheets[0] || null

    this.workbook = {
      ...this.workbook,
      active_sheet_id: activeSheet ? activeSheet.id : null,
      selection: {
        cell: "A1",
        sheet_id: activeSheet ? activeSheet.id : null,
      },
      worksheets,
    }

    this.pushEvent("sheet_changed", {workbook: this.workbook})
  },
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, SpreadsheetHook},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}
