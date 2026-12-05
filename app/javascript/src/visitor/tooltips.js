import tippy from 'tippy.js';

// Using tippy because bootstrap tooltip is unreliable

tippy.setDefaultProps(
  {
    content: (reference) => reference.getAttribute('title'),
  }
)

document.addEventListener('DOMContentLoaded', function () {
  document.querySelectorAll("[data-tooltip]").forEach(el => {
    tippy(el)
    el.removeAttribute("title")
  })
})
