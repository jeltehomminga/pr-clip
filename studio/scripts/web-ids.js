// Blurs every identifier on the page (window.vsIds, from identifiers.json) before it can paint, and
// finds the ones a viewer can still read. web-record.js and cdp-shot.js inject it by themselves, with
// or without a prep. A driver that runs web-prep.js on a page neither of them has open loads it first:
//   `window.vsIds = ${ids}.patterns; ${web-ids.js}; ${web-prep.js}`
// An identifier is an element's own text or a field's value. What this can't see: an iframe, a canvas,
// an image, a shadow root (the scan does read an open one), an identifier split over two <text> elements
// of an SVG. Blur the element around those with window.vsBlur. After a change here, run scripts/web-blur.check.sh.
(() => {
  // One observer per page, however often this is injected; window.vsIds may have changed since.
  if (window.vsLoadIds) return window.vsLoadIds()
  let patterns
  const isId = (text) => patterns.some((p) => p.test(text))

  // Constructed sheets: a page's content security policy blocks an injected <style>, not these.
  const sheets = []
  const keepSheets = () => sheets.forEach((s) => document.adoptedStyleSheets.includes(s) || document.adoptedStyleSheets.push(s))
  const rule = (selectors, css) => (selectors.length ? `${selectors.join(", ")} { ${css} }` : "")
  /** Hides and blurs by CSS selector, for the preps. A rule also covers elements the page adds later. */
  window.vsStyle = (hide, blur) => {
    for (const s of [...hide, ...blur]) document.querySelector(s) // throws on a typo, which would drop the whole rule
    const sheet = new CSSStyleSheet()
    // em: a large greeting still reads through 6 px. No transition: an eased blur is readable for its first frames.
    sheet.replaceSync(`${rule(hide, "display: none !important;")} ${rule(blur, "filter: blur(max(6px, 0.45em)) !important; transition: none !important;")}`)
    sheets.push(sheet)
    keepSheets()
  }
  window.vsStyle([], ["[data-vs-blur]"])

  // Text nodes side by side read as one (React splits `{user}@{host}`); an element between them is a gap.
  const ownText = (el) => [...el.childNodes].map((n) => (n.nodeType === 3 ? n.data : n.nodeType === 8 ? "" : " ")).join("")
  const field = "textarea, input:not([type=checkbox], [type=radio], [type=hidden])"
  const hasId = (el) => !/^(SCRIPT|STYLE|NOSCRIPT)$/.test(el.tagName) && (isId(ownText(el)) || (el.matches(field) && isId(el.value)))
  // A filter does nothing on `display: contents` or inside a select, though the computed style says blur: the
  // parent has to take it. SVG text goes to its <text> to be safe: Chrome 158 blurs a tspan, older ones are untested.
  const paints = (el) => !el.matches("text *, select *") && getComputedStyle(el).display !== "contents"
  const up = (el) => el.parentElement ?? el.getRootNode().host
  const painter = (el) => (paints(el) ? el : painter(up(el)))
  const mark = (el) => hasId(el) && painter(el).setAttribute("data-vs-blur", "")
  const markAll = (root) => [root, ...root.querySelectorAll("*")].forEach(mark)

  // The observer runs before the browser paints the change it reports.
  new MutationObserver((records) => {
    const changed = new Set(records.map((r) => (r.type === "characterData" ? r.target.parentElement : r.target)))
    for (const el of changed) if (el?.nodeType === 1) mark(el)
    for (const r of records) for (const n of r.addedNodes) if (n.nodeType === 1) markAll(n)
  }).observe(document, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ["value"] })
  window.vsLoadIds = () => {
    patterns = window.vsIds.map((p) => new RegExp(p.regex, "i"))
    if (document.documentElement) markAll(document.documentElement)
  }
  window.vsLoadIds()
  // Typing, and a script that sets a field's value, change no node: catch the write itself.
  document.addEventListener("input", (e) => mark(e.target), true)
  for (const proto of [HTMLInputElement.prototype, HTMLTextAreaElement.prototype]) {
    const value = Object.getOwnPropertyDescriptor(proto, "value")
    Object.defineProperty(proto, "value", {
      ...value,
      set(v) {
        value.set.call(this, v)
        mark(this)
      },
    })
  }
  // A backstop, for a page that replaces the sheets or took the setter before this ran. Never a
  // requestAnimationFrame loop: with one the screencast sent 83 frames of a page that changed 26 times.
  setInterval(() => {
    keepSheets()
    document.querySelectorAll(field).forEach(mark)
  }, 50)

  const readable = (el) => {
    const r = painter(el).getBoundingClientRect()
    if (r.width === 0 || r.bottom <= 0 || r.top >= innerHeight || r.right <= 0 || r.left >= innerWidth) return false
    if (!painter(el).checkVisibility({ visibilityProperty: true, opacityProperty: true })) return false
    for (let a = el; a; a = up(a)) if (paints(a) && parseFloat(getComputedStyle(a).filter.split("blur(")[1]) >= 6) return false
    return true
  }
  const everyElement = (root) => [...root.querySelectorAll("*")].flatMap((el) => [el, ...(el.shadowRoot ? everyElement(el.shadowRoot) : [])])
  // As rendered, so an email split over inline elements counts too: the innermost element that reads as one.
  // SVG has no innerText, and textContent joins a chart's labels 0, 100, 200, 300 into one long number. So its
  // parts go on lines of their own, as in the innerText of the HTML around it.
  const shown = (el) => el.innerText ?? (el.querySelector("text") ? [...el.children].map(shown).join("\n") : el.textContent)
  const reads = (el) => el.checkVisibility() && isId(shown(el))
  /** The elements in the viewport whose identifier a viewer can read, by tag, id and class. Never the value. */
  window.vsVisibleIds = () =>
    everyElement(document)
      .filter((el) => (hasId(el) || (reads(el) && ![...el.children].some(reads))) && readable(el))
      .map((el) => el.tagName.toLowerCase() + (el.id ? `#${el.id}` : "") + (el.classList[0] ? `.${el.classList[0]}` : ""))
})()
