import * as core from './core.js';
import { load, save } from './store.js';

const $ = selector => document.querySelector(selector);
const main = $('#main'), nav = $('#nav'), sheet = $('#sheet'), toastBox = $('#toast');

let data, rates, persisted = true;
let today = core.localDayKey();
let month = core.monthStart(today), picked = today;

const settings = () => data.settings;
const language = () => settings().language ?? (navigator.language.startsWith('id') ? 'id' : 'en');
const t = (id, en) => (language() === 'id' ? id : en);
const locale = () => t('id-ID', 'en-US');
const currency = () => settings().currency ?? 'IDR';
const esc = value => String(value ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
const dateText = (day, options = { day: 'numeric', month: 'short', year: 'numeric' }) =>
  new Intl.DateTimeFormat(locale(), { ...options, timeZone: 'UTC' }).format(new Date(day + 'T12:00:00Z'));
const money = m => esc(core.formatMoney(m));
const totals = sums => esc(core.formatTotals(core.convertedTotals(sums, currency(), rates), currency()));
const subs = () => core.subscriptions(data);
const commonCurrencies = ['IDR', 'USD', 'EUR', 'SGD', 'GBP', 'JPY', 'AUD', 'MYR'];
const categories = () => ({
  entertainment: t('Hiburan', 'Entertainment'), music: t('Musik', 'Music'), ai: 'AI', productivity: t('Produktivitas', 'Productivity'),
  storage: t('Penyimpanan', 'Storage'), design: t('Desain', 'Design'), development: t('Pengembangan', 'Development'),
  education: t('Pendidikan', 'Education'), other: t('Lainnya', 'Other'),
});
const kinds = () => ({ debit: t('Kartu debit', 'Debit card'), credit: t('Kartu kredit', 'Credit card'), ewallet: t('Dompet digital', 'E-wallet'), other: t('Lainnya', 'Other') });
const statuses = () => ({ active: t('Aktif', 'Active'), trial: t('Percobaan gratis', 'Free trial'), paused: t('Dijeda', 'Paused'), cancelled: t('Berhenti', 'Stopped') });
const cycles = () => ({ 0: t('Mingguan', 'Weekly'), 1: t('Bulanan', 'Monthly'), 3: t('Per 3 bulan', 'Every 3 months'), 6: t('Per 6 bulan', 'Every 6 months'), '-1': t('Tahunan', 'Yearly') });

const pages = {
  summary: [() => t('Ringkasan', 'Summary'), 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z', summaryPage],
  calendar: [() => t('Kalender', 'Calendar'), 'M4 6h16v14H4zM4 10h16M8 3v5M16 3v5', calendarPage],
  history: [() => t('Riwayat', 'History'), 'M5 20V10M12 20V4M19 20v-7', historyPage],
  subscriptions: [() => t('Langganan', 'Subscriptions'), 'M9 6h11M9 12h11M9 18h11M4 6h1M4 12h1M4 18h1', subscriptionsPage],
  methods: [() => t('Metode', 'Methods'), 'M3 6h18v12H3zM3 10h18', methodsPage],
  settings: [() => t('Pengaturan', 'Settings'), 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M5 19l2-2M17 7l2-2', settingsPage],
};
const route = () => (location.hash.slice(1) in pages ? location.hash.slice(1) : 'summary');

// MARK: pieces

function badge(sub) {
  const logo = data.logos?.[sub.name];
  if (logo) return `<img class="badge" src="data:image/png;base64,${esc(logo)}" alt="">`;
  const hue = [...sub.name].reduce((sum, c) => sum + c.codePointAt(0) * 37, 0) % 360;
  return `<span class="badge" style="background:hsl(${hue} 55% 42%)" aria-hidden="true">${esc([...sub.name][0]?.toUpperCase())}</span>`;
}

const ref = c => `data-id="${esc(c.sub.id)}" data-day="${c.day}"`;
const card = rows => (rows.length ? `<div class="card">${rows.join('')}</div>` : '');

function chargeRow(c, { skippable = false } = {}) {
  const late = !c.paid && c.day < today;
  return `<div class="row">
    <input type="checkbox" data-do="paid" ${ref(c)} ${c.paid ? 'checked' : ''} aria-label="${esc(t('Lunas', 'Paid') + ': ' + c.sub.title)}">
    ${badge(c.sub)}
    <button class="grow open" data-do="edit" data-id="${esc(c.sub.id)}">${esc(c.sub.title)}<br>
      <span class="small ${late ? 'danger' : 'muted'}">${esc(dateText(c.day))} · ${esc(c.sub.method?.name ?? t('Tanpa metode', 'No method'))}${late ? ' · ' + esc(t('terlewat', 'overdue')) : ''}</span></button>
    <span class="amount">${money(c.money)}${skippable && !c.paid ? `<br><button class="link small" data-do="skip" ${ref(c)}>${esc(t('Lewati', 'Skip'))}</button>` : ''}</span>
  </div>`;
}

// MARK: pages

function summaryPage() {
  const list = subs(), since = data.trackingSince == null ? today : core.dayFromStored(data.trackingSince);
  const missed = core.overdue(list, since, today);
  const thisMonth = core.charges(list, core.monthStart(today), today).filter(c => !c.paid);
  const week = core.charges(list, today, core.addDays(today, 7)).filter(c => !c.paid);
  const next = core.charges(list, core.addDays(today, 1), core.addDays(today, 60)).filter(c => !c.paid).slice(0, 8);
  const yearly = core.yearlyTotals(list, today);
  const monthly = Object.fromEntries(Object.entries(yearly).map(([k, v]) => [k, v / 12]));
  const owed = [...missed, ...core.charges(list, core.monthStart(today), core.addDays(today, 30)).filter(c => !c.paid)];
  const warnings = core.shortfalls(owed, rates).map(s => `<p class="note danger">${esc(s.method.name)}: ${esc(t('saldo kurang', 'short by'))} ${money(s.missing)}</p>`);
  const budget = Number(settings().budget);
  const spent = core.convertedTotals(monthly, settings().budgetCurrency ?? currency(), rates);
  const over = budget > 0 && (spent[settings().budgetCurrency ?? currency()] ?? 0) > budget;
  const name = (settings().nickname ?? '').trim();
  const hour = new Date().getHours();
  const hello = hour < 11 ? t('Selamat pagi', 'Good morning') : hour < 15 ? t('Selamat siang', 'Good afternoon')
    : hour < 19 ? t('Selamat sore', 'Good evening') : t('Selamat malam', 'Good evening');
  const section = (title, rows) => (rows.length ? `<h2>${esc(title)}</h2>${card(rows)}` : '');
  return `<h1>${esc(hello)}${name ? ', ' + esc(name) : ''}</h1>
    <p class="muted">${esc(dateText(today, { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }))}</p>
    ${data.subscriptions.length ? '' : `<div class="note"><p>${esc(t('Data hanya disimpan di browser ini. Belum ada langganan.', 'Your data stays in this browser. No subscriptions yet.'))}</p>
      <button class="primary" data-do="edit">${esc(t('Tambah langganan', 'Add subscription'))}</button>
      <button data-do="import">${esc(t('Impor backup dari app Mac', 'Import a backup from the Mac app'))}</button></div>`}
    <div class="totals">
      <div><span class="muted">${esc(t('Disiapkan 7 hari', 'Due in 7 days'))}</span><strong>${totals(core.sumCharges(week))}</strong></div>
      <div><span class="muted">${esc(t('Per bulan', 'Per month'))}</span><strong>${totals(monthly)}</strong></div>
      <div><span class="muted">${esc(t('Per tahun', 'Per year'))}</span><strong>${totals(yearly)}</strong></div>
    </div>
    ${over ? `<p class="note danger">${esc(t('Melewati anggaran per bulan', 'Over your monthly budget'))} (${money({ amount: budget, currency: settings().budgetCurrency ?? currency() })})</p>` : ''}
    ${warnings.join('')}
    ${section(t('Belum dibayar', 'Unpaid'), [...missed, ...thisMonth].map(c => chargeRow(c, { skippable: true })))}
    ${section(t('Perlu disiapkan per metode (7 hari)', 'Needed per method (7 days)'), core.needsByMethod(week).map(n => `<div class="row">
      <span class="grow">${esc(n.method?.name ?? t('Tanpa metode', 'No method'))}<br><span class="small muted">${esc(t('sebelum', 'before'))} ${esc(dateText(n.firstDay))} · ${esc(n.names.join(', '))}</span></span>
      <span class="amount">${totals(n.totals)}</span></div>`))}
    ${section(t('Tagihan berikutnya', 'Upcoming charges'), next.map(c => chargeRow(c)))}`;
}

function calendarPage() {
  const first = month, weekday = (new Date(first + 'T12:00:00Z').getUTCDay() + 6) % 7; // Monday first
  const start = core.addDays(first, -weekday);
  const days = Array.from({ length: 42 }, (_, i) => core.addDays(start, i));
  const due = core.charges(subs(), days[0], days[41]);
  const heads = Array.from({ length: 7 }, (_, i) => `<span>${esc(dateText(core.addDays('2024-01-01', i), { weekday: 'short' }))}</span>`);
  const cells = days.map(day => {
    const here = due.filter(c => c.day === day);
    return `<button class="${day.slice(0, 7) === first.slice(0, 7) ? '' : 'other'} ${day === today ? 'today' : ''}" data-do="pick" data-day="${day}" aria-pressed="${day === picked}"
      aria-label="${esc(dateText(day) + (here.length ? ': ' + here.map(c => c.sub.title).join(', ') : ''))}">
      <span>${Number(day.slice(8))}</span>${here.slice(0, 2).map(c => `<small>${c.paid ? '✓ ' : ''}${esc(c.sub.name)}</small>`).join('')}${here.length > 2 ? `<small>+${here.length - 2}</small>` : ''}</button>`;
  });
  const chosen = due.filter(c => c.day === picked);
  return `<div class="head"><h1>${esc(dateText(first, { month: 'long', year: 'numeric' }))}</h1><span>
      <button data-do="month" data-step="-1" aria-label="${esc(t('Bulan sebelumnya', 'Previous month'))}">‹</button>
      <button data-do="month" data-step="0">${esc(t('Hari ini', 'Today'))}</button>
      <button data-do="month" data-step="1" aria-label="${esc(t('Bulan berikutnya', 'Next month'))}">›</button></span></div>
    <div class="calendar">${heads.join('')}${cells.join('')}</div>
    <h2>${esc(dateText(picked, { day: 'numeric', month: 'long' }))}</h2>
    ${card(chosen.map(c => chargeRow(c, { skippable: c.day <= today }))) || `<p class="muted">${esc(t('Tidak ada tagihan.', 'Nothing due.'))}</p>`}`;
}

function historyPage() {
  const paid = core.history(data);
  const months = [...new Set(paid.map(p => p.day.slice(0, 7)))];
  return `<h1>${esc(t('Riwayat', 'History'))}</h1>` + (months.map(key => {
    const here = paid.filter(p => p.day.startsWith(key));
    return `<h2>${esc(dateText(key + '-01', { month: 'long', year: 'numeric' }))} · ${totals(core.sumCharges(here))}</h2>
      ${card(here.map(p => `<div class="row">${badge(p.sub)}<span class="grow">${esc(p.sub.title)}<br><span class="small muted">${esc(dateText(p.day))}</span></span><span class="amount">${money(p.money)}</span></div>`))}`;
  }).join('') || `<p class="muted">${esc(t('Belum ada. Centang tagihan yang sudah dibayar.', 'Nothing yet. Tick the charges you have paid.'))}</p>`);
}

function subscriptionsPage() {
  const list = subs().sort((a, b) => a.title.localeCompare(b.title));
  const row = sub => {
    const next = core.nextCharge(sub, today);
    const detail = [sub.status === 'active' ? cycles()[sub.cycleMonths] ?? t(`Per ${sub.cycleMonths} bulan`, `Every ${sub.cycleMonths} months`) : statuses()[sub.status],
      next ? dateText(next) : null, sub.type === 'fixed' ? `${core.paymentNumber(sub, today)}/${sub.paymentCount}` : null,
      sub.members.length ? t('patungan', 'shared') : null].filter(Boolean).join(' · ');
    return `<div class="row">${badge(sub)}<button class="grow open" data-do="edit" data-id="${esc(sub.id)}">${esc(sub.title)}<br><span class="small muted">${esc(detail)}</span></button>
      <span class="amount">${money(core.myShare(sub))}</span></div>`;
  };
  return `<div class="head"><h1>${esc(t('Langganan', 'Subscriptions'))}</h1><button class="primary" data-do="edit">${esc(t('Tambah', 'Add'))}</button></div>
    ${card(list.map(row)) || `<p class="muted">${esc(t('Belum ada langganan.', 'No subscriptions yet.'))}</p>`}`;
}

function methodsPage() {
  const rows = data.methods.map(m => `<div class="row"><button class="grow open" data-do="method" data-id="${esc(m.id)}">${esc(m.name)}<br><span class="small muted">${esc(kinds()[m.kind] ?? m.kind)}</span></button>
    <span class="amount">${m.balance == null ? '' : money({ amount: m.balance, currency: m.balanceCurrency ?? 'IDR' })}</span></div>`);
  return `<div class="head"><h1>${esc(t('Metode bayar', 'Payment methods'))}</h1><button class="primary" data-do="method">${esc(t('Tambah', 'Add'))}</button></div>
    ${card(rows) || `<p class="muted">${esc(t('Kartu, rekening, atau dompet yang dipakai membayar.', 'The cards, accounts or wallets you pay with.'))}</p>`}
    <p class="small muted">${esc(t('Jangan isi nomor kartu. Cukup nama, misalnya "BCA Debit".', 'Never enter card numbers. A name is enough, such as "BCA Debit".'))}</p>`;
}

function settingsPage() {
  const s = settings();
  const setting = (title, detail, control) => `<div class="setting"><span>${esc(title)}${detail ? `<br><span class="small muted">${esc(detail)}</span>` : ''}</span><span>${control}</span></div>`;
  const select = (key, value, options, label) => `<select data-setting="${key}" aria-label="${esc(label)}">${options.map(([v, text]) => `<option value="${v}" ${v === value ? 'selected' : ''}>${esc(text)}</option>`).join('')}</select>`;
  const budgetCurrency = s.budgetCurrency ?? currency();
  return `<h1>${esc(t('Pengaturan', 'Settings'))}</h1>
    <h2>${esc(t('Umum', 'General'))}</h2><div class="card">
      ${setting(t('Nama panggilan', 'Nickname'), '', `<input data-setting="nickname" value="${esc(s.nickname)}" aria-label="${esc(t('Nama panggilan', 'Nickname'))}">`)}
      ${setting(t('Bahasa', 'Language'), '', select('language', language(), [['id', 'Bahasa Indonesia'], ['en', 'English']], t('Bahasa', 'Language')))}
      ${setting(t('Mata uang utama', 'Default currency'), '', select('currency', currency(), commonCurrencies.map(c => [c, c]), t('Mata uang utama', 'Default currency')))}
      ${setting(t('Anggaran per bulan', 'Monthly budget') + ` (${budgetCurrency})`, '', `<input data-setting="budget" inputmode="decimal" value="${s.budget ? esc(core.formatNumber(Number(s.budget), budgetCurrency)) : ''}" aria-label="${esc(t('Anggaran', 'Budget'))}">`)}
      ${setting(t('Perbarui kurs otomatis', 'Update exchange rates'), (rates ? t('Kurs ', 'Rates of ') + dateText(rates.date) + '. ' : '') + t('Dari frankfurter.dev, tanpa mengirim data kamu.', 'From frankfurter.dev, without sending your data.'),
        `<input type="checkbox" data-setting="autoRates" ${s.autoRates === false ? '' : 'checked'} aria-label="${esc(t('Perbarui kurs otomatis', 'Update exchange rates'))}">`)}
    </div>
    <h2>Data</h2><div class="card">
      ${setting(t('Backup', 'Back up'), t('File yang sama dipakai app Mac.', 'The same file the Mac app uses.'), `<button data-do="export">${esc(t('Simpan…', 'Save…'))}</button>`)}
      ${setting(t('Impor backup', 'Import a backup'), t('Mengganti data di browser ini.', 'Replaces the data in this browser.'), `<button data-do="import">${esc(t('Pilih file…', 'Choose file…'))}</button>`)}
      ${setting(t('Ekspor kalender', 'Export calendar'), t('File .ics untuk 12 bulan ke depan.', 'An .ics file for the next 12 months.'), `<button data-do="ics">${esc(t('Unduh', 'Download'))}</button>`)}
    </div>
    <p class="note small">${esc(t('Data hanya ada di browser ini. Menghapus data situs akan menghapusnya, jadi simpan backup sesekali.', 'Your data exists only in this browser. Clearing site data removes it, so save a backup now and then.'))}
      ${persisted ? '' : ' ' + esc(t('Browser ini belum menjamin data disimpan permanen.', 'This browser has not promised to keep it.'))}</p>`;
}

// MARK: drawing and saving

function render() {
  const current = route();
  document.documentElement.lang = language();
  nav.innerHTML = Object.entries(pages).map(([key, [title, path]]) =>
    `<a href="#${key}" ${key === current ? 'aria-current="page"' : ''}><svg viewBox="0 0 24 24" aria-hidden="true"><path d="${path}"/></svg><span>${esc(title())}</span></a>`).join('');
  main.innerHTML = `<div>${pages[current][2]()}</div>`;
}

async function commit() {
  render();
  try {
    await save('data', data);
  } catch (error) {
    alert(t('Gagal menyimpan. Simpan backup sekarang agar perubahan tidak hilang.', 'Could not save. Save a backup now so nothing is lost.') + '\n' + error);
  }
}

let toastTimer;
function toast(text, undo) {
  clearTimeout(toastTimer);
  toastBox.innerHTML = `<span>${esc(text)}</span>${undo ? `<button class="link">${esc(t('Urungkan', 'Undo'))}</button>` : ''}`;
  toastBox.hidden = false;
  const button = toastBox.querySelector('button');
  if (button) button.onclick = () => { toastBox.hidden = true; undo(); };
  toastTimer = setTimeout(() => { toastBox.hidden = true; }, 10000);
}

function download(name, type, content) {
  const link = document.createElement('a');
  link.href = URL.createObjectURL(new Blob([content], { type }));
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 1000);
}

// MARK: forms

const field = (label, control) => `<label class="field"><span>${esc(label)}</span>${control}</label>`;
const options = (list, value) => list.map(([v, text]) => `<option value="${esc(v)}" ${String(v) === String(value) ? 'selected' : ''}>${esc(text)}</option>`).join('');
const buttons = removable => `<div class="actions">${removable ? `<button type="button" class="left danger" data-do="remove">${esc(t('Hapus', 'Delete'))}</button>` : ''}
  <button type="button" data-do="close">${esc(t('Batal', 'Cancel'))}</button><button class="primary">${esc(t('Simpan', 'Save'))}</button></div>`;

function openSheet(html, onSubmit, onRemove) {
  sheet.innerHTML = `<form method="dialog">${html}</form>`;
  const form = sheet.querySelector('form');
  form.onsubmit = event => {
    event.preventDefault();
    if (onSubmit(Object.fromEntries(new FormData(form)), form) !== false) sheet.close();
  };
  form.onclick = event => {
    const action = event.target.closest('[data-do]')?.dataset.do;
    if (action === 'close') sheet.close();
    if (action === 'remove') { sheet.close(); onRemove(); }
  };
  sheet.showModal();
  return form;
}

function amountOrComplain(input, unit) {
  const value = core.parseAmount(input.value, unit);
  input.setCustomValidity(value === null ? t('Tulis angka yang benar.', 'Enter a valid amount.') : '');
  if (value === null) input.reportValidity();
  return value;
}

function editSubscription(id) {
  const record = data.subscriptions.find(s => s.id === id);
  const sub = record ? core.info(record, data.methods) : { ...core.newSubscription(today), currency: currency() };
  const cycleList = Object.entries(cycles());
  if (!cycleList.some(([v]) => Number(v) === sub.cycleMonths)) cycleList.push([sub.cycleMonths, t(`Per ${sub.cycleMonths} bulan`, `Every ${sub.cycleMonths} months`)]);
  const form = openSheet(`<h2>${esc(record ? t('Ubah langganan', 'Edit subscription') : t('Tambah langganan', 'Add subscription'))}</h2>
    ${field(t('Nama layanan', 'Service'), `<input name="name" required value="${esc(sub.name)}">`)}
    ${field(t('Label akun', 'Account label'), `<input name="account" value="${esc(sub.account)}" placeholder="${esc(t('opsional', 'optional'))}">`)}
    ${field(t('Harga', 'Price'), `<input name="price" inputmode="decimal" required value="${record ? esc(core.formatNumber(sub.price, sub.currency)) : ''}">`)}
    ${field(t('Mata uang', 'Currency'), `<select name="currency">${options([...new Set([...commonCurrencies, sub.currency])].map(c => [c, c]), sub.currency)}</select>`)}
    ${sub.currency !== 'IDR' && sub.idrEstimate != null ? field(t('Perkiraan rupiah', 'Rupiah estimate'), `<input name="estimate" inputmode="decimal" value="${esc(core.formatNumber(sub.idrEstimate, 'IDR'))}">`) : ''}
    ${field(t('Jenis', 'Type'), `<select name="type">${options([['recurring', t('Berulang', 'Recurring')], ['fixed', t('Cicilan', 'Installments')], ['one-time', t('Sekali bayar', 'One-time')]], sub.type)}</select>`)}
    ${field(t('Siklus', 'Cycle'), `<select name="cycle">${options(cycleList, sub.cycleMonths)}</select>`)}
    ${field(t('Jumlah cicilan', 'Installments'), `<input name="count" type="number" min="1" max="600" value="${sub.paymentCount || 12}">`)}
    ${field(t('Tanggal tagihan pertama', 'First charge'), `<input name="anchor" type="date" required value="${sub.anchor}">`)}
    ${field(t('Metode bayar', 'Payment method'), `<select name="methodID">${options([['', t('Tanpa metode', 'No method')], ...data.methods.map(m => [m.id, m.name])], sub.methodID ?? '')}</select>`)}
    ${field(t('Kategori', 'Category'), `<select name="category">${options([['', '—'], ...Object.entries(categories()), ...(sub.category && !categories()[sub.category] ? [[sub.category, sub.category]] : [])], sub.category)}</select>`)}
    ${field('Status', `<select name="status">${options(Object.entries(statuses()), sub.status)}</select>`)}
    ${field(t('Percobaan berakhir', 'Trial ends'), `<input name="trialEnd" type="date" value="${sub.trialEnd ?? core.addDays(today, 7)}">`)}
    ${field(t('Catatan', 'Notes'), `<textarea name="notes" rows="2">${esc(sub.notes)}</textarea>`)}
    ${field(t('Link berhenti langganan', 'Cancel link'), `<input name="cancelURL" type="url" value="${esc(sub.cancelURL)}">`)}
    ${record ? field(t('Harga baru mulai hari ini', 'New price starts today'), '<input name="keep" type="checkbox" checked>') : ''}
    ${record?.cancelURL && /^https?:/i.test(record.cancelURL) ? `<p><a href="${esc(record.cancelURL)}" target="_blank" rel="noopener noreferrer">${esc(t('Buka link berhenti', 'Open cancel link'))}</a></p>` : ''}
    ${sub.skippedDays?.size ? field(t(`Kembalikan ${sub.skippedDays.size} tagihan dilewati`, `Bring back ${sub.skippedDays.size} skipped`), '<input name="unskip" type="checkbox">') : ''}
    ${buttons(Boolean(record))}`,
  (values, element) => {
    const price = amountOrComplain(element.elements.price, values.currency);
    if (price === null) return false;
    const fixed = values.type === 'fixed';
    const saved = core.saveSubscription(data, {
      ...sub, id: record?.id ?? null, name: values.name.trim(), account: values.account.trim(), price, currency: values.currency,
      idrEstimate: values.currency !== 'IDR' && values.estimate != null ? core.parseAmount(values.estimate, 'IDR') : null,
      type: values.type, cycleMonths: Number(values.cycle), paymentCount: fixed ? Math.max(1, Number(values.count) || 1) : 0,
      anchor: values.anchor, methodID: values.methodID || null, category: values.category, status: values.status,
      trialEnd: values.status === 'trial' ? values.trialEnd || today : null, notes: values.notes, cancelURL: values.cancelURL,
    }, { keepOldPrice: values.keep === 'on', today });
    if (values.unskip === 'on') data.subscriptions.find(s => s.id === saved).skippedDays = [];
    commit();
  },
  () => {
    const removed = core.deleteSubscription(data, record.id);
    commit();
    toast(t(`${removed.name} dihapus`, `${removed.name} deleted`), () => { data.subscriptions.push(removed); commit(); });
  });
  // Only the fields that apply are shown.
  const show = () => {
    const el = form.elements;
    el.count.closest('.field').hidden = el.type.value !== 'fixed';
    el.cycle.closest('.field').hidden = el.type.value === 'one-time';
    el.trialEnd.closest('.field').hidden = el.status.value !== 'trial';
  };
  // The typed price keeps its value when the currency, and with it the separators, changes.
  let unit = sub.currency;
  form.onchange = () => {
    const value = core.parseAmount(form.elements.price.value, unit);
    unit = form.elements.currency.value;
    if (value !== null) form.elements.price.value = core.formatNumber(value, unit);
    form.elements.price.setCustomValidity('');
    show();
  };
  form.oninput = event => event.target.setCustomValidity?.('');
  show();
}

function editMethod(id) {
  const method = data.methods.find(m => m.id === id);
  const unit = method?.balanceCurrency ?? currency();
  openSheet(`<h2>${esc(method ? t('Ubah metode', 'Edit method') : t('Tambah metode', 'Add method'))}</h2>
    ${field(t('Nama', 'Name'), `<input name="name" required value="${esc(method?.name)}" placeholder="BCA Debit">`)}
    ${field(t('Jenis', 'Kind'), `<select name="kind">${options(Object.entries(kinds()), method?.kind ?? 'debit')}</select>`)}
    ${field(t('Saldo', 'Balance'), `<input name="balance" inputmode="decimal" value="${method?.balance != null ? esc(core.formatNumber(method.balance, unit)) : ''}" placeholder="${esc(t('opsional', 'optional'))}">`)}
    ${field(t('Mata uang saldo', 'Balance currency'), `<select name="unit">${options(commonCurrencies.map(c => [c, c]), unit)}</select>`)}
    ${buttons(Boolean(method))}`,
  (values, element) => {
    let balance = null;
    if (values.balance.trim()) {
      balance = amountOrComplain(element.elements.balance, values.unit);
      if (balance === null) return false;
    }
    core.saveMethod(data, { id: method?.id, name: values.name.trim(), kind: values.kind, balance, balanceCurrency: values.unit, network: method?.network });
    commit();
  },
  () => {
    const before = structuredClone(data);
    core.deleteMethod(data, method.id);
    commit();
    toast(t(`${method.name} dihapus`, `${method.name} deleted`), () => { data = before; commit(); });
  });
}

// MARK: events

const actions = {
  edit: el => editSubscription(el.dataset.id),
  method: el => editMethod(el.dataset.id),
  skip: el => {
    const { id, day } = el.dataset;
    if (!core.skip(data, id, day)) return;
    commit();
    const name = data.subscriptions.find(s => s.id === id).name;
    toast(t(`${name} dilewati`, `${name} skipped`), () => { core.unskip(data, id, day); commit(); });
  },
  month: el => {
    const step = Number(el.dataset.step);
    month = step ? core.addMonths(month, step) : core.monthStart(today);
    picked = step ? month : today;
    render();
  },
  pick: el => { picked = el.dataset.day; render(); },
  export: () => download(`langganan-backup-${today}.json`, 'application/json', JSON.stringify(data, null, 2)),
  ics: () => download('langganan.ics', 'text/calendar', core.calendarFile(subs(), today)),
  import: () => $('#file').click(),
};

main.addEventListener('click', event => {
  const el = event.target.closest('[data-do]');
  if (el && el.dataset.do !== 'paid') actions[el.dataset.do]?.(el);
});

main.addEventListener('change', event => {
  const el = event.target;
  if (el.dataset.do === 'paid') {
    core.setPaid(data, el.dataset.id, el.dataset.day, el.checked, rates);
    commit();
    return;
  }
  const key = el.dataset.setting;
  if (!key) return;
  if (key === 'autoRates') settings().autoRates = el.checked;
  else if (key === 'budget') {
    const unit = settings().budgetCurrency ?? currency();
    const value = core.parseAmount(el.value, unit);
    if (value > 0) Object.assign(settings(), { budget: String(value), budgetCurrency: unit });
    else delete settings().budget;
  } else settings()[key] = el.value;
  commit();
  if (key === 'autoRates') updateRates();
});

$('#file').addEventListener('change', async event => {
  const file = event.target.files[0];
  event.target.value = '';
  if (!file) return;
  let incoming;
  try {
    incoming = core.readBackup(await file.text());
  } catch (error) {
    alert(t('File backup tidak bisa dibaca', 'Could not read the backup file') + ': ' + error.message);
    return;
  }
  const question = t(`Ganti data di browser ini dengan ${incoming.subscriptions.length} langganan dan ${incoming.methods.length} metode bayar dari file?`,
    `Replace the data in this browser with ${incoming.subscriptions.length} subscriptions and ${incoming.methods.length} payment methods from the file?`);
  if (data.subscriptions.length + data.methods.length > 0 && !confirm(question)) return;
  const before = data;
  data = incoming;
  core.expireTrials(data, today);
  commit();
  toast(t('Backup diimpor', 'Backup imported'), () => { data = before; commit(); });
});

window.addEventListener('hashchange', () => { render(); window.scrollTo(0, 0); });
// A tab left open overnight has to move to the new day.
document.addEventListener('visibilitychange', () => {
  if (document.hidden || !data) return;
  today = core.localDayKey();
  if (core.expireTrials(data, today)) commit();
  else if (!sheet.open) render();
});

async function updateRates() {
  if (settings().autoRates === false) return;
  const cached = await load('rates').catch(() => null);
  if (cached) { rates = cached.rates; render(); }
  if (cached?.fetched === today) return;
  try {
    const response = await fetch('https://api.frankfurter.dev/v1/latest?base=USD');
    const fresh = await response.json();
    if (!response.ok || !fresh.rates) return;
    rates = fresh;
    await save('rates', { rates, fetched: today });
    render();
  } catch { /* Offline: the last rates stay. */ }
}

async function start() {
  try {
    data = (await load('data')) ?? core.emptyData(today);
  } catch (error) {
    // Never start empty over data that could not be read: the next save would replace it.
    main.textContent = `Could not open the saved data. Reload the page. (${error})`;
    return;
  }
  persisted = (await navigator.storage?.persist?.().catch(() => false)) ?? false;
  if (core.expireTrials(data, today)) await save('data', data);
  render();
  updateRates();
  if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js');
}

start();
