// Keep the page's editorial navigation independent of the example archive.
export function chapterAt(chapters, marker) {
  let current = chapters[0]?.id || 'home';
  for (const chapter of chapters) if (Number.isFinite(chapter.top) && chapter.top <= marker) current = chapter.id;
  return current;
}

export function startSite(stage) {
  const header = document.querySelector('.site-header');
  const chapters = [...document.querySelectorAll('[data-chapter]')];
  const links = [...document.querySelectorAll('.site-header a[href^="#"], #chapter-menu a[href^="#"]')];
  const progress = document.querySelector('#reading-progress');
  const menu = document.querySelector('#chapter-menu');
  const toggle = document.querySelector('#open-chapters');
  const motion = document.querySelector('#finish-painting');
  const motionLabel = document.querySelector('#motion-label');
  let scheduled = false, current;

  function update() {
    scheduled = false;
    const next = chapterAt(chapters.map(chapter => ({ id: chapter.id, top: chapter.getBoundingClientRect().top })), header.getBoundingClientRect().bottom + 48);
    if (next !== current) {
      current = next;
      for (const link of links) {
        if (link.getAttribute('href') === `#${current}`) link.setAttribute('aria-current', 'location');
        else link.removeAttribute('aria-current');
      }
    }
    motion.hidden = stage.isInstant() || current === 'preview' || current === 'sources';
    const travel = document.documentElement.scrollHeight - innerHeight;
    progress.style.transform = `scaleX(${travel > 0 ? Math.max(0, Math.min(1, scrollY / travel)) : 0})`;
  }
  function schedule() { if (!scheduled) { scheduled = true; requestAnimationFrame(update); } }
  addEventListener('scroll', schedule, { passive: true });
  addEventListener('resize', schedule, { passive: true });
  addEventListener('hashchange', schedule);
  if ('ResizeObserver' in window) new ResizeObserver(schedule).observe(document.querySelector('main'));
  update();

  toggle.addEventListener('click', () => {
    if (menu.open) menu.close();
    else { stage.release(); menu.showModal(); toggle.setAttribute('aria-expanded', 'true'); }
  });
  menu.addEventListener('close', () => { toggle.setAttribute('aria-expanded', 'false'); });
  menu.addEventListener('keydown', event => {
    if (event.key !== 'Tab') return;
    const items = [...menu.querySelectorAll('button:not([disabled]), a[href]')];
    const first = items[0], last = items.at(-1);
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  });
  for (const link of menu.querySelectorAll('a[href^="#"]')) link.addEventListener('click', () => menu.close());

  function showStillState() {
    motion.disabled = true; motion.hidden = true; motionLabel.textContent = 'Still artwork';
    motion.setAttribute('aria-label', 'Paintings shown without animation');
  }
  if (stage.isInstant()) showStillState();
  motion.addEventListener('click', async () => {
    motion.disabled = true; motionLabel.textContent = 'Finishing artwork…';
    await stage.finish(); showStillState();
    document.querySelector('#motion-status').textContent = 'All paintings shown without animation.';
  });
}
