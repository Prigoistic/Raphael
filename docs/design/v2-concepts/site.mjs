const get = id => document.getElementById(id);
const menu = get('open-menu');
function toggleMenu(open) {
  menu.setAttribute('aria-expanded', String(open));
  get('links').classList.toggle('expanded', open);
}
menu.onclick = () => toggleMenu(menu.getAttribute('aria-expanded') === 'false');
document.addEventListener('click', e => {
  if (!menu.contains(e.target)) toggleMenu(false);
});
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && menu.getAttribute('aria-expanded') === 'true') {
    toggleMenu(false);
    menu.focus();
  }
});
document.querySelectorAll('dialog').forEach(dialog => {
  dialog.querySelector('.close').onclick = () => dialog.close();
  dialog.addEventListener('click', e => {
    if (e.target === dialog) {
      const {left,right,top,bottom} = dialog.getBoundingClientRect();
      if (e.clientX < left || e.clientX > right || e.clientY < top || e.clientY > bottom) dialog.close();
    }
  });
});
const form = get('waitlist').querySelector('form');
for (const trigger of document.querySelectorAll('[data-join]')) {
  trigger.onclick = () => get('waitlist').showModal();
}
form.onsubmit = e => {
  e.preventDefault();
  form.querySelector('output').textContent = 'That address looks valid. This preview hasn’t sent or saved it.';
  form.reset();
};
get('waitlist').onclose = () => {
  form.reset();
  form.querySelector('output').textContent = 'Preview only. No email is saved or sent.';
};

const projects = [
  { title:'Backups', folder:'atlas', file:'backup.ts', line:42,
    rule:'Keep the last two backups. A crash can leave the newest file half written.',
    reply:'I’ll update the cleanup job to leave two copies.',
    question:'Can I delete the previous backup?',
    answer:'Keep it. If the newest write failed, the previous backup is our recovery copy.' },
  { title:'Retries', folder:'relay', file:'upload.rs', line:18,
    rule:'Add a random delay before each retry. All our clients reconnect at once.',
    reply:'I’ll stagger the retries in upload.rs.',
    question:'Why are the retry times different?',
    answer:'We stagger them so every client doesn’t hit the server at the same instant.' },
  { title:'Tests', folder:'orbit', file:'parser.py', line:71,
    rule:'Put each test next to its module so we can move them together.',
    reply:'I’ll move test_parser.py beside parser.py.',
    question:'Where should I put the new parser test?',
    answer:'In test_parser.py alongside parser.py. That keeps both files together when we move the module.' }
];
let project;
const buttons = projects.map(item => {
  const button = document.createElement('button');
  button.textContent = item.title;
  button.onclick = () => select(item);
  get('choices').append(button);
  return button;
});
function select(item) {
  project = item;
  buttons.forEach((button,i) => button.setAttribute('aria-pressed', String(projects[i] === item)));
  get('decision').textContent = item.rule;
  get('response').textContent = item.reply;
  get('ask').textContent = item.question;
  get('answer').textContent = item.answer;
  get('project').textContent = item.folder + ' / ' + item.file;
  get('run').hidden = false;
  get('reply').hidden = true;
}
select(projects[0]);
get('run').onclick = () => {
  get('run').hidden = true;
  get('reply').hidden = false;
  get('source').focus({preventScroll:true});
};
get('reset').onclick = () => select(projects[0]);
function showSource(event) {
  event.preventDefault();
  get('context').textContent = 'You to Claude Code · Yesterday';
  get('quote').textContent = project.rule;
  get('citation').textContent = 'Sample session · ' + project.folder + '/claude.jsonl · line ' + project.line;
  get('copied').textContent = '';
  get('evidence').showModal();
}
get('source').onclick = showSource;
document.querySelector('[data-source-link]').onclick = showSource;
get('copy').onclick = async () => {
  const text = project.rule + '\n' + get('citation').textContent;
  try {
    await navigator.clipboard.writeText(text);
    get('copied').textContent = 'Copied with source.';
  } catch {
    get('copied').textContent = 'Clipboard unavailable. Select the passage and source above to copy them.';
  }
};
const variant = document.documentElement.className;
get('artist').textContent = {
  garden:'Animated botanical study drawn in SVG for Raphael.',
  valley:'The Italian valley is a new illustration generated with OpenAI for this study.',
  court:'The night courtyard is a new illustration generated with OpenAI for this study.'
}[variant];
get('credits').onclick = () => get('art').showModal();
if (variant === 'garden') import('./bloom.mjs');

const heading = document.querySelector('.closing h2');
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const words = heading.innerHTML.split(/( |<br>)/);
  heading.innerHTML = words.map((word,i) => i%2 ? word : '<span style="--i:'+i+'">'+word+'</span>').join('');
  const observer = new IntersectionObserver(([entry]) => {
    if (entry.isIntersecting) {
      heading.classList.add('visible');
      observer.disconnect();
    }
  });
  observer.observe(heading);
}
