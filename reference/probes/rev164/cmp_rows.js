// trace: argv[2] = md path, argv[3] = data.js path; last 3 md table rows vs last 3 MISS_ROWS entries.
// controls: an older row pair (index -4) must also compare equal; a deliberately altered cell must differ.
const fs = require('fs');
const md = fs.readFileSync(process.argv[2], 'utf8').split(/\r?\n/).filter(l => l.startsWith('| ') && !l.startsWith('| Class') && !l.startsWith('|---'));
const src = fs.readFileSync(process.argv[3], 'utf8');
const rows = require('vm').runInNewContext(src + '\n;MISS_ROWS', {});
function unhtml(s) {
  return s.replace(/<code>/g, '`').replace(/<\/code>/g, '`').replace(/<[^>]+>/g, '')
    .replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&')
    .replace(/&rsquo;/g, "'").replace(/&ldquo;|&rdquo;/g, '"').replace(/&mdash;/g, '—').trim();
}
function cellsJs(r) { return [...r.matchAll(/<td>([\s\S]*?)<\/td>/g)].map(x => unhtml(x[1]).replace(/\s+/g, ' ')); }
function cellsMd(l) { return l.slice(2, -2).split(' | ').map(c => c.trim().replace(/\s+/g, ' ')); }
for (const k of [-4, -3, -2, -1]) {
  const a = cellsMd(md[md.length + k]);
  const b = cellsJs(rows[rows.length + k]);
  let same = a.length === b.length;
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    if (a[i] !== b[i]) { same = false; console.log(`row ${k} cell ${i} differs:\nMD: ${a[i]}\nJS: ${b[i]}`); }
  }
  console.log(`row ${k}: ${same ? 'EQUAL' : 'DIFFERENT'} (${a.length} md cells, ${b.length} js cells)`);
}
const alt = cellsMd(md[md.length - 1]); alt[0] += 'X';
console.log('control altered equal? ' + (alt[0] === cellsJs(rows[rows.length - 1])[0]));
