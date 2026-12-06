// Sorts the lifelist (or its winter variant) in place when a column header sort
// link is clicked, or expands it to the full view when the sort is by one of
// its columns, instead of reloading the page. Rows carry their sort and section
// keys as data attributes, and the server renders the heading of every section any sort can
// produce in a script block (see lifelist/list/_heading_templates.html.haml).

const COMPARATORS = {
  "": (a, b) => compareStrings(b.dataset.first, a.dataset.first),
  last: (a, b) => compareStrings(b.dataset.last, a.dataset.last),
  // Ties in count fall back to taxonomic order, as on the server.
  count: (a, b) => (b.dataset.count - a.dataset.count) || (a.dataset.taxon - b.dataset.taxon),
  taxonomy: (a, b) => a.dataset.taxon - b.dataset.taxon,
};

const SECTION_KEYS = {
  "": "firstSection",
  last: "lastSection",
  count: null,
  taxonomy: "taxonomySection",
};

// Numbered newest first, counting down.
const DATE_SORTS = ["", "last"];

function compareStrings(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

function sortList(container, sort) {
  const rows = [...container.querySelectorAll(".lifelist-entries > li")].sort(COMPARATORS[sort]);
  const headings = new Map(
    [...container.querySelectorAll("script[data-heading]")].map((s) => [s.dataset.heading, s.textContent])
  );
  const sectionKey = SECTION_KEYS[sort];

  const groups = [];
  for (const row of rows) {
    const key = sectionKey && row.dataset[sectionKey];
    if (!groups.length || groups.at(-1).key !== key) groups.push({ key, rows: [] });
    groups.at(-1).rows.push(row);
  }

  const descending = DATE_SORTS.includes(sort);
  let number = descending ? rows.length : 1;
  const fragment = document.createDocumentFragment();

  for (const group of groups) {
    const list = document.createElement("ol");
    list.className = "lifelist-entries";
    list.reversed = descending;
    list.start = number;

    for (const row of group.rows) {
      row.value = number;
      if (descending) row.id = `lifer-${number}`;
      else row.removeAttribute("id");
      number += descending ? -1 : 1;
      list.append(row);
    }

    // Count sort is one flat list.
    if (!sectionKey) {
      fragment.append(list);
      continue;
    }
    const section = document.createElement("section");
    section.className = "[&+section]:mt-8";
    const heading = headings.get(group.key);
    if (heading) section.insertAdjacentHTML("afterbegin", heading);
    section.append(list);
    fragment.append(section);
  }

  container.querySelectorAll(":scope > section, :scope > ol").forEach((el) => el.remove());
  container.querySelector(".lifelist-columns").after(fragment);
}

function updateHeader(container, sort) {
  container.querySelectorAll("a[data-sort-value]").forEach((link) => {
    const current = link.dataset.sortValue === sort;
    link.classList.toggle("sort-current", current);
    if (current) link.setAttribute("aria-current", "true");
    else link.removeAttribute("aria-current");
    const icon = link.querySelector(".sort-icon");
    icon.classList.toggle("fa-caret-down", current);
    icon.classList.toggle("fa-sort", !current);
  });
}

// Filter and language links carry the sort and the full view, so they must
// follow them. `params` maps a query parameter to its new value, or to null to
// drop it.
function updateLinks(params) {
  document.querySelectorAll(".lifelist-filters a[href], .translated a[href]").forEach((link) => {
    const url = new URL(link.href);
    for (const [name, value] of Object.entries(params)) {
      if (value) url.searchParams.set(name, value);
      else url.searchParams.delete(name);
    }
    // Key order as the server writes it, so that equal links stay equal.
    url.searchParams.sort();
    link.setAttribute("href", url.pathname + url.search + url.hash);
  });
}

// Screen readers hear in-place changes through a polite live region, whose
// data attributes hold the localized messages. It is cleared first so that a
// repeated message is announced again.
function announce(key, column = "") {
  const status = document.querySelector("[data-lifelist-status]");
  if (!status) return;
  const message = status.dataset[key].replace("%{column}", column);
  status.textContent = "";
  setTimeout(() => { status.textContent = message; }, 100);
}

function applySort(container, sort) {
  sortList(container, sort);
  updateHeader(container, sort);
  updateLinks({ sort });
  const label = container.querySelector(`a[data-sort-value="${sort}"] .sort-label`);
  if (label) announce("sorted", label.textContent);
}

function currentSort() {
  return new URL(window.location.href).searchParams.get("sort") || "";
}

function plainClick(event) {
  return !(event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0);
}

// Replaces the list with the full view (last seen and encounter count
// columns) fetched from the server, sorted as the link says. Anything but the
// expected fragment, such as a proxy's challenge page served as a 200, falls
// back to plain navigation.
async function expand(container, link) {
  link.setAttribute("aria-busy", "true");
  try {
    const response = await fetch(link.href, { headers: { "X-Lifelist-Fragment": "1" } });
    const html = response.ok ? await response.text() : "";
    const fresh = new DOMParser().parseFromString(html, "text/html").querySelector("[data-lifelist-sortable].lifelist-full");
    if (!fresh) throw new Error("Unexpected lifelist fragment");

    container.className = fresh.className;
    container.replaceChildren(...fresh.childNodes);
    // The activated link is gone; move focus to its counterpart.
    const sort = link.dataset.sortValue;
    const counterpart = container.querySelector(`a[data-sort-value="${sort}"]`);
    counterpart?.focus({ preventScroll: true });
    announce("sorted", counterpart?.querySelector(".sort-label").textContent);

    updateLinks({ full: "true", sort });
    window.history.pushState({ lifelistFull: true }, "", link.href);
  } catch {
    window.location.href = link.href;
  }
}

document.addEventListener("DOMContentLoaded", () => {
  const container = document.querySelector("[data-lifelist-sortable]");
  if (!container) return;

  container.addEventListener("click", (event) => {
    if (!plainClick(event)) return;

    const expander = event.target.closest("a[data-lifelist-expand]");
    if (expander) {
      event.preventDefault();
      if (!expander.hasAttribute("aria-busy")) expand(container, expander);
      return;
    }

    const link = event.target.closest("a[data-sort-value]");
    if (!link) return;

    event.preventDefault();
    const sort = link.dataset.sortValue;
    if (sort === currentSort()) return;

    applySort(container, sort);
    window.history.pushState({ lifelistSort: sort }, "", link.href);
  });

  // Going back across the expansion needs the other set of rows, which only
  // the server has.
  window.addEventListener("popstate", () => {
    const full = new URL(window.location.href).searchParams.has("full");
    if (full !== container.classList.contains("lifelist-full")) window.location.reload();
    else applySort(container, currentSort());
  });
});
