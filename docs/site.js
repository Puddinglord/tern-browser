const $ = (selector) => document.querySelector(selector);
const screenView = $(".screen");
const sheet = $(".sheet");
const demo = $("#demo");
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const storeLink = $("#store-link").cloneNode(true);
storeLink.removeAttribute("id");
$(".download-link").append(storeLink);

const stories = [
  {
    title: "The quiet side of the coast",
    section: "Travel",
    hour: "afternoon",
    text: "At first light, the harbor belongs to the birds. Follow the trail above the bay and you can watch the whole shore wake up.",
    points: [
      "Start at the harbor before the ferries arrive.",
      "Take the upper trail for a view across the bay.",
    ],
  },
  {
    title: "Chasing the last light",
    section: "Photography",
    hour: "evening",
    text: "Just after sunset the hills turn into layers of blue. It’s a good moment to put the sun behind you and look for reflections.",
    points: ["Stay after the sun dips below the ridge.", "Frame the warm reflection with darker trees."],
  },
  {
    title: "A day under sail",
    section: "Outdoors",
    hour: "winter",
    text: "A small boat makes the coast feel different. The distant islands slip past slowly, leaving time to notice every change in the wind.",
    points: ["The trip follows the sheltered side of the islands.", "A steady breeze carries the boat home."],
  },
];
let current = 0;
let mode = "page";
const pages = stories.map((story, index) => {
  const article = document.createElement("article");
  article.className = "page";
  article.innerHTML = `<canvas></canvas><div class="journal">Fieldnotes <b aria-hidden="true">≡</b></div>
    <div class="story"><small>${story.section} &nbsp; / &nbsp; 5 min read</small><h3>${story.title}</h3><p>${story.text}</p></div>`;
  paintCoast(article.querySelector("canvas"), story.hour);
  article.addEventListener("click", () => {
    if (mode === "tabs") show("page", index);
    else if (mode === "page") show("summary");
    else show("page");
  });
  $(".pages").append(article);
  return article;
});

function renderPanel() {
  if (mode === "menu") {
    sheet.innerHTML =
      '<button data-mode="summary">✦ &nbsp; Summarize</button><button data-mode="tabs">View tabs</button><button data-mode="search">Search pages</button><button data-mode="page">Close</button>';
  } else {
    sheet.innerHTML =
      '<input type="search" aria-label="Search sample tabs" placeholder="Search sample tabs"><div></div><button data-mode="page">Cancel</button>';
    const input = sheet.querySelector("input");
    function filter() {
      const items = stories
        .map(({ title, section }, index) =>
          (title + " " + section).toLowerCase().includes(input.value.trim().toLowerCase())
            ? `<button data-index="${index}">${title}</button>`
            : "",
        )
        .join("");
      sheet.querySelector("div").innerHTML = items || "<p>No sample tabs match.</p>";
    }
    filter();
    input.addEventListener("input", filter);
    input.addEventListener("keydown", (event) => {
      if (event.key === "Enter") sheet.querySelector("[data-index]")?.click();
    });
    input.focus({ preventScroll: true });
  }
}

function updateTabPreviews() {
  document.querySelectorAll(".bar canvas").forEach((thumbnail, i) => {
    const page = pages[(current + i + 1) % pages.length];
    const context = thumbnail.getContext("2d");
    context.drawImage(page.querySelector("canvas"), 0, 0, 78, 50);
    context.fillStyle = "#243d53";
    context.fillRect(8, 58, 60, 5);
    context.fillRect(8, 68, 38, 4);
  });
}

function show(next, index = current) {
  const previous = current;
  current = (index + stories.length) % stories.length;
  if (current !== previous) updateTabPreviews();
  mode = next;
  screenView.dataset.view = mode;
  const story = stories[current];
  const panel = mode === "menu" || mode === "search";
  $(".summary").hidden = mode !== "summary";
  $(".pages").inert = mode === "summary";
  $(".bar").inert = panel || mode === "summary";
  pages.forEach((page, i) => {
    const offset = ((i - current + 4) % 3) - 1;
    const before = Number(page.style.getPropertyValue("--pos"));
    // Wrap the outer page behind the other two, never across the one being read.
    if (Math.abs(before - offset) > 1) {
      page.style.transition = "none";
      page.style.setProperty("--pos", offset);
      void page.offsetWidth;
      page.style.removeProperty("transition");
    } else {
      page.style.setProperty("--pos", offset);
    }
    page.style.zIndex = offset + 1;
    page.inert = mode !== "tabs" && offset !== 0;
    page.tabIndex = page.inert || panel ? -1 : 0;
    page.setAttribute("role", "button");
    page.setAttribute("aria-label", (mode === "tabs" ? "Read " : "Summarize ") + stories[i].title);
  });
  sheet.hidden = !panel;
  if (panel) renderPanel();
  if (mode === "menu") sheet.querySelector("button").focus({ preventScroll: true });
  if (mode === "summary") {
    $(".fold span").style.backgroundImage = "url(" + pages[current].querySelector("canvas").toDataURL() + ")";
    $(".answer h3").textContent = story.title;
    $(".answer p").textContent = story.text.split(". ")[0] + ".";
    $(".answer ul").innerHTML = story.points.map((point) => "<li>" + point + "</li>").join("");
  }
  document.querySelectorAll(".demo-nav button").forEach((button) => {
    button.setAttribute("aria-pressed", button.dataset.mode === mode);
  });
  if (!panel && !document.activeElement.closest(".demo-nav")) {
    if (mode === "summary") $(".fold").focus({ preventScroll: true });
    else if (document.activeElement.closest(".sheet,.summary")) pages[current].focus({ preventScroll: true });
  }
  $(".sr").textContent = mode + " · " + story.title;
}

let skipClick = false;
document.addEventListener("click", (event) => {
  const button = event.target.closest("button, .try");
  if (!button) return;
  if (button.matches(".try,.links button")) {
    event.preventDefault();
    demo.scrollIntoView({ block: "center" });
    $('.demo-nav button[data-mode="' + (button.dataset.mode || "summary") + '"]').focus({
      preventScroll: true,
    });
  }
  if (button.dataset.index) show("page", Number(button.dataset.index));
  else if (button.dataset.mode || button.matches(".try")) show(button.dataset.mode || "summary");
  else if (button.closest(".fold")) show("page");
});
demo.addEventListener("keydown", (event) => {
  if (event.key === "Escape") show("page");
  if (event.target.matches("input")) return;
  if (event.key === "ArrowRight" || event.key === "ArrowLeft") {
    event.preventDefault();
    show(mode === "tabs" ? mode : "page", current + (event.key === "ArrowRight" ? 1 : -1));
    pages[current].focus({ preventScroll: true });
  }
  if (event.target.matches(".page") && ["Enter", " "].includes(event.key)) {
    event.preventDefault();
    event.target.click();
  }
});

// The same demo works with a horizontal mouse drag or a two-finger pinch.
// Keep one-finger vertical page scrolling. A second finger belongs to the demo.
screenView.addEventListener(
  "touchstart",
  (event) => {
    if (event.touches.length === 2 && mode === "page") event.preventDefault();
  },
  { passive: false },
);
const pointers = new Map();
let start, span;
function distance() {
  const [a, b] = [...pointers.values()];
  return Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);
}
screenView.addEventListener("pointerdown", (event) => {
  if (!pointers.size) skipClick = false;
  if (!["page", "tabs"].includes(mode)) return;
  if (!pointers.size) {
    start = event;
    span = 0;
  }
  event.target.setPointerCapture(event.pointerId);
  pointers.set(event.pointerId, event);
  if (pointers.size === 2) span = distance();
});
screenView.addEventListener("pointermove", (event) => {
  if (!pointers.has(event.pointerId)) return;
  pointers.set(event.pointerId, event);
  if (!reduced.matches) {
    const movement = Math.max(-1, Math.min(1, (event.clientX - start.clientX) / screenView.clientWidth));
    const surface = $(".pages");
    surface.style.transition = "none";
    surface.style.transform =
      span && pointers.size === 2
        ? "scale(" + Math.min(1, Math.max(0.8, distance() / span)) + ")"
        : "translateX(" + movement * (mode === "tabs" ? 61 : 100) + "%)";
  }
  if (span && pointers.size === 2 && distance() < span * 0.78) {
    $(".pages").removeAttribute("style");
    pointers.clear();
    skipClick = true;
    show("summary");
  }
});
screenView.addEventListener("pointercancel", () => {
  $(".pages").removeAttribute("style");
  pointers.clear();
});
screenView.addEventListener("pointerup", (event) => {
  if (!pointers.delete(event.pointerId)) return;
  $(".pages").removeAttribute("style");
  if (span) skipClick = true;
  if (pointers.size || span) return;
  const delta = event.clientX - start.clientX;
  if (Math.abs(delta) > 35) {
    skipClick = true;
    show(mode, current - Math.sign(delta));
  }
});
screenView.addEventListener(
  "click",
  (event) => {
    if (skipClick && event.detail) event.stopImmediatePropagation();
    skipClick = false;
  },
  true,
);
const phone = $(".phone");
demo.addEventListener("pointermove", (event) => {
  if (event.pointerType !== "mouse" || reduced.matches || pointers.size) return;
  const r = demo.getBoundingClientRect();
  phone.style.setProperty("--ry", ((event.clientX - r.left) / r.width - 0.5) * 8 + "deg");
  phone.style.setProperty("--rx", (0.5 - (event.clientY - r.top) / r.height) * 6 + "deg");
});
demo.addEventListener("pointerleave", () => phone.removeAttribute("style"));
updateTabPreviews();
show("page");
