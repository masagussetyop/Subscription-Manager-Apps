import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import * as core from '../site/app/core.js';

const read = name => JSON.parse(readFileSync(new URL(`fixtures/${name}`, import.meta.url)));
const golden = read('golden.json');
const mac = () => core.readBackup(JSON.stringify(read('mac-backup.json')));
const line = c => `${c.day}|${c.sub.name}|${c.money.amount} ${c.money.currency}`;
const id = n => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`;

test('bills the same days as the Mac app', () => {
  assert.deepEqual(core.charges(core.subscriptions(mac()), '2026-06-01', '2028-03-31').map(line), golden.charges);
});

test('finds the same overdue charges', () => {
  const data = mac();
  assert.deepEqual(core.overdue(core.subscriptions(data), core.dayFromStored(data.trackingSince), '2027-01-15').map(line), golden.overdue);
});

test('totals a year the same way', () => {
  const totals = core.yearlyTotals(core.subscriptions(mac()), '2027-01-15');
  assert.deepEqual(Object.keys(totals).sort(), Object.keys(golden.yearly).sort());
  for (const [currency, amount] of Object.entries(golden.yearly)) assert.ok(Math.abs(totals[currency] - Number(amount)) < 0.001, currency);
});

test('a tick takes the price off the balance and unticking returns it', () => {
  const data = mac();
  core.setPaid(data, id(2), '2026-12-07', true);
  assert.equal(data.methods[0].balance, 490000);
  assert.deepEqual(data.subscriptions.find(s => s.id === id(2)).paidAmounts, ['2026-12-07=10000 IDR']);
  core.setPaid(data, id(2), '2026-12-07', false);
  assert.equal(data.methods[0].balance, 500000);
});

test('skip leaves the balance alone and can be undone', () => {
  const data = mac();
  assert.equal(core.skip(data, id(2), '2026-12-07'), true);
  assert.equal(core.skip(data, id(2), '2026-12-07'), false);
  assert.equal(data.methods[0].balance, 500000);
  core.unskip(data, id(2), '2026-12-07');
  assert.deepEqual(data.subscriptions.find(s => s.id === id(2)).skippedDays, []);
});

test('resuming a paused subscription does not ask for the days in between', () => {
  const data = mac();
  core.setStatus(data, id(2), 'paused', '2026-12-10');
  core.setStatus(data, id(2), 'active', '2026-12-24');
  assert.deepEqual(data.subscriptions.find(s => s.id === id(2)).pauses, ['2026-12-10|2026-12-24']);
});

test('editing keeps the old price and moves ticks to the new billing day', () => {
  const data = mac();
  const before = core.subscriptions(data).find(s => s.id === id(1));
  core.saveSubscription(data, { ...before, price: 60000, anchor: '2026-08-28' }, { keepOldPrice: true, today: '2027-04-01' });
  const after = data.subscriptions.find(s => s.id === id(1));
  assert.ok(after.oldPrices.includes('2027-04-01=54990 IDR'));
  assert.deepEqual(after.paidDays, ['2026-09-28']);
  assert.deepEqual(after.skippedDays, ['2026-11-28']);
});

test('a trial that ran out becomes an ordinary subscription', () => {
  const data = mac();
  assert.equal(core.expireTrials(data, '2027-01-11'), true);
  const sub = data.subscriptions.find(s => s.id === id(6));
  assert.equal(sub.status, 'active');
  assert.equal(core.dayFromStored(sub.anchor), '2027-01-10');
});

test('money reads as it does in the app', () => {
  assert.equal(core.formatMoney({ amount: 1500000, currency: 'IDR' }), 'Rp1.500.000');
  assert.equal(core.formatMoney({ amount: 1234.5, currency: 'USD' }), 'USD 1,234.50');
  assert.equal(core.parseAmount('1.500.000', 'IDR'), 1500000);
  assert.equal(core.parseAmount('1,234.50', 'USD'), 1234.5);
});

test('refuses a file that is not a backup or is from a newer version', () => {
  assert.throws(() => core.readBackup('{"hello":1}'));
  assert.throws(() => core.readBackup('nope'));
  assert.throws(() => core.readBackup('{"version":99,"methods":[],"subscriptions":[]}'), /newer/);
});

test('exports calendar entries without paused or stopped ones', () => {
  const ics = core.calendarFile(core.subscriptions(mac()), '2027-01-15');
  assert.ok(ics.startsWith('BEGIN:VCALENDAR\r\n'));
  assert.ok(ics.includes('DTSTART;VALUE=DATE:20270104'));
  assert.ok(!ics.includes('DTSTART;VALUE=DATE:20270131')); // paused
  assert.ok(!ics.includes('SUMMARY:Stopped'));
});

// The Swift test restores this file, so what the web app writes stays readable by the Mac app.
test('writes the backup the Mac test reads', () => {
  const data = mac();
  const card = data.methods[0];
  core.saveSubscription(data, { ...core.newSubscription('2027-01-05'), id: id(9), name: 'Added on the web', price: 70000, methodID: card.id }, { today: '2027-01-01' });
  core.setPaid(data, id(9), '2027-01-05', true);
  core.skip(data, id(9), '2027-02-05');
  const written = JSON.stringify(data, null, 2) + '\n';
  if (process.env.UPDATE_WEB_FIXTURES) writeFileSync(new URL('fixtures/web-backup.json', import.meta.url), written);
  const saved = read('web-backup.json').subscriptions.find(s => s.id === id(9));
  const { createdAt, ...now } = data.subscriptions.find(s => s.id === id(9));
  const { createdAt: _, ...then } = saved;
  assert.deepEqual(now, then);
});

test('never reads a misplaced separator as a much smaller or larger price', () => {
  assert.equal(core.parseAmount('49,000', 'IDR'), 49000);
  assert.equal(core.parseAmount('186.000', 'IDR'), 186000);
  assert.equal(core.parseAmount('12,50', 'USD'), null);
  assert.equal(core.parseAmount('1.5', 'IDR'), null);
  assert.equal(core.parseAmount('-5', 'IDR'), null);
});
