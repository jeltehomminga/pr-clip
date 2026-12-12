#!/bin/bash
# Checks that a web capture never shows an identifier: films and shoots test pages in a headless Chrome
# of its own and looks for dark (sharp) text in every screencast frame.
#   scripts/web-blur.check.sh [runs]     (default 5, about 90 s; 20 take 6 min)
#   page    emails and a long number in the page body, in fields, in an SVG (its tooltip too) and in or
#           under an element without a box of its own: recording and still
#   ids     a pattern added to identifiers.json between two captures of one page: the second uses it
#   leak    an email split over two elements, in HTML, in an SVG <text>, next to one that is blurred and next
#           to a blurred select, which the blur can't match: the take must fail (exit 7) and the still must
#           count all four
#   chart   an SVG chart's axis labels, which joined would read as a long number: sharp, and the take passes
#   first   an element named in window.vsBlur, there from the start: blurred in the first frame too. A
#           race: without web-record.js's wait for the paint 5 of 40 takes failed, so after a change to
#           how it starts filming, do 20 runs
#   flash   text and an input value that come and go every 300 ms and ease their filter in: never sharp
# Needs Google Chrome and ffmpeg and takes minutes, so it is not part of npm test. Run it after any
# change to web-ids.js, web-prep.js, web-prep-live.js, web-record.js or cdp-shot.js.
# Exit 0: all passed. 1: a check failed. 2: setup failed.
set -eEuo pipefail
trap 'echo "failed at line $LINENO" >&2; exit 2' ERR

runs=${1:-5}
here=$(cd "$(dirname "$0")" && pwd)
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
port=9447
# Darkest pixel (luma) where the text stands: sharp text is near 16, blurred text stays above 175.
limit=175

[ -x "$chrome" ] || { echo "no Google Chrome at $chrome" >&2; exit 2; }
command -v ffmpeg >/dev/null || { echo "no ffmpeg on the PATH" >&2; exit 2; }
if nc -z 127.0.0.1 "$port" 2>/dev/null; then echo "port $port is in use" >&2; exit 2; fi

tmp=$(mktemp -d)
pid=
stop_chrome() {
  [ -n "$pid" ] || return 0
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=
}
# Also on Ctrl-C or a timeout: stop the test Chrome, or it keeps the port.
trap 'stop_chrome; /bin/rm -rf "$tmp"' EXIT

css='<style>body{margin:0} p,input,textarea,button{position:fixed;left:10px;margin:0;border:0;padding:0;outline:0;background:none;color:black;font:16px serif;resize:none;overflow:hidden;height:22px}</style>'
cat >"$tmp/page.html" <<EOF
<!doctype html>$css<header></header><main>
<p style="top:20px">ada@example.com</p>
<div style="position:fixed;top:20px;left:200px"><div style="display:contents"><span>ada@example.com</span></div></div>
<div style="position:fixed;top:50px;left:200px"><svg width="20" height="20"><title>ada@example.com</title><path d="M0 0h9v9z" fill="white"/></svg></div>
<p style="top:50px">471100420815</p>
<p style="top:80px" id="split"></p>
<input style="top:110px" value="ada@example.com">
<textarea style="top:140px">ada@example.com</textarea>
<p style="top:165px"><span>ada@example.com</span> <span style="display:contents">ada@example.com</span></p>
<div style="position:fixed;top:185px;left:10px"><svg width="300" height="22"><text y="16"><tspan>ada@example.com</tspan></text></svg></div>
<p style="top:230px">Plain line</p></main>
<script>document.getElementById('split').append('ada', '@example.com')</script>
EOF
cat >"$tmp/leak.html" <<EOF
<!doctype html>$css<main><p style="top:20px"><b>ada</b><b>@example.com</b></p>
<div style="position:fixed;top:50px;left:10px"><svg width="300" height="22"><text y="16"><tspan>ada</tspan><tspan>@example.com</tspan></text></svg></div>
<p style="top:80px"><b>ada</b><b>@example.com</b><span>bob@example.com</span></p>
<p style="top:110px"><b>ada</b><b>@example.com</b><select><option>bob@example.com</option></select></p></main>
EOF
cat >"$tmp/chart.html" <<EOF
<!doctype html>$css<main><div style="position:fixed;top:20px;left:10px"><svg width="300" height="22">
<g><text y="16">0</text><text x="40" y="16">100</text><text x="100" y="16">200</text><text x="160" y="16">300</text></g></svg></div></main>
EOF
cat >"$tmp/first.html" <<EOF
<!doctype html>$css<main><p class="greeting" style="top:20px">Good morning Ada</p></main>
EOF
cat >"$tmp/flash.html" <<EOF
<!doctype html>$css<style>p,input,button{transition:filter .3s}</style><header></header><main><input id="i" style="top:140px"></main>
<script>
setInterval(() => {
  const old = document.querySelectorAll('.new')
  document.getElementById('i').value = old.length ? '' : 'ada@example.com'
  if (old.length) { old.forEach((e) => e.remove()); return }
  const add = (parent, tag, top, text, name = '') => {
    const e = document.createElement(tag)
    e.textContent = text
    e.style.top = top
    e.className = 'new ' + name
    document.querySelector(parent).append(e)
  }
  add('main', 'p', '20px', 'Good morning Ada', 'greeting')
  add('header', 'button', '60px', 'ada@example.com')
  add('main', 'p', '100px', 'ada@example.com')
}, 300)
</script>
EOF
{ echo 'window.vsBlur = [".greeting"];'; cat "$here/web-prep-live.js"; } >"$tmp/prep.js"

# open_page <page>: a fresh Chrome on that page alone
open_page() {
  /bin/rm -rf "$tmp/profile"
  "$chrome" --headless=new --remote-debugging-port="$port" --user-data-dir="$tmp/profile" --no-first-run \
    --disable-background-networking --disable-component-update "file://$tmp/$1.html" >/dev/null 2>&1 &
  pid=$!
  local i
  for i in $(seq 50); do
    if curl -s -m 1 "http://127.0.0.1:$port/json" | grep -q "$1.html"; then sleep 1; return 0; fi
    sleep 0.2
  done
  echo "the test Chrome did not open $1.html" >&2
  exit 2
}

# take <page> [web-record.js flags]: films it into $tmp/take.mp4, frames kept; its exit code goes into $status
take() {
  local page=$1
  shift
  open_page "$page"
  /bin/rm -rf "$tmp"/take.mp4*
  status=0
  KEEP_FRAMES=1 node "$here/web-record.js" "$port" "$page.html" "$tmp/take.mp4" --viewport 400x300@1 --seconds 2 \
    --prep "$tmp/prep.js" "$@" >"$tmp/take.log" 2>&1 || status=$?
  stop_chrome
  [ -f "$tmp/take.mp4" ] || { echo "web-record.js exit $status on $page:" >&2; cat "$tmp/take.log" >&2; exit 2; }
}

# luma <crop W:H:X:Y> <ffmpeg input...>: the darkest pixel in that crop, one line per frame
luma() {
  local crop=$1
  shift
  ffmpeg -v error "$@" -vf "crop=$crop,signalstats,metadata=print:key=lavfi.signalstats.YMIN:file=$tmp/ymin.txt" -f null -
  sed -n 's/.*YMIN=//p' "$tmp/ymin.txt"
}
sharp() { awk -v l="$limit" '$1 < l' | wc -l | tr -d ' '; }

bad=0
fail() { echo "FAIL $*"; bad=$((bad + 1)); }
summary() { if [ "$bad" = "$before" ]; then echo "ok   $1"; fi; }
ids=380:200:0:10   # where every test page keeps its identifiers
plain=380:40:0:220 # the ordinary line of page.html

before=$bad
for flag in "" --reload; do
  take page $flag
  all=$(luma "$ids" -i "$tmp/take.mp4.frames/f%05d.png")
  n=$(sharp <<<"$all")
  [ "$n" = 0 ] || fail "page: recording ${flag:-without --reload}: $n of $(wc -l <<<"$all" | tr -d ' ') frames show an identifier"
  # A blank or fully blurred page would pass the line above.
  [ "$(luma "$plain" -i "$tmp/take.mp4.frames/f%05d.png" | tail -1 | sharp)" = 1 ] || fail "page: recording ${flag:-without --reload}: the ordinary line is not sharp at the end"
  [ "$status" = 0 ] || fail "page: recording ${flag:-without --reload}: web-record.js exit $status"
done
open_page page
node "$here/cdp-shot.js" "$port" page.html "$tmp/still.png" --viewport 400x300@1 --eval "$(cat "$here/web-prep.js")" >"$tmp/still.log"
stop_chrome
[ "$(luma "$ids" -i "$tmp/still.png" | sharp)" = 0 ] || fail "page: the still shows an identifier"
[ "$(luma "$plain" -i "$tmp/still.png" | sharp)" = 1 ] || fail "page: the still's ordinary line is not sharp"
grep -q 'visible identifiers 0' "$tmp/still.log" || fail "page: the still reports $(grep -o 'visible identifiers.*' "$tmp/still.log")"
summary page

before=$bad
open_page first
node "$here/cdp-shot.js" "$port" first.html "$tmp/still.png" --viewport 400x300@1 >/dev/null
node "$here/cdp-shot.js" "$port" first.html "$tmp/still.png" --viewport 400x300@1 \
  --eval "window.vsIds = [{ regex: 'Good morning' }]; $(cat "$here/web-ids.js")" >/dev/null
stop_chrome
[ "$(luma "$ids" -i "$tmp/still.png" | sharp)" = 0 ] || fail "ids: the second still ignores the new pattern"
summary ids

before=$bad
take leak
[ "$status" = 7 ] || fail "leak: web-record.js exit $status on a take that ends with an email on screen, not 7"
open_page leak
node "$here/cdp-shot.js" "$port" leak.html "$tmp/still.png" --viewport 400x300@1 --eval "$(cat "$here/web-prep.js")" >"$tmp/still.log"
stop_chrome
grep -q 'visible identifiers 4' "$tmp/still.log" || fail "leak: the still reports $(grep -o 'visible identifiers.*' "$tmp/still.log"), not 4"
summary leak

before=$bad
take chart
[ "$status" = 0 ] || fail "chart: web-record.js exit $status on axis labels: $(grep -o 'visible identifiers.*' "$tmp/take.log")"
[ "$(luma "$ids" -i "$tmp/take.mp4.frames/f%05d.png" | tail -1 | sharp)" = 1 ] || fail "chart: the labels are not sharp at the end"
summary chart

for page in first flash; do
  before=$bad
  for i in $(seq "$runs"); do
    for flag in "" --reload; do
      take "$page" $flag
      all=$(luma "$ids" -i "$tmp/take.mp4.frames/f%05d.png")
      n=$(sharp <<<"$all")
      [ "$n" = 0 ] || fail "$page: take $i ${flag:-without --reload}: $n of $(wc -l <<<"$all" | tr -d ' ') frames show sharp text"
    done
  done
  summary "$page"
done

[ "$bad" = 0 ] || { echo "web blur: $bad failed"; exit 1; }
echo "web blur: all passed ($runs runs)"
