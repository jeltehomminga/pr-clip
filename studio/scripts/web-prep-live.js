// web-prep.js for a recording: web-record.js --prep injects this on every new document, so the overlays
// are hidden from the first paint, while the page loads. Same overlay list as web-prep.js. Identifiers
// need nothing here: web-record.js blurs them itself (web-ids.js). For a clip's own selectors, write a
// prep that sets them first and pass that to --prep:
//   { echo 'window.vsHide = ["#promo-bar"]; window.vsBlur = [".greeting", ".address"];'; cat scripts/web-prep-live.js; } \
//     > videos/<KEY>/capture/prep-live.js
(() => {
  if (!window.vsStyle) throw new Error("load scripts/web-ids.js before web-prep-live.js (web-record.js does)")
  const overlays = [
    "nextjs-portal",
    ".tsqd-open-btn-container",
    "#onetrust-consent-sdk",
    "#CybotCookiebotDialog",
    "#usercentrics-root",
    ".cc-window",
    "#intercom-container",
    ".intercom-lightweight-app",
    "#hubspot-messages-iframe-container",
    "#crisp-chatbox",
    ...(window.vsHide || []),
  ]
  window.vsStyle(overlays, window.vsBlur || [])
  history.scrollRestoration = "manual"
})()
