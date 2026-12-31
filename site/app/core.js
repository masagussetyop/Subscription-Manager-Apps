// Billing rules and data for the web app. The data has the same shape as the Mac app's backup file,
// so exporting and importing lose nothing. Mirrors Sources/SubscriptionCore; web-tests checks they agree.
// Days are "YYYY-MM-DD" text throughout, so a time zone can never move one.

const APPLE_EPOCH = 978307200; // Swift dates count seconds from 2001-01-01.
const pad = n => String(n).padStart(2, '0');
const parts = day => day.split('-').map(Number);
const utc = (y, m, d) => new Date(Date.UTC(y, m - 1, d, 12));
const fromUTC = date => date.toISOString().slice(0, 10);

export const localDayKey = (date = new Date()) => `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
export const addDays = (day, n) => { const [y, m, d] = parts(day); return fromUTC(utc(y, m, d + n)); };
export const addMonths = (day, n) => {
  const [y, m, d] = parts(day);
  const last = utc(y, m + n + 1, 0).getUTCDate();
  return fromUTC(utc(y, m + n, Math.min(d, last)));
};
export const monthStart = day => day.slice(0, 8) + '01';
export const monthEnd = day => addDays(addMonths(monthStart(day), 1), -1);
export const daysBetween = (a, b) => Math.round((Date.parse(b) - Date.parse(a)) / 86400000);

export function dayFromStored(seconds) {
  const date = new Date((seconds + APPLE_EPOCH) * 1000);
  const isNoon = (((seconds + APPLE_EPOCH) % 86400) + 86400) % 86400 === 43200;
  return isNoon ? fromUTC(date) : localDayKey(date);
}
export function storedFromDay(day) {
  const [y, m, d] = parts(day);
  return utc(y, m, d).getTime() / 1000 - APPLE_EPOCH;
}
export const now = () => Date.now() / 1000 - APPLE_EPOCH;

const decimals = currency => (currency === 'IDR' || currency === 'JPY' ? 0 : 2);
const round = (value, places, mode = Math.round) => mode(value * 10 ** places + (mode === Math.floor ? 1e-7 : 0)) / 10 ** places;
export const addMoney = (a, b) => Math.round((a + b) * 100) / 100;

export const newID = () => crypto.randomUUID().toUpperCase();

// MARK: reading the data

export const emptyData = (today = localDayKey()) =>
  ({ version: 1, trackingSince: storedFromDay(today), methods: [], subscriptions: [], logos: {}, settings: {} });

export function readBackup(text) {
  let data;
  try { data = JSON.parse(text); } catch { throw new Error('not a backup file'); }
  if (!Array.isArray(data?.methods) || !Array.isArray(data?.subscriptions) || typeof data.version !== 'number') {
    throw new Error('not a backup file');
  }
  if (data.version > 1) throw new Error('made by a newer version of the app');
  for (const s of data.subscriptions) {
    if (typeof s.id !== 'string' || typeof s.name !== 'string' || typeof s.anchor !== 'number') throw new Error('not a backup file');
    s.paidDays ??= [];
  }
  data.settings ??= {};
  data.logos ??= {};
  return data;
}

const decode64 = text => new TextDecoder().decode(Uint8Array.from(atob(text), c => c.charCodeAt(0)));

function membersOf(record) {
  if (!record.membersData) return [];
  try {
    return JSON.parse(decode64(record.membersData)).map(m => ({ ...m, since: dayFromStored(m.since) }));
  } catch { return []; }
}

const moneyEntries = list => (list ?? []).flatMap(entry => {
  const [key, amount, currency] = entry.split(/[= ]/);
  return currency ? [{ key, money: { amount: Number(amount), currency } }] : [];
});

export function info(record, methods = []) {
  const stopped = record.status === 'paused' || record.status === 'cancelled';
  const account = (record.account ?? '').trim();
  return {
    id: record.id, name: record.name, account: record.account ?? '',
    title: account ? `${record.name} · ${account}` : record.name,
    price: record.price, currency: record.currency, idrEstimate: record.idrEstimate ?? null,
    cycleMonths: record.cycleMonths, anchor: dayFromStored(record.anchor),
    methodID: record.methodID ?? null, method: methods.find(m => m.id === record.methodID) ?? null,
    category: record.category ?? '', status: record.status, type: record.type || 'recurring',
    paymentCount: record.paymentCount ?? 0,
    trialEnd: record.trialEnd == null ? null : dayFromStored(record.trialEnd),
    notes: record.notes ?? '', cancelURL: record.cancelURL ?? '', owner: record.owner ?? '',
    paidDays: new Set(record.paidDays), skippedDays: new Set(record.skippedDays ?? []),
    pauses: (record.pauses ?? []).map(p => p.split('|')).filter(p => p.length === 2).map(([from, to]) => ({ from, to })),
    oldPrices: moneyEntries(record.oldPrices).map(e => ({ until: e.key, money: e.money })),
    stoppedOn: stopped ? record.pausedOn ?? '' : '',
    trackedFrom: record.createdAt == null ? null : dayFromStored(record.createdAt),
    members: membersOf(record),
  };
}

export const subscriptions = data => data.subscriptions.map(s => info(s, data.methods));

// MARK: billing

const owes = (sub, day) =>
  sub.paidDays.has(day) || (!sub.skippedDays.has(day) && !sub.pauses.some(p => day >= p.from && day < p.to));

/** What to read billing days from, and the last one that can be asked for; null when nothing is owed. */
function asBilled(sub) {
  if (sub.status !== 'paused' && sub.status !== 'cancelled') return { sub, last: '9999-12-31' };
  if (!(sub.stoppedOn > (sub.trackedFrom ?? '')) || parts(sub.stoppedOn).length !== 3) return null;
  return { sub: { ...sub, status: 'active' }, last: addDays(sub.stoppedOn, -1) };
}

const step = sub => (sub.cycleMonths === 0 ? { days: 7 } : { months: sub.cycleMonths < 0 ? 12 : Math.max(sub.cycleMonths, 1) });
const advance = (base, s, k) => (s.days ? addDays(base, s.days * k) : addMonths(base, s.months * k));
const firstDay = sub => (sub.status === 'trial' ? sub.trialEnd ?? sub.anchor : sub.anchor);

export function nextCharge(sub, onOrAfter) {
  if (sub.status !== 'active' && sub.status !== 'trial') return null;
  const base = firstDay(sub);
  if (base >= onOrAfter) return base;
  if (sub.type === 'one-time') return null;
  const s = step(sub);
  // A paused billing day does not use up a payment of a fixed one.
  let limit = Infinity;
  if (sub.type === 'fixed') {
    let counted = 0;
    limit = 0;
    while (counted < Math.max(sub.paymentCount, 1) && limit < 5000) {
      if (owes(sub, advance(base, s, limit))) counted++;
      limit++;
    }
  }
  const [by, bm] = parts(base), [ty, tm] = parts(onOrAfter);
  const elapsed = s.days ? daysBetween(base, onOrAfter) / s.days : ((ty - by) * 12 + tm - bm) / s.months;
  // Counted from the anchor each time, so a 31st never drifts to the 28th.
  for (let k = Math.max(1, Math.floor(elapsed) - 1); k < limit; k++) {
    const day = advance(base, s, k);
    if (day >= onOrAfter) return day;
  }
  return null;
}

/** Which payment of a fixed one has been reached. */
export function paymentNumber(sub, today) {
  const source = asBilled(sub);
  if (!source) return Math.min(sub.paidDays.size, sub.paymentCount);
  let cursor = firstDay(sub), count = 0;
  const until = today < source.last ? today : source.last;
  while (count < sub.paymentCount) {
    const day = nextCharge(source.sub, cursor);
    if (!day || day > until) break;
    if (owes(sub, day)) count++;
    cursor = addDays(day, 1);
  }
  return count;
}

export const effectiveMoney = sub =>
  (sub.currency !== 'IDR' && sub.idrEstimate != null
    ? { amount: sub.idrEstimate, currency: 'IDR' }
    : { amount: sub.price, currency: sub.currency });

export function billed(sub, day) {
  const old = sub.oldPrices.filter(p => day < p.until).sort((a, b) => a.until.localeCompare(b.until))[0];
  return old ? old.money : effectiveMoney(sub);
}

const byDayThenTitle = (a, b) =>
  a.day.localeCompare(b.day) || (a.sub.title.toLowerCase() < b.sub.title.toLowerCase() ? -1 : a.sub.title.toLowerCase() > b.sub.title.toLowerCase() ? 1 : 0);

export function charges(subs, from, through) {
  const result = [];
  for (const sub of subs) {
    const source = asBilled(sub);
    if (!source) continue;
    const end = through < source.last ? through : source.last;
    for (let cursor = from, day; (day = nextCharge(source.sub, cursor)) && day <= end; cursor = addDays(day, 1)) {
      if (owes(sub, day)) result.push({ sub, day, money: billed(sub, day), paid: sub.paidDays.has(day) });
    }
  }
  return result.sort(byDayThenTitle);
}

/** Unticked charges from earlier months. Nothing before tracking began counts. */
export function overdue(subs, since, today) {
  const last = addDays(monthStart(today), -1);
  return subs.flatMap(sub => {
    const added = sub.trackedFrom ? monthStart(sub.trackedFrom) : since;
    return charges([sub], added > since ? added : since, last);
  }).filter(c => !c.paid).sort(byDayThenTitle);
}

/** Each person's part of one bill. Fixed amounts come off first; the rest is split evenly with me. */
export function shares(sub, bill = effectiveMoney(sub)) {
  const same = bill.currency === effectiveMoney(sub).currency;
  const amounts = sub.members.map(m => (same ? m.amount ?? null : null));
  const fixed = amounts.reduce((sum, a) => sum + (a ?? 0), 0);
  const even = amounts.filter(a => a === null).length;
  const each = round(Math.max(0, bill.amount - fixed) / (even + 1), decimals(bill.currency), Math.floor);
  return sub.members.map((member, i) => ({ member, amount: amounts[i] ?? each }));
}

export function myShare(sub) {
  const bill = effectiveMoney(sub);
  return { amount: Math.max(0, addMoney(bill.amount, -shares(sub).reduce((sum, s) => sum + s.amount, 0))), currency: bill.currency };
}

export function yearlyTotals(subs, today) {
  const totals = {};
  for (const sub of subs) {
    if ((sub.status !== 'active' && sub.status !== 'trial') || sub.type === 'one-time') continue;
    if (sub.type === 'fixed' && !nextCharge(sub, today)) continue;
    const money = myShare(sub);
    const perYear = sub.cycleMonths === 0 ? 52 : sub.cycleMonths < 0 ? 1 : 12 / Math.max(sub.cycleMonths, 1);
    totals[money.currency] = (totals[money.currency] ?? 0) + money.amount * perYear;
  }
  return totals;
}

export function convert(money, to, rates) {
  if (money.currency === to) return money;
  const rate = code => (rates ? (code === rates.base ? 1 : rates.rates[code]) : undefined);
  const from = rate(money.currency), target = rate(to);
  if (!(from > 0) || target == null) return null;
  return { amount: round((money.amount * target) / from, decimals(to)), currency: to };
}

export function convertedTotals(totals, to, rates) {
  const result = {};
  for (const [currency, amount] of Object.entries(totals)) {
    const money = convert({ amount, currency }, to, rates) ?? { amount, currency };
    result[money.currency] = (result[money.currency] ?? 0) + money.amount;
  }
  return result;
}

export function sumCharges(list) {
  const totals = {};
  for (const c of list) totals[c.money.currency] = addMoney(totals[c.money.currency] ?? 0, c.money.amount);
  return totals;
}

export function needsByMethod(list) {
  const needs = new Map();
  for (const c of list) {
    const key = c.sub.method?.id ?? '';
    const need = needs.get(key) ?? { method: c.sub.method, totals: {}, firstDay: c.day, names: [] };
    need.totals[c.money.currency] = addMoney(need.totals[c.money.currency] ?? 0, c.money.amount);
    if (c.day < need.firstDay) need.firstDay = c.day;
    if (!need.names.includes(c.sub.title)) need.names.push(c.sub.title);
    needs.set(key, need);
  }
  return [...needs.values()].sort((a, b) => a.firstDay.localeCompare(b.firstDay) || (a.method?.name ?? '').localeCompare(b.method?.name ?? ''));
}

/** Methods whose known balance does not cover these charges. A charge without a rate is left out, not guessed. */
export function shortfalls(list, rates) {
  return needsByMethod(list).flatMap(({ method, totals }) => {
    if (method?.balance == null) return [];
    const currency = method.balanceCurrency ?? 'IDR';
    const total = Object.entries(totals).reduce((sum, [c, amount]) => sum + (convert({ amount, currency: c }, currency, rates)?.amount ?? 0), 0);
    return total > method.balance ? [{ method, missing: { amount: addMoney(total, -method.balance), currency } }] : [];
  });
}

// MARK: changing the data

const find = (data, id) => data.subscriptions.find(s => s.id === id);

export function setPaid(data, id, day, paid, rates) {
  const record = find(data, id);
  if (!record || record.paidDays.includes(day) === paid) return;
  const money = billed(info(record), day);
  record.paidDays = record.paidDays.filter(d => d !== day);
  record.paidAmounts = (record.paidAmounts ?? []).filter(e => !e.startsWith(day + '='));
  if (paid) {
    record.paidDays.push(day);
    record.paidAmounts.push(`${day}=${money.amount} ${money.currency}`);
  }
  const method = data.methods.find(m => m.id === record.methodID);
  if (method?.balance == null) return;
  record.deducted ??= [];
  if (paid) {
    const value = convert(money, method.balanceCurrency ?? 'IDR', rates)?.amount;
    if (value == null) return;
    method.balance = addMoney(method.balance, -value);
    record.deducted.push(`${day}=${value}`);
  } else {
    const entry = record.deducted.find(e => e.startsWith(day + '='));
    if (!entry) return;
    method.balance = addMoney(method.balance, Number(entry.slice(day.length + 1)));
    record.deducted = record.deducted.filter(e => e !== entry);
  }
}

/** False when that charge was already paid or skipped. */
export function skip(data, id, day) {
  const record = find(data, id);
  if (!record || record.paidDays.includes(day) || record.skippedDays?.includes(day)) return false;
  record.skippedDays = [...(record.skippedDays ?? []), day];
  return true;
}

export function unskip(data, id, day) {
  const record = find(data, id);
  if (record) record.skippedDays = (record.skippedDays ?? []).filter(d => d !== day);
}

/** Pausing or stopping is remembered, so resuming does not ask for the days in between. */
export function setStatus(data, id, status, today) {
  const record = find(data, id);
  if (!record) return;
  const stopped = s => s === 'paused' || s === 'cancelled';
  if (stopped(status) && !stopped(record.status)) record.pausedOn = today;
  if (stopped(record.status) && !stopped(status)) {
    const from = record.pausedOn || [...record.paidDays].sort().at(-1) || '0000-00-00';
    if (from < today) record.pauses = [...(record.pauses ?? []), `${from}|${today}`];
    record.pausedOn = '';
  }
  record.status = status;
}

export function expireTrials(data, today) {
  let changed = false;
  for (const record of data.subscriptions) {
    if (record.status !== 'trial' || record.trialEnd == null || dayFromStored(record.trialEnd) >= today) continue;
    record.status = 'active';
    record.anchor = storedFromDay(dayFromStored(record.trialEnd));
    changed = true;
  }
  return changed;
}

/** Where ticks go when the billing day changes: the new charge in the same month, or the nearest for weekly. */
function movedDays(days, sub) {
  const probe = { ...sub, status: 'active', pauses: [], skippedDays: new Set(), type: sub.type === 'fixed' ? 'recurring' : sub.type };
  const taken = new Set(days), moves = {};
  for (const day of [...days].sort()) {
    const nearby = charges([probe], addDays(day, -31), addDays(day, 31)).map(c => c.day);
    const match = probe.cycleMonths === 0
      ? nearby.filter(d => Math.abs(daysBetween(day, d)) <= 3).sort((a, b) => Math.abs(daysBetween(day, a)) - Math.abs(daysBetween(day, b)))[0]
      : nearby.find(d => d.slice(0, 7) === day.slice(0, 7));
    if (match && match !== day && !taken.has(match)) {
      taken.add(match);
      moves[day] = match;
    }
  }
  return moves;
}

function moveTicks(record) {
  const sub = info(record);
  const memberDays = (record.memberPayments ?? []).map(e => e.split('=')[0].split('|')[1]).filter(Boolean);
  const moves = movedDays(new Set([...record.paidDays, ...memberDays, ...(record.skippedDays ?? [])]), sub);
  const moved = entry => {
    const at = entry.indexOf('=');
    const day = entry.slice(0, at);
    return moves[day] ? moves[day] + entry.slice(at) : entry;
  };
  record.paidDays = record.paidDays.map(d => moves[d] ?? d);
  record.skippedDays = (record.skippedDays ?? []).map(d => moves[d] ?? d);
  record.paidAmounts = (record.paidAmounts ?? []).map(moved);
  record.deducted = (record.deducted ?? []).map(moved);
  record.memberPayments = (record.memberPayments ?? []).map(entry => {
    const [key, on] = entry.split('=');
    const [member, day] = key.split('|');
    return moves[day] ? `${member}|${moves[day]}=${on}` : entry;
  });
}

export const newSubscription = today => ({
  id: null, name: '', account: '', price: 0, currency: 'IDR', idrEstimate: null, cycleMonths: 1, anchor: today,
  methodID: null, category: '', status: 'active', type: 'recurring', paymentCount: 0, trialEnd: null,
  notes: '', cancelURL: '', owner: '',
});

export function saveSubscription(data, form, { keepOldPrice = false, today }) {
  let record = form.id && find(data, form.id);
  const before = record ? info(record) : null;
  if (!record) {
    record = { id: form.id ?? newID(), status: form.status, paidDays: [], createdAt: now() };
    data.subscriptions.push(record);
  }
  if (keepOldPrice && before) {
    const old = effectiveMoney(before), next = effectiveMoney(form);
    // A second change on one day keeps the price from before the first.
    if ((old.amount !== next.amount || old.currency !== next.currency) && !(record.oldPrices ?? []).some(e => e.startsWith(today + '='))) {
      record.oldPrices = [...(record.oldPrices ?? []), `${today}=${old.amount} ${old.currency}`];
    }
  }
  if (before && record.methodID !== form.methodID) record.deducted = [];
  setStatus(data, record.id, form.status, today);
  Object.assign(record, {
    name: form.name, account: form.account, price: form.price, currency: form.currency,
    cycleMonths: form.cycleMonths, anchor: storedFromDay(form.anchor), category: form.category, type: form.type,
    paymentCount: form.paymentCount, notes: form.notes, cancelURL: form.cancelURL, owner: form.owner,
  });
  // The Mac app reads a missing value as none; null would be written where the key should be absent.
  for (const [key, value] of [['idrEstimate', form.idrEstimate], ['methodID', form.methodID],
    ['trialEnd', form.trialEnd && storedFromDay(form.trialEnd)]]) {
    if (value == null || value === '') delete record[key]; else record[key] = value;
  }
  if (before && (before.cycleMonths !== form.cycleMonths || before.anchor !== form.anchor)) moveTicks(record);
  return record.id;
}

/** Returns what was removed, for undo. */
export function deleteSubscription(data, id) {
  const index = data.subscriptions.findIndex(s => s.id === id);
  return index < 0 ? null : data.subscriptions.splice(index, 1)[0];
}

export function saveMethod(data, { id, name, kind, balance, balanceCurrency, network }) {
  let method = id && data.methods.find(m => m.id === id);
  if (!method) {
    method = { id: newID(), name, kind };
    data.methods.push(method);
  }
  const changed = (method.balance ?? null) !== balance || method.balanceCurrency !== balanceCurrency;
  Object.assign(method, { name, kind, balanceCurrency, network: network ?? '' });
  if (balance == null) delete method.balance; else method.balance = balance;
  // A typed balance already reflects everything paid, so earlier ticks no longer refund it.
  if (changed) for (const s of data.subscriptions) if (s.methodID === method.id) s.deducted = [];
  return method.id;
}

export function deleteMethod(data, id) {
  data.methods = data.methods.filter(m => m.id !== id);
  for (const s of data.subscriptions) if (s.methodID === id) delete s.methodID;
}

export function history(data) {
  return data.subscriptions.flatMap(record => {
    const sub = info(record, data.methods);
    return moneyEntries(record.paidAmounts).map(e => ({ sub, day: e.key, money: e.money }));
  }).sort((a, b) => b.day.localeCompare(a.day) || a.sub.title.localeCompare(b.sub.title));
}

// MARK: money as text

const separators = currency => (currency === 'IDR' || currency === 'EUR' ? ['.', ','] : [',', '.']);

export function formatNumber(amount, currency) {
  const [group, point] = separators(currency);
  const places = currency === 'IDR' ? 0 : 2;
  const [whole, fraction] = Math.abs(amount).toFixed(places).split('.');
  return (amount < 0 ? '-' : '') + whole.replace(/\B(?=(\d{3})+$)/g, group) + (fraction ? point + fraction : '');
}

export const formatMoney = ({ amount, currency }) =>
  (currency === 'IDR' ? `Rp${formatNumber(amount, currency)}` : `${currency} ${formatNumber(amount, currency)}`);

export const formatTotals = (totals, main = 'IDR') =>
  Object.keys(totals).sort((a, b) => (a === 'IDR' ? -1 : b === 'IDR' ? 1 : a.localeCompare(b)))
    .map(currency => formatMoney({ amount: totals[currency], currency })).join(' + ') || formatMoney({ amount: 0, currency: main });

/** What was typed as an amount, or null. Anything that could be read two ways is refused. */
export function parseAmount(text, currency) {
  const typed = text.trim();
  if (decimals(currency) === 0) {
    return /^(\d+|\d{1,3}([.,]\d{3})+)$/.test(typed) ? Number(typed.replace(/[.,]/g, '')) : null;
  }
  const [group, point] = separators(currency).map(c => `\\${c}`);
  if (!new RegExp(`^(\\d+|\\d{1,3}(${group}\\d{3})+)(${point}\\d{1,2})?$`).test(typed)) return null;
  const [g, p] = separators(currency);
  return Number(typed.split(g).join('').replace(p, '.'));
}

// MARK: calendar file

const escapeText = text => text.replace(/[\\;,]/g, c => '\\' + c).replace(/\n/g, '\\n');

/** All-day entries from the start of this month to a year ahead. */
export function calendarFile(subs, today) {
  const stamp = new Date().toISOString().replace(/[-:]|\.\d+/g, '');
  const events = charges(subs, monthStart(today), addMonths(today, 12)).flatMap(c => [
    'BEGIN:VEVENT', `UID:${c.sub.id}-${c.day}@subscription-manager`, `DTSTAMP:${stamp}`,
    `SUMMARY:${escapeText(`${c.sub.title} ${formatMoney(c.money)}`)}`,
    `DTSTART;VALUE=DATE:${c.day.replaceAll('-', '')}`, `DTEND;VALUE=DATE:${addDays(c.day, 1).replaceAll('-', '')}`,
    'END:VEVENT',
  ]);
  return ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Subscription Manager//Web//EN', ...events, 'END:VCALENDAR', ''].join('\r\n');
}
