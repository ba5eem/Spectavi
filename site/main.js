// Contact and social links. Leave a value empty to hide that link.
const LINKS = {
  github: 'https://github.com/ba5eem',
  linkedin: 'https://www.linkedin.com/in/bmissaghi/',
  x: '',
  email: '',   // e.g. 'you@example.com'
  resume: '',  // e.g. '/assets/resume.pdf'
};

document.querySelectorAll('[data-link]').forEach((el) => {
  const key = el.dataset.link;
  let href = LINKS[key];
  if (!href) return;
  if (key === 'email') href = `mailto:${href}`;
  el.href = href;
  el.hidden = false;
  if (el.parentElement && el.parentElement.tagName === 'LI') el.parentElement.hidden = false;
  if (/^https?:/.test(href)) el.target = '_blank';
});

const year = document.getElementById('year');
if (year) year.textContent = String(new Date().getFullYear());

// Mobile menu
const toggle = document.querySelector('.nav-toggle');
const links = document.getElementById('nav-links');
if (toggle && links) {
  toggle.addEventListener('click', () => {
    const open = toggle.getAttribute('aria-expanded') !== 'true';
    toggle.setAttribute('aria-expanded', String(open));
    links.classList.toggle('open', open);
  });
  links.addEventListener('click', (e) => {
    if (e.target.closest('a')) {
      toggle.setAttribute('aria-expanded', 'false');
      links.classList.remove('open');
    }
  });
}

// Fade sections in as they scroll into view
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const io = new IntersectionObserver((entries) => {
    for (const entry of entries) {
      if (entry.isIntersecting) {
        entry.target.classList.add('in');
        io.unobserve(entry.target);
      }
    }
  }, { rootMargin: '0px 0px -10% 0px' });
  document.querySelectorAll('.card, .eng, .shot, .stats > div, .diagram, .timeline > div, .facts li').forEach((el) => {
    el.classList.add('reveal');
    io.observe(el);
  });
}
