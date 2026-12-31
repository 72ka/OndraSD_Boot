// Stránka OndraSD Boot: obrazovka Ondry, detail vybrané aplikace, seznam
// aplikací s hledáním, odkazy ke stažení. Data v KARTA (data.js).
'use strict';

const $ = (id) => document.getElementById(id);
const repoUrl = 'https://github.com/' + KARTA.repo;
const zipUrl = repoUrl + '/releases/latest/download/OndraSD_Boot.zip';

function velikost(b) {
  if (b < 1024) return b + ' B';
  return (b / 1024).toLocaleString('cs-CZ', { maximumFractionDigits: b < 10240 ? 1 : 0 }) + ' kB';
}
function pocetSlovem(n, jedna, dve, pet) {
  return n + ' ' + (n === 1 ? jedna : n >= 2 && n <= 4 ? dve : pet);
}

// ---------------------------------------------------------------- odkazy, meta
$('odkaz-repo').href = repoUrl;
$('odkaz-zip').href = zipUrl;
$('odkaz-zip2').href = zipUrl;
$('odkaz-contrib').href = repoUrl + '/blob/main/CONTRIBUTING.md';
$('odkaz-issues').href = repoUrl + '/issues';
{
  const pocet = KARTA.kategorie.reduce((s, k) => s + k.aplikace.length, 0);
  let t = pocetSlovem(pocet, 'aplikace', 'aplikace', 'aplikací') + ' v ' +
          pocetSlovem(KARTA.kategorie.length, 'kategorii', 'kategoriích', 'kategoriích');
  if (KARTA.datum) {
    const [r, m, d] = KARTA.datum.split('-').map(Number);
    t += ' · aktualizováno ' + d + '. ' + m + '. ' + r;
  }
  $('meta').textContent = t;
  $('verze-stranky').textContent = 'Nabídka OndraSD BOOT v' + KARTA.verze +
    (KARTA.commit ? ' · stav repozitáře ' + KARTA.commit : '');
}

// ---------------------------------------------------------------- detail
let uzivatel = false;
function ukazDetail(a, k) {
  $('d-kat').textContent = k.nazev;
  $('d-nazev').textContent = a.nazev;
  $('d-popis').textContent = a.popis || '(bez popisu)';
  $('d-soubor').textContent = k.adresar + '/' + a.soubor;
  $('d-velikost').textContent = velikost(a.velikost);
  const data = a.data.map((d) => d.adresar + '/ (' + pocetSlovem(d.souboru, 'soubor', 'soubory', 'souborů') +
                                 ', ' + velikost(d.velikost) + ')');
  if (a.dalsi) data.push(pocetSlovem(a.dalsi, 'další soubor', 'další soubory', 'dalších souborů') + ' vedle programu');
  $('d-data').textContent = data.join(', ');
  $('d-data').hidden = $('d-data-t').hidden = !data.length;
  $('d-zip').href = a.zip;
  $('d-zip').textContent = 'Stáhnout aplikaci (' + velikost(a.zipvelikost) + ')';
  $('d-zdroj').href = repoUrl + '/tree/main/' + a.slozka;
  // adresa odkazu na aplikaci, jen když vybral uživatel (ne při načtení)
  if (uzivatel) history.replaceState(null, '', '#' + k.adresar.replace(/^MENU\/?/, '') + '/' + a.soubor);
}

function zvyrazniDetail() {
  const d = $('detail');
  d.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
  d.classList.add('zvyraznit');
  setTimeout(() => d.classList.remove('zvyraznit'), 900);
  $('d-zip').focus({ preventScroll: true });
}

// ---------------------------------------------------------------- obrazovka
const canvas = $('obrazovka');
const obr = new Obrazovka(canvas);
const nab = new Nabidka(obr, KARTA, ukazDetail);

// odkaz na aplikaci: #HRY/BRUCELEE.BIN (kategorie Hlavní: #/ONDRAFM.BIN)
function zHashe() {
  const m = decodeURIComponent(location.hash.slice(1)).split('/');
  if (m.length !== 2) return false;
  const k = nab.kat.findIndex((k) => k.adresar.replace(/^MENU\/?/, '') === m[0]);
  if (k < 0) return false;
  const i = nab.kat[k].aplikace.findIndex((a) => a.soubor === m[1]);
  if (i < 0) return false;
  nab.k = k;
  const kat = nab.kat[k];
  kat.vyber = i;
  kat.horni = Math.max(0, Math.min(i - Math.floor(VIS / 2), kat.aplikace.length - VIS));
  return true;
}
zHashe();
nab.kresliVse();

function klavesa(k) {
  uzivatel = true;
  switch (k) {
    case 'ArrowUp': nab.nahoru(); return true;
    case 'ArrowDown': nab.dolu(); return true;
    case 'ArrowLeft': nab.vlevo(); return true;
    case 'ArrowRight': nab.vpravo(); return true;
    case 'Enter': case ' ': zvyrazniDetail(); return true;
  }
  return false;
}
canvas.addEventListener('keydown', (e) => {
  if (e.altKey || e.ctrlKey || e.metaKey) return;
  if (klavesa(e.key)) e.preventDefault();
});
canvas.addEventListener('click', (e) => {
  uzivatel = true;
  const r = canvas.getBoundingClientRect();
  const sl = Math.floor((e.clientX - r.left) / r.width * 40);
  const ra = Math.floor((e.clientY - r.top) / r.height * 256 / 12);
  if (nab.klik(sl, ra)) zvyrazniDetail();
});
for (const b of document.querySelectorAll('.ovladani button')) {
  b.addEventListener('click', () => klavesa(b.dataset.k));
}
// hodiny vpravo nahoře jako z RTC modulu
setInterval(() => { nab.hodiny(); obr.kresli(); }, 1000);

// ---------------------------------------------------------------- seznam
function vyberAplikaci(k, i) {
  uzivatel = true;
  nab.k = k;
  const kat = nab.kat[k];
  kat.vyber = i;
  if (i < kat.horni || i >= kat.horni + VIS) {
    kat.horni = Math.max(0, Math.min(i - Math.floor(VIS / 2), kat.aplikace.length - VIS));
  }
  nab.kresliVse();
  $('prohlizet').scrollIntoView({ behavior: 'smooth' });
  canvas.focus({ preventScroll: true });
}

function seznam() {
  const kam = $('tabulky');
  kam.textContent = '';
  KARTA.kategorie.forEach((k, ki) => {
    const sec = document.createElement('div');
    sec.className = 'kategorie';
    const h = document.createElement('h3');
    h.append(k.nazev + ' ');
    const sp = document.createElement('span');
    sp.textContent = '(' + k.aplikace.length + ')';
    h.append(sp);
    const obal = document.createElement('div');
    obal.className = 'tabulka-obal';
    const t = document.createElement('table');
    t.innerHTML = '<thead><tr><th>Název</th><th>Soubor</th><th class="popis-bunka">Popis</th></tr></thead>';
    const tb = document.createElement('tbody');
    k.aplikace.forEach((a, i) => {
      const tr = document.createElement('tr');
      tr.dataset.hledat = (a.nazev + ' ' + a.popis + ' ' + a.soubor).toLocaleLowerCase('cs');
      const td = (text, cls) => {
        const c = document.createElement('td');
        if (cls) c.className = cls;
        c.textContent = text;
        tr.append(c);
      };
      td(a.nazev);
      td(a.soubor, 'soubor');
      td(a.popis.split('\n')[0], 'popis-bunka');
      tr.tabIndex = 0;
      tr.addEventListener('click', () => vyberAplikaci(ki, i));
      tr.addEventListener('keydown', (e) => { if (e.key === 'Enter') vyberAplikaci(ki, i); });
      tb.append(tr);
    });
    t.append(tb);
    obal.append(t);
    sec.append(h, obal);
    kam.append(sec);
  });
  const nic = document.createElement('p');
  nic.className = 'nic';
  nic.id = 'nic';
  nic.hidden = true;
  nic.textContent = 'Nic nenalezeno.';
  kam.append(nic);
}
seznam();

$('hledat').addEventListener('input', (e) => {
  const q = e.target.value.trim().toLocaleLowerCase('cs');
  let celkem = 0;
  for (const sec of document.querySelectorAll('.kategorie')) {
    let n = 0;
    for (const tr of sec.querySelectorAll('tbody tr')) {
      const vidim = !q || tr.dataset.hledat.includes(q);
      tr.hidden = !vidim;
      if (vidim) n++;
    }
    sec.hidden = n === 0;
    celkem += n;
  }
  $('nic').hidden = celkem > 0;
});
