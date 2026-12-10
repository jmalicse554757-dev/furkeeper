// Pure builders for the demo seed (no Admin SDK, no I/O), so they can be
// unit-tested. seed.mjs turns these into Firestore writes.
//
// Shapes match the app's readers:
//   users/{uid}/pets/{petId}                 (PetFields / validPet)
//   users/{uid}/pets/{petId}/records/{recId} (RecordFields / validRecord)
// Dates are stored at local midnight, like the app. Records with a next due
// carry remind {d3,d1,d0}. No photos (they live on the phone).
//
// Doc ids are fixed "demo-*" ids: re-running overwrites instead of
// duplicating, and --reset deletes exactly these (the tag the planner asked
// for).

/** The three demo pets' fixed ids (the reset tag). */
export const DEMO_PET_IDS = ['demo-rex', 'demo-luna', 'demo-max'];

/** [date] at local midnight (how the app stores birthdays and dateGiven). */
export function atMidnight(date) {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate());
}

/** Local midnight today from a "YYYY-MM-DD" string. Throws if malformed. */
export function parseToday(text) {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text ?? '');
  if (!match) throw new Error('Pass --today YYYY-MM-DD (e.g. 2026-12-14).');
  const [, y, m, d] = match.map(Number);
  const date = new Date(y, m - 1, d);
  if (date.getFullYear() !== y || date.getMonth() !== m - 1 || date.getDate() !== d) {
    throw new Error(`--today is not a real date: ${text}`);
  }
  return date;
}

export function addDays(date, days) {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate() + days);
}

/** The last day of [year]/[month] (month is 0-based). */
function lastDayOf(year, month) {
  return new Date(year, month + 1, 0).getDate();
}

/**
 * [date] shifted by [months] (can be negative), the day clamped to the
 * target month's last day — the same rule the app's monthDayIn uses, so the
 * monthly/birthday milestone lands on [date]'s day.
 */
export function addMonths(date, months) {
  const target = new Date(date.getFullYear(), date.getMonth() + months, 1);
  const year = target.getFullYear();
  const month = target.getMonth();
  const day = Math.min(date.getDate(), lastDayOf(year, month));
  return new Date(year, month, day);
}

export function addYears(date, years) {
  return addMonths(date, years * 12);
}

/** [date] as "YYYY-MM-DD" in local time (not UTC, so midnight keeps its day). */
export function isoDate(date) {
  const pad = (n) => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

function remind() {
  return { d3: true, d1: true, d0: true };
}

/**
 * One record map. [createdAt] defaults to dateGiven. Only the keys the app
 * sets are included; a null/undefined optional is left out.
 */
function record({ type, title, dateGiven, nextDue, product, weightKg, suggested, createdAt }) {
  const data = {
    type,
    title,
    dateGiven: atMidnight(dateGiven),
    createdAt: atMidnight(createdAt ?? dateGiven),
    updatedAt: atMidnight(createdAt ?? dateGiven),
  };
  if (nextDue) {
    data.nextDue = atMidnight(nextDue);
    data.remind = remind();
  }
  if (product) data.product = product;
  if (typeof weightKg === 'number') data.weightKg = weightKg;
  if (suggested) data.suggested = true;
  return data;
}

function pet({ name, species, birthday, breed, sex, createdAt }) {
  const data = { name, species, passedAway: false };
  if (breed) data.breed = breed;
  if (sex) data.sex = sex;
  if (birthday) data.birthday = atMidnight(birthday);
  data.createdAt = atMidnight(createdAt ?? birthday ?? new Date());
  data.updatedAt = data.createdAt;
  return data;
}

/**
 * The demo documents for [uid], relative to local-midnight [today].
 * Returns { pets: [{id, data}], records: [{petId, id, data}] }.
 *
 * - Rex (dog): birthday = today two years ago → the birthday card today,
 *   with weights near last birthday and today for "Since last birthday".
 * - Luna (cat): born five months before today → the monthly card today,
 *   with weights near last month and today for "Since last month".
 * - Max (dog): a full history — all 7 record types, one due today, one in
 *   3 days, one overdue, one suggested, plus weights for the chart.
 */
export function buildSeedDocs({ uid, today }) {
  if (!uid) throw new Error('A test-account uid is required (--uid).');
  const t = atMidnight(today);

  const pets = [
    { id: 'demo-rex', data: pet({
      name: 'Rex', species: 'dog', breed: 'Aspin', sex: 'male',
      birthday: addYears(t, -2),
    }) },
    { id: 'demo-luna', data: pet({
      name: 'Luna', species: 'cat', breed: 'Puspin', sex: 'female',
      birthday: addMonths(t, -5),
    }) },
    { id: 'demo-max', data: pet({
      name: 'Max', species: 'dog', breed: 'Labrador', sex: 'male',
      birthday: addYears(t, -3),
    }) },
  ];

  const records = [
    // Rex — weights straddling the last birthday and today.
    { petId: 'demo-rex', id: 'demo-rex-w1', data: record({
      type: 'weight', title: 'Weight', dateGiven: addDays(addYears(t, -1), 2),
      weightKg: 9.0,
    }) },
    { petId: 'demo-rex', id: 'demo-rex-w2', data: record({
      type: 'weight', title: 'Weight', dateGiven: addDays(t, -2), weightKg: 11.0,
    }) },
    { petId: 'demo-rex', id: 'demo-rex-rabies', data: record({
      type: 'vaccine', title: 'Anti-rabies', dateGiven: addDays(t, -60),
      nextDue: addDays(t, 305), product: 'Nobivac',
    }) },

    // Luna — weights straddling last month and today.
    { petId: 'demo-luna', id: 'demo-luna-w1', data: record({
      type: 'weight', title: 'Weight', dateGiven: addDays(addMonths(t, -1), 1),
      weightKg: 2.0,
    }) },
    { petId: 'demo-luna', id: 'demo-luna-w2', data: record({
      type: 'weight', title: 'Weight', dateGiven: addDays(t, -2), weightKg: 2.6,
    }) },

    // Max — the full history.
    { petId: 'demo-max', id: 'demo-max-rabies', data: record({
      type: 'vaccine', title: 'Anti-rabies', dateGiven: addDays(t, -375),
      nextDue: addDays(t, -10), product: 'Nobivac', // overdue
    }) },
    { petId: 'demo-max', id: 'demo-max-deworm', data: record({
      type: 'deworming', title: 'Deworming', dateGiven: addDays(t, -90),
      nextDue: t, product: 'Drontal', // due today
    }) },
    { petId: 'demo-max', id: 'demo-max-flea', data: record({
      type: 'flea_tick', title: 'Flea and tick', dateGiven: addDays(t, -27),
      nextDue: addDays(t, 3), product: 'Frontline', // due in 3 days
    }) },
    { petId: 'demo-max', id: 'demo-max-heartworm', data: record({
      type: 'heartworm', title: 'Heartworm', dateGiven: addDays(t, -30),
      nextDue: addDays(t, 1), product: 'Heartgard', suggested: true, // a guide suggestion
    }) },
    { petId: 'demo-max', id: 'demo-max-med', data: record({
      type: 'medication', title: 'Amoxicillin', dateGiven: addDays(t, -5), // one-off
    }) },
    { petId: 'demo-max', id: 'demo-max-visit', data: record({
      type: 'vet_visit', title: 'Checkup', dateGiven: addDays(t, -20), // one-off
    }) },
    { petId: 'demo-max', id: 'demo-max-w1', data: record({
      type: 'weight', title: 'Weight', dateGiven: addDays(t, -180), weightKg: 18.0,
    }) },
    { petId: 'demo-max', id: 'demo-max-w2', data: record({
      type: 'weight', title: 'Weight', dateGiven: addDays(t, -2), weightKg: 20.0,
    }) },
  ];

  return { pets, records };
}

/** Short "would write" lines for the dry run. */
export function describe(docs) {
  const lines = [];
  for (const p of docs.pets) {
    const count = docs.records.filter((r) => r.petId === p.id).length;
    lines.push(`pet ${p.id} (${p.data.name}, ${p.data.species}) + ${count} record(s)`);
  }
  return lines;
}
