"use strict";

const roots = "c cs d eb e f fs g gs a bb b".split(" ");
const labels = "C C♯ D E♭ E F F♯ G G♯ A B♭ B".split(" ");
const arrows = {ArrowLeft: "a", ArrowRight: "d", ArrowUp: "w", ArrowDown: "s"};
const rotation = {q: 180, e: 0, a: 180, d: 0, w: 270, s: 90};
const byId = id => document.getElementById(id);
const score = byId("score");
let tonic, box, first;

// キーを押し続けても履歴APIの呼び出し制限に達しないよう、URLだけを間引く。
let pending;
let lastWrite = -Infinity;
function saveLink(hash) {
  clearTimeout(pending);
  if (location.hash === hash) return;
  const write = () => {
    history.replaceState(null, "", hash);
    lastWrite = performance.now();
  };
  const delay = 400 - (performance.now() - lastWrite);
  if (delay > 0) pending = setTimeout(write, delay);
  else write();
}

function render() {
  const root = roots[tonic];
  const config = "c" + box + first;
  const boxes = [0, 1, 2].map(i => (box - 1 + i) % 5 + 1).join(" · ");
  const strings = first + "–" + (first + 2) + "弦";
  byId("key").textContent = labels[tonic];
  byId("box").textContent = boxes;
  byId("strings").textContent = strings;
  // 画面には識別子を出さず、読み上げ用の状態通知だけを更新する。
  byId("status").textContent = labels[tonic] + " BOX " + boxes + " " + strings;
  document.querySelector('[data-key="w"]').disabled = first === 1;
  document.querySelector('[data-key="s"]').disabled = first === 4;
  score.alt = labels[tonic] + " マイナーペンタトニック BOX " + boxes + " " + strings;
  const path = "scores/" + root + "/" + config + ".svg";
  if (score.getAttribute("src") !== path) {
    byId("error").hidden = true;
    score.hidden = true;
    score.src = path;
  }
  saveLink("#" + root + "/" + config);
}

function readLink() {
  const match = /^#([a-z]+)\/c([1-5])([1-4])$/.exec(location.hash);
  [tonic, box, first] = match && roots.includes(match[1])
    ? [roots.indexOf(match[1]), Number(match[2]), Number(match[3])]
    : [roots.indexOf("bb"), 1, 1];
  render();
}

function move(key) {
  switch (key) {
    case "q": tonic = (tonic + 11) % 12; break;
    case "e": tonic = (tonic + 1) % 12; break;
    case "a": box = (box + 3) % 5 + 1; break;
    case "d": box = box % 5 + 1; break;
    case "w": first = Math.max(1, first - 1); break;
    case "s": first = Math.min(4, first + 1); break;
  }
  render();
}

for (const button of document.querySelectorAll("button[data-key]")) {
  const key = button.dataset.key;
  button.innerHTML = `<svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor"
    stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
    <path transform="rotate(${rotation[key]} 10 10)" d="M7 4l6 6-6 6"/></svg>`;
  button.addEventListener("click", () => move(key));
}
document.addEventListener("keydown", event => {
  if (event.isComposing || event.metaKey || event.ctrlKey || event.altKey) return;
  const key = arrows[event.key] || event.key.toLowerCase();
  if (!Object.hasOwn(rotation, key)) return;
  event.preventDefault();
  move(key);
});
function showScore() {
  if (!score.complete) return;
  score.hidden = !score.naturalWidth;
  byId("error").hidden = !score.hidden;
}
score.onload = score.onerror = showScore;

// 操作パネルは毎回OFFで始める。ブラウザによるフォーム状態の復元も打ち消す。
const toggle = byId("toggle");
const controls = byId("controls");
function showControls() {
  controls.hidden = !toggle.checked;
}
toggle.addEventListener("change", showControls);
window.addEventListener("pageshow", () => {
  toggle.checked = false;
  showControls();
});
toggle.checked = false;
showControls();
window.addEventListener("hashchange", readLink);
readLink();
showScore();
