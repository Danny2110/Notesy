const notes = [
  { title: 'Moral message in “A Christmas Carol”', date: 'Nov 6, 2026 at 10:24 AM', detail: 'Canvas · 2 cards', cardTitle: 'This weeks tip.', cardBody: 'Notesy Canvas.\nAdd attachments with', cardCount: 2, arrows: [{ x1: .45, y1: .38, x2: .54, y2: .38 }] },
  { title: 'Western culture', date: 'Nov 5, 2026 at 7:40 AM', detail: 'Canvas · 1 card', cardTitle: 'Western culture', cardBody: 'Core concepts in Western culture\nOrigins: rooted in ancient Greece and Rome.\nThree pillars: philosophy, Christianity, and empiricism.\n\nA note can keep growing while it stays easy to find.', cardCount: 1, arrows: [] },
  { title: 'Private notes', date: 'Nov 3, 2026 at 9:12 PM', detail: 'Locked', cardTitle: 'Private notes', cardBody: 'Just for you.', cardCount: 1, arrows: [], locked: true },
];
let openTabs = [0, 1];
let currentNote = 0;
let cardCount = 2;
let zoom = 100;
let nextCard = 0;
let activeFolder = 'Notes';
let freeArrows = [];
let arrowMode = false;
let arrowDraft = null;
let toastTimer;
const notesList = document.querySelector('#notes');
const canvasCards = document.querySelector('#canvas-cards');
const canvasSpace = document.querySelector('#canvas-space');
const connectors = document.querySelector('#connectors');
const toast = document.querySelector('#toast');
const demoWindow = document.querySelector('#demo-window');

function escapeHTML(value) {
  return value.replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[char]);
}
function showToast(message) {
  toast.textContent = message;
  toast.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => toast.classList.remove('show'), 2100);
}
function visibleNotes() {
  const query = document.querySelector('#search').value.trim().toLowerCase();
  return notes.map((note, index) => ({ note, index })).filter(({ note }) => {
    const folderMatch = activeFolder === 'All iCloud' || activeFolder === 'Notes' || note.quick === true || note.detail.includes('Canvas');
    return folderMatch && (!query || note.title.toLowerCase().includes(query) || (note.cardBody || '').toLowerCase().includes(query));
  });
}
function renderNotes() {
  notesList.innerHTML = '';
  const matches = visibleNotes();
  document.querySelector('#empty-search').classList.toggle('show', matches.length === 0);
  matches.forEach(({ note, index }) => {
    const row = document.createElement('button');
    row.className = `note-row${index === currentNote ? ' selected' : ''}${note.locked ? ' locked' : ''}`;
    if (note.locked) {
      row.innerHTML = `<strong>${escapeHTML(note.title)}</strong><span class="row-lock"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="10" width="14" height="10" rx="2.5"/><path d="M8 10V7.5a4 4 0 0 1 8 0V10"/></svg>Locked</span>`;
    } else {
      row.innerHTML = `<strong>${escapeHTML(note.title)}</strong><span>${escapeHTML(note.date)}</span><small>${escapeHTML(note.detail)}</small>`;
    }
    row.addEventListener('click', () => selectNote(index));
    notesList.append(row);
  });
  renderTabs();
}
function renderTabs() {
  const shelf = document.querySelector('#demo-tabs');
  shelf.innerHTML = '';
  openTabs.forEach(index => {
    if (!notes[index]) return;
    const tab = document.createElement('div');
    tab.className = `demo-tab${index === currentNote ? ' active' : ''}`;
    tab.innerHTML = `<span>${escapeHTML(notes[index].title)}</span><button class="tab-close" type="button" aria-label="Close ${escapeHTML(notes[index].title)}">×</button>`;
    tab.addEventListener('click', event => {
      if (event.target.closest('.tab-close')) return;
      selectNote(index);
    });
    tab.querySelector('.tab-close').addEventListener('click', () => closeTab(index));
    shelf.append(tab);
  });
  const add = document.createElement('button');
  add.className = 'demo-tab-add';
  add.type = 'button';
  add.setAttribute('aria-label', 'Open a new note');
  add.textContent = '＋';
  add.addEventListener('click', createNote);
  shelf.append(add);
}
function closeTab(index) {
  if (openTabs.length <= 1) { showToast('Keep at least one tab open.'); return; }
  openTabs = openTabs.filter(tab => tab !== index);
  if (index === currentNote) selectNote(openTabs.at(-1));
  else renderTabs();
}
function selectNote(index) {
  if (!notes[index]) return;
  currentNote = index;
  const note = notes[index];
  if (!openTabs.includes(index)) openTabs = [...openTabs, index];
  document.querySelector('#text-title').textContent = note.title;
  document.querySelector('#text-date').textContent = note.date;
  document.querySelector('#text-body').innerHTML = `<p>${escapeHTML(note.cardBody).replaceAll('\n', '<br>')}</p>`;
  document.querySelector('#view-title').textContent = activeFolder === 'Canvas' ? 'Canvas' : 'Notes';
  const lockedCard = document.querySelector('#locked-card');
  const isLocked = note.locked === true;
  lockedCard.hidden = !isLocked;
  document.querySelector('#canvas-space').style.visibility = isLocked ? 'hidden' : '';
  document.querySelector('.zoom-hud').style.visibility = isLocked ? 'hidden' : '';
  renderNotes();
  if (!isLocked) renderCanvas(note);
}
function renderCanvas(note = notes[currentNote]) {
  cardCount = note.cardCount || 1;
  canvasCards.innerHTML = '';
  freeArrows = note.arrows || [];
  const primary = createCard(note.cardTitle, note.cardBody, 8, 22, 'card-primary');
  primary.classList.add('focused');
  if (cardCount > 1) {
    createCard('Western culture', 'Core concepts in Western culture\nOrigins in ancient Greece and Rome\nThree pillars: philosophy, Christianity, empiricism', 56, 21, 'card-secondary').classList.add('focused');
  }
  renderArrows();
}
function createCard(title, body, left, top, extraClass = '') {
  const card = document.createElement('article');
  card.className = `canvas-card ${extraClass}`;
  card.style.left = `${left}%`;
  card.style.top = `${top}%`;
  card.dataset.x = left;
  card.dataset.y = top;
  const content = extraClass.includes('card-secondary')
    ? `<div class="embedded-window"><div class="embedded-toolbar"><i></i><i></i><i></i><span></span><b>Notes</b></div><h3>${escapeHTML(title)}</h3><small>Nov 5, 2026 at 7:40 AM · Canvas</small><div class="embedded-copy">${escapeHTML(body)}</div></div>`
    : `<h3 contenteditable="true" aria-label="Canvas card title">${escapeHTML(title)}</h3><div class="card-copy" contenteditable="true" aria-label="Canvas card text">${escapeHTML(body).replaceAll('\n', '<br>')}</div>`;
  card.innerHTML = `<span class="resize-dot dot-top"></span><span class="resize-dot dot-left"></span><span class="resize-dot dot-right"></span><span class="resize-dot dot-bottom"></span>${content}`;
  card.addEventListener('pointerdown', startDrag);
  card.addEventListener('click', () => card.classList.add('focused'));
  canvasCards.append(card);
  return card;
}
function renderArrows() {
  connectors.querySelectorAll('path.free-arrow').forEach(path => path.remove());
  const width = canvasSpace.offsetWidth;
  const height = canvasSpace.offsetHeight;
  freeArrows.forEach(arrow => {
    const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    path.classList.add('free-arrow');
    path.setAttribute('d', `M ${arrow.x1 * width} ${arrow.y1 * height} L ${arrow.x2 * width} ${arrow.y2 * height}`);
    path.setAttribute('marker-end', 'url(#arrowhead)');
    connectors.append(path);
  });
}
function arrowPoint(event) {
  const bounds = canvasSpace.getBoundingClientRect();
  return {
    x: Math.max(0, Math.min(1, (event.clientX - bounds.left) / bounds.width)),
    y: Math.max(0, Math.min(1, (event.clientY - bounds.top) / bounds.height)),
  };
}
function beginFreeArrow(event) {
  const point = arrowPoint(event);
  arrowDraft = { x1: point.x, y1: point.y, x2: point.x, y2: point.y };
  freeArrows.push(arrowDraft);
  renderArrows();
  event.preventDefault();
  event.stopPropagation();
  event.currentTarget.setPointerCapture(event.pointerId);
  event.currentTarget.addEventListener('pointermove', moveFreeArrow);
  event.currentTarget.addEventListener('pointerup', finishFreeArrow, { once: true });
  event.currentTarget.addEventListener('pointercancel', finishFreeArrow, { once: true });
}
function moveFreeArrow(event) {
  if (!arrowDraft) return;
  const point = arrowPoint(event);
  arrowDraft.x2 = point.x;
  arrowDraft.y2 = point.y;
  renderArrows();
}
function finishFreeArrow(event) {
  event.currentTarget.removeEventListener('pointermove', moveFreeArrow);
  event.currentTarget.removeEventListener('pointerup', finishFreeArrow);
  event.currentTarget.removeEventListener('pointercancel', finishFreeArrow);
  let placed = false;
  if (arrowDraft) {
    const length = Math.hypot(arrowDraft.x2 - arrowDraft.x1, arrowDraft.y2 - arrowDraft.y1);
    if (length < .02) freeArrows.pop();
    else placed = true;
    notes[currentNote].arrows = freeArrows;
  }
  arrowDraft = null;
  arrowMode = false;
  document.querySelector('#connect-cards').classList.remove('active');
  document.querySelector('#connect-cards').setAttribute('aria-pressed', 'false');
  document.querySelector('#canvas-panel').classList.remove('arrow-mode');
  renderArrows();
  if (placed) showToast('Free arrow placed on the canvas.');
}
function toggleArrowMode() {
  arrowMode = !arrowMode;
  const button = document.querySelector('#connect-cards');
  button.classList.toggle('active', arrowMode);
  button.setAttribute('aria-pressed', String(arrowMode));
  document.querySelector('#canvas-panel').classList.toggle('arrow-mode', arrowMode);
  showToast(arrowMode ? 'Hold and drag anywhere on the canvas to place a free arrow.' : 'Arrow tool closed.');
}
let dragState = null;
function startDrag(event) {
  if (event.target.isContentEditable) return;
  const card = event.currentTarget;
  card.classList.add('focused');
  dragState = { card, pointerX: event.clientX, pointerY: event.clientY, left: Number(card.dataset.x), top: Number(card.dataset.y) };
  card.setPointerCapture(event.pointerId);
  card.addEventListener('pointermove', moveCard);
  card.addEventListener('pointerup', stopDrag, { once: true });
}
function moveCard(event) {
  if (!dragState) return;
  const bounds = canvasSpace.getBoundingClientRect();
  const dx = (event.clientX - dragState.pointerX) / bounds.width * 100;
  const dy = (event.clientY - dragState.pointerY) / bounds.height * 100;
  const left = Math.max(0, Math.min(82, dragState.left + dx));
  const top = Math.max(0, Math.min(76, dragState.top + dy));
  dragState.card.style.left = `${left}%`;
  dragState.card.style.top = `${top}%`;
  dragState.card.dataset.x = left;
  dragState.card.dataset.y = top;
}
function stopDrag(event) {
  event.currentTarget.removeEventListener('pointermove', moveCard);
  dragState = null;
}
function createNote() {
  notes.unshift({ title: 'A new note', date: 'Nov 6, 2026 just now', detail: 'Quick Note', folder: 'Quick Notes', quick: true, cardTitle: 'A new thought', cardBody: 'Start wherever you are.' });
  openTabs = openTabs.map(index => index + 1);
  openTabs.push(0);
  currentNote = 0;
  activeFolder = 'Quick Notes';
  document.querySelectorAll('.folder-row').forEach(row => row.classList.toggle('active', row.dataset.folder === activeFolder));
  document.querySelector('#canvas-panel').classList.add('hidden');
  document.querySelector('#text-panel').classList.remove('hidden');
  document.querySelector('#view-title').textContent = 'Quick Note';
  document.querySelector('#text-title').textContent = 'A new note';
  document.querySelector('#text-body').innerHTML = '<p>Start typing your thought here…</p>';
  renderNotes();
  showToast('A fresh note, ready when you are.');
}
function addCanvasCard(title = 'A new thought', body = 'Give this idea a little room to grow.') {
  const offset = (nextCard++ % 4) * 4;
  const card = createCard(title, body, 27 + offset, 57 - offset, 'card-added');
  card.classList.add('focused');
  cardCount++;
  notes[currentNote].cardCount = cardCount;
  notes[currentNote].detail = `Canvas · ${cardCount} cards`;
  renderNotes();
  showToast('A new card, ready for your thoughts.');
}
function changeZoom(amount) {
  zoom = Math.max(65, Math.min(145, zoom + amount));
  document.querySelector('#zoom-value').textContent = `${zoom}%`;
  canvasSpace.style.transform = `scale(${zoom / 100})`;
}
document.querySelectorAll('.folder-row').forEach(button => button.addEventListener('click', () => {
  document.querySelector('.folder-row.active')?.classList.remove('active');
  button.classList.add('active');
  activeFolder = button.dataset.folder;
  document.querySelector('#view-title').textContent = activeFolder === 'Canvas' ? 'Canvas' : activeFolder;
  document.querySelector('#canvas-panel').classList.toggle('hidden', activeFolder === 'Quick Notes');
  document.querySelector('#text-panel').classList.toggle('hidden', activeFolder !== 'Quick Notes');
  if (activeFolder === 'Quick Notes') document.querySelector('#text-title').textContent = 'Quick Note';
  renderNotes();
}));
document.querySelector('#toggle-sidebar').addEventListener('click', () => document.querySelector('.workspace').classList.toggle('sidebar-collapsed'));
document.querySelector('#toggle-toolbar').addEventListener('click', () => demoWindow.classList.toggle('toolbar-collapsed'));
document.querySelector('#restore-toolbar').addEventListener('click', () => demoWindow.classList.remove('toolbar-collapsed'));
document.querySelector('#add-folder').addEventListener('click', () => {
  const folderName = `New Folder ${document.querySelectorAll('.folder-row').length - 3}`;
  const row = document.createElement('button');
  row.className = 'folder-row';
  row.dataset.folder = folderName;
  row.innerHTML = `<span class="folder-symbol">▱</span>${escapeHTML(folderName)}`;
  document.querySelector('#sidebar').insertBefore(row, document.querySelector('.side-status'));
  row.addEventListener('click', () => {
    document.querySelector('.folder-row.active')?.classList.remove('active');
    row.classList.add('active');
    activeFolder = folderName;
    renderNotes();
  });
  showToast('A new folder is ready.');
});
document.querySelector('#new-note').addEventListener('click', createNote);
document.querySelector('#add-card').addEventListener('click', () => addCanvasCard());
document.querySelector('#connect-cards').addEventListener('click', toggleArrowMode);
document.querySelector('#canvas-panel').addEventListener('pointerdown', event => {
  if (event.target.closest('.zoom-hud')) return;
  if (event.altKey || arrowMode) beginFreeArrow(event);
}, true);
document.querySelector('#zoom-in').addEventListener('click', () => changeZoom(10));
document.querySelector('#zoom-out').addEventListener('click', () => changeZoom(-10));
document.querySelector('#hud-zoom-in').addEventListener('click', () => changeZoom(10));
document.querySelector('#hud-zoom-out').addEventListener('click', () => changeZoom(-10));
document.querySelector('#delete-card').addEventListener('click', () => {
  const cards = [...canvasCards.querySelectorAll('.canvas-card')];
  if (cards.length <= 1) { showToast('Keep at least one thought on your canvas.'); return; }
  cards.at(-1).remove(); cardCount = Math.max(1, cardCount - 1);
  notes[currentNote].cardCount = cardCount;
  notes[currentNote].detail = `Canvas · ${cardCount} cards`;
  renderNotes(); showToast('Card removed from this demo canvas.');
});
document.querySelector('#search').addEventListener('input', renderNotes);
document.querySelector('#toggle-theme').addEventListener('click', () => {
  demoWindow.classList.toggle('dark-demo');
  showToast(demoWindow.classList.contains('dark-demo') ? 'Evening mode.' : 'Back to the light.');
});
const colorThemes = [
  ['amber', 'Amber', '#efa638'], ['blue', 'Blue', '#477fe9'], ['purple', 'Purple', '#a657eb'],
  ['green', 'Green', '#2ea15c'], ['red', 'Red', '#d44040'], ['ocean', 'Ocean', '#1a85c7'],
  ['midnight', 'Midnight', '#526bb8'], ['forest', 'Forest', '#428549'], ['rose', 'Rose', '#c24d78'],
];
const paletteMenu = document.querySelector('#palette-menu');
const paletteButton = document.querySelector('#open-palette');
colorThemes.forEach(([id, name, color], index) => {
  const button = document.createElement('button');
  button.type = 'button';
  button.className = `palette-option${index === 0 ? ' selected' : ''}`;
  button.dataset.theme = id;
  button.setAttribute('aria-label', `${name} theme`);
  button.setAttribute('aria-pressed', String(index === 0));
  button.innerHTML = `<i style="--swatch:${color}"></i><span>${name}</span>`;
  button.addEventListener('click', () => {
    demoWindow.dataset.theme = id;
    paletteMenu.querySelectorAll('.palette-option').forEach(option => {
      const selected = option === button;
      option.classList.toggle('selected', selected);
      option.setAttribute('aria-pressed', String(selected));
    });
    showToast(`${name} theme selected.`);
  });
  paletteMenu.append(button);
});
paletteButton.addEventListener('click', () => {
  const open = paletteMenu.hidden;
  paletteMenu.hidden = !open;
  paletteButton.setAttribute('aria-expanded', String(open));
});
document.addEventListener('click', event => {
  if (!event.target.closest('.palette-control')) {
    paletteMenu.hidden = true;
    paletteButton.setAttribute('aria-expanded', 'false');
  }
});
document.querySelector('#format-text').addEventListener('click', () => showToast('Select a card title to give it a little emphasis.'));
document.querySelector('#add-checklist').addEventListener('click', () => addCanvasCard('A little checklist', '☐ Make a note\n☐ Add one more thought'));
const tablePicker = document.querySelector('#table-picker');
const tableButton = document.querySelector('#add-table');
function openTablePicker() {
  const win = demoWindow.getBoundingClientRect();
  const rect = tableButton.getBoundingClientRect();
  const width = 214;
  tablePicker.hidden = false;
  const left = Math.max(8, Math.min(win.width - width - 8, rect.left - win.left + rect.width / 2 - width / 2));
  tablePicker.style.left = `${left}px`;
  tablePicker.style.top = `${rect.bottom - win.top + 6}px`;
  document.querySelector('#table-cols').focus({ preventScroll: true });
}
function closeTablePicker() { tablePicker.hidden = true; }
function insertTable(columns, rows) {
  const clamp = (value, min, max, fallback) => {
    const number = parseInt(value, 10);
    return Number.isFinite(number) ? Math.max(min, Math.min(max, number)) : fallback;
  };
  columns = clamp(columns, 1, 12, 3);
  rows = clamp(rows, 2, 20, 3);
  const offset = (nextCard++ % 4) * 4;
  const card = document.createElement('article');
  card.className = 'canvas-card card-table-card focused';
  card.style.left = `${19 + offset}%`;
  card.style.top = `${27 - offset}%`;
  const heading = document.createElement('h3');
  heading.contentEditable = 'true';
  heading.textContent = 'A table';
  const table = document.createElement('table');
  table.className = 'demo-table';
  for (let r = 0; r < rows; r++) {
    const tr = document.createElement('tr');
    for (let c = 0; c < columns; c++) {
      const cell = document.createElement(r === 0 ? 'th' : 'td');
      cell.contentEditable = 'true';
      cell.textContent = r === 0 ? `Column ${c + 1}` : '';
      tr.append(cell);
    }
    table.append(tr);
  }
  card.append(heading, table);
  card.addEventListener('pointerdown', startDrag);
  card.addEventListener('click', () => card.classList.add('focused'));
  canvasCards.append(card);
  cardCount++;
  notes[currentNote].cardCount = cardCount;
  notes[currentNote].detail = `Canvas · ${cardCount} cards`;
  renderNotes();
  closeTablePicker();
  showToast(`${columns} × ${rows} table added.`);
}
tableButton.addEventListener('click', () => {
  if (tablePicker.hidden) openTablePicker();
  else closeTablePicker();
});
document.querySelectorAll('.table-preset').forEach(button => {
  button.addEventListener('click', () => insertTable(button.dataset.columns, button.dataset.rows));
});
document.querySelector('#table-insert').addEventListener('click', () => {
  insertTable(document.querySelector('#table-cols').value, document.querySelector('#table-rows').value);
});
['#table-cols', '#table-rows'].forEach(selector => {
  document.querySelector(selector).addEventListener('keydown', event => {
    if (event.key === 'Enter') {
      event.preventDefault();
      insertTable(document.querySelector('#table-cols').value, document.querySelector('#table-rows').value);
    } else if (event.key === 'Escape') {
      closeTablePicker();
      tableButton.focus({ preventScroll: true });
    }
  });
});
document.addEventListener('click', event => {
  if (!tablePicker.hidden && !event.target.closest('#table-picker') && !event.target.closest('#add-table')) closeTablePicker();
});

/* Quick Switcher */
const switcher = document.querySelector('#demo-switcher');
const switcherInput = document.querySelector('#switcher-input');
const switcherResults = document.querySelector('#switcher-results');
let switcherMatches = [];
let switcherActive = 0;
function rankNotes(query) {
  const q = query.trim().toLowerCase();
  const candidates = notes.map((note, index) => ({ note, index })).filter(({ note }) => !note.locked);
  if (!q) return candidates;
  const score = title => {
    const text = title.toLowerCase();
    if (text === q) return 0;
    if (text.startsWith(q)) return 1;
    if (text.includes(q)) return 2;
    let at = 0;
    for (const char of q) {
      at = text.indexOf(char, at);
      if (at < 0) return 99;
      at += 1;
    }
    return 3;
  };
  return candidates.map(item => ({ ...item, score: score(item.note.title) })).filter(item => item.score < 99).sort((a, b) => a.score - b.score);
}
function renderSwitcher() {
  switcherMatches = rankNotes(switcherInput.value);
  switcherActive = Math.min(switcherActive, Math.max(0, switcherMatches.length - 1));
  switcherResults.innerHTML = '';
  if (!switcherMatches.length) {
    const empty = document.createElement('div');
    empty.className = 'switcher-result';
    empty.textContent = 'No notes found';
    switcherResults.append(empty);
    return;
  }
  switcherMatches.forEach(({ note, index }, position) => {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = `switcher-result${position === switcherActive ? ' active' : ''}`;
    button.innerHTML = `<strong>${escapeHTML(note.title)}</strong><small>${escapeHTML(note.detail)}</small>`;
    button.addEventListener('click', () => chooseSwitcher(index));
    switcherResults.append(button);
  });
}
function openSwitcher() {
  switcher.classList.add('open');
  switcherInput.value = '';
  switcherActive = 0;
  renderSwitcher();
  switcherInput.focus({ preventScroll: true });
}
function closeSwitcher() { switcher.classList.remove('open'); }
function chooseSwitcher(index) { closeSwitcher(); selectNote(index); }
switcherInput.addEventListener('input', () => { switcherActive = 0; renderSwitcher(); });
switcher.addEventListener('click', event => { if (event.target === switcher) closeSwitcher(); });
document.addEventListener('keydown', event => {
  const open = switcher.classList.contains('open');
  if (!open && event.key.toLowerCase() === 'o' && (event.metaKey || event.ctrlKey)) {
    event.preventDefault();
    openSwitcher();
    return;
  }
  if (!open) return;
  if (event.key === 'Escape') { event.preventDefault(); closeSwitcher(); }
  else if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
    event.preventDefault();
    if (!switcherMatches.length) return;
    switcherActive = (switcherActive + (event.key === 'ArrowDown' ? 1 : -1) + switcherMatches.length) % switcherMatches.length;
    renderSwitcher();
  } else if (event.key === 'Enter') {
    event.preventDefault();
    if (switcherMatches[switcherActive]) chooseSwitcher(switcherMatches[switcherActive].index);
  }
});

document.querySelector('#unlock-note').addEventListener('click', () => {
  const note = notes[currentNote];
  if (!note || !note.locked) return;
  note.locked = false;
  note.detail = 'Canvas · 1 card';
  document.querySelector('#locked-card').hidden = true;
  document.querySelector('#canvas-space').style.visibility = '';
  document.querySelector('.zoom-hud').style.visibility = '';
  renderNotes();
  renderCanvas(note);
  showToast('Private notes unlocked for this session.');
});
document.querySelector('#attach-file').addEventListener('click', () => showToast('Attachments can live right on a canvas card.'));

document.querySelector('#share-note').addEventListener('click', () => showToast('Your note is ready to share from Notesy.'));
window.addEventListener('resize', () => {
  renderArrows();
});
renderNotes();
renderCanvas();

const brewButton = document.querySelector('#copy-brew');
if (brewButton) {
  const brewLabel = brewButton.querySelector('#brew-copy-label');
  const brewText = brewButton.querySelector('.brew-text');
  let brewTimer = 0;

  const setBrewState = (label, copied) => {
    brewButton.classList.toggle('copied', copied === true);
    brewButton.classList.toggle('copy-failed', copied === false);
    brewLabel.textContent = label;
    clearTimeout(brewTimer);
    brewTimer = setTimeout(() => {
      brewButton.classList.remove('copied', 'copy-failed');
      brewLabel.textContent = 'COPY';
    }, copied === false ? 4000 : 1800);
  };

  const selectCommand = () => {
    const range = document.createRange();
    range.selectNodeContents(brewText);
    const selection = document.getSelection();
    selection.removeAllRanges();
    selection.addRange(range);
  };

  // Synchronous copy first: it runs inside the click itself, so Safari and
  // embedded webviews still treat it as a user action.
  const copyWithTextarea = (text) => {
    const field = document.createElement('textarea');
    field.value = text;
    field.setAttribute('readonly', '');
    field.setAttribute('aria-hidden', 'true');
    field.style.cssText = 'position:fixed;top:0;left:0;width:1px;height:1px;padding:0;border:0;opacity:0;';
    document.body.append(field);
    field.focus({ preventScroll: true });
    field.select();
    field.setSelectionRange(0, text.length);
    let copied = false;
    try {
      copied = document.execCommand('copy');
    } catch {
      copied = false;
    }
    field.remove();
    return copied;
  };

  brewButton.addEventListener('click', () => {
    const command = brewButton.dataset.command;
    if (copyWithTextarea(command)) {
      brewButton.focus({ preventScroll: true });
      setBrewState('COPIED', true);
      return;
    }
    const fallback = () => {
      selectCommand();
      setBrewState('PRESS ⌘C', false);
    };
    if (navigator.clipboard && window.isSecureContext) {
      navigator.clipboard.writeText(command).then(
        () => setBrewState('COPIED', true),
        fallback
      );
      return;
    }
    fallback();
  });
}
