// Sorts the lifelist (basic, winter or advanced) in place when a column header
// sort link is clicked, instead of reloading the page. Rows carry their sort
// and section keys as data attributes, and the server renders a <template> heading for
// every section any sort can produce (see lifelist/basic/_list.html.haml).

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
    [...container.querySelectorAll("template[data-heading]")].map((t) => [t.dataset.heading, t])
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
    if (heading) section.append(heading.content.cloneNode(true));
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

// Filter, language and advanced list links carry the sort, so they must
// follow it.
function updateLinks(sort) {
  document.querySelectorAll(".lifelist-filters a[href], .translated a[href], a[data-follows-sort]").forEach((link) => {
    const url = new URL(link.href);
    if (sort) url.searchParams.set("sort", sort);
    else url.searchParams.delete("sort");
    link.setAttribute("href", url.pathname + url.search + url.hash);
  });
}

function applySort(container, sort) {
  sortList(container, sort);
  updateHeader(container, sort);
  updateLinks(sort);
}

function currentSort() {
  return new URL(window.location.href).searchParams.get("sort") || "";
}

document.addEventListener("DOMContentLoaded", () => {
  const container = document.querySelector("[data-lifelist-sortable]");
  if (!container) return;

  container.addEventListener("click", (event) => {
    const link = event.target.closest("a[data-sort-value]");
    if (!link || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) return;

    event.preventDefault();
    const sort = link.dataset.sortValue;
    if (sort === currentSort()) return;

    applySort(container, sort);
    window.history.pushState({ lifelistSort: sort }, "", link.href);
  });

  window.addEventListener("popstate", () => applySort(container, currentSort()));
});
