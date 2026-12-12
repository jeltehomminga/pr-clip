// Runs inside the page right before a still (cdp-shot.js loads identifiers.json and web-ids.js first):
//   node scripts/cdp-shot.js 9333 <url-substr> videos/<KEY>/media/01-before.png --viewport 1350x760@2 --settle 10000 \
//     --eval "window.vsScrollY = 820; window.vsBlur = ['.account-menu']; $(cat scripts/web-prep.js)"
// Hides the known overlays that aren't the product, by name - never "everything fixed", since
// dialogs, drawers, menus and snackbars are fixed too and may be what the PR changed. Add your
// own with window.vsHide (CSS selectors). Blurs window.vsBlur's elements (web-ids.js has already
// blurred every identifier it knows), scrolls to window.vsScrollY, then scans what is left on screen
// for identifiers. Prints "hidden N, other fixed N (...), blurred N, visible identifiers N": a new
// overlay in "other fixed" gets its selector into vsHide; any visible identifier means blur that
// element too or reframe, never ship it.
(() => {
  if (!window.vsStyle) throw new Error("load scripts/web-ids.js before web-prep.js (cdp-shot.js and web-record.js do)")
  const overlays = [
    "nextjs-portal", // Next dev indicator and issues badge
    ".tsqd-open-btn-container", // TanStack Query devtools button
    "#onetrust-consent-sdk", // cookie banners
    "#CybotCookiebotDialog",
    "#usercentrics-root",
    ".cc-window",
    "#intercom-container", // chat launchers
    ".intercom-lightweight-app",
    "#hubspot-messages-iframe-container",
    "#crisp-chatbox",
    ...(window.vsHide || []),
  ]
  window.vsStyle(overlays, window.vsBlur || [])
  const hidden = document.querySelectorAll(overlays.join(", ")).length
  const otherFixed = [...document.querySelectorAll("body *")]
    .filter((e) => getComputedStyle(e).position === "fixed" && e.getBoundingClientRect().width > 0)
    .map((e) => e.tagName.toLowerCase() + (e.id ? `#${e.id}` : "") + (e.classList[0] ? `.${e.classList[0]}` : ""))
  const blurred = document.querySelectorAll(["[data-vs-blur]", ...(window.vsBlur || [])].join(", ")).length
  window.scrollTo(0, Number(window.vsScrollY || 0))
  const hits = window.vsVisibleIds()
  const others = otherFixed.length ? ` (${otherFixed.join(", ")})` : ""
  const ids = hits.length ? ` (${hits.join(",")})` : ""
  return `hidden ${hidden}, other fixed ${otherFixed.length}${others}, blurred ${blurred}, visible identifiers ${hits.length}${ids}`
})()
