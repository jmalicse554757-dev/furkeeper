import path from 'node:path';

export const GUIDE_FIELDS = [
  'species', 'ageFromWeeks', 'ageToWeeks', 'topic', 'title', 'body', 'steps',
  'sourceUrls', 'reviewedBy', 'reviewedAt', 'version', 'published',
];

const FRONT_MATTER_FIELDS = GUIDE_FIELDS.filter((field) => field !== 'body');
const LAST_LINE = 'General guide only. Your vet decides the exact schedule for your pet.';
const SOS_LINE = 'Tap SOS to find the nearest 24/7 vet.';
const DOSE_PATTERNS = [
  /\b\d+(\.\d+)?\s*(mg|mcg|ml|mL|cc|g|tablets?|tabs?|drops?|units?)\b/i,
  /per\s*kg/i,
];
const DANGER_WORDS = /poison|toxic|danger|emergency|seizure|bleeding|collapse|never feed/i;

function scalar(raw, lineNumber) {
  if (raw.startsWith('"')) {
    try {
      const value = JSON.parse(raw);
      if (typeof value !== 'string') throw new Error();
      return value;
    } catch {
      throw new Error(`Front matter line ${lineNumber}: invalid quoted string.`);
    }
  }
  if (/^-?\d+$/.test(raw)) return Number(raw);
  if (raw === 'true') return true;
  if (raw === 'false') return false;
  if (/^[A-Za-z][A-Za-z0-9_-]*$/.test(raw)) return raw;
  throw new Error(`Front matter line ${lineNumber}: unsupported value.`);
}

function readFrontMatter(lines) {
  const data = {};
  let listKey = null;
  for (let i = 1; i < lines.length; i++) {
    const line = lines[i];
    const item = line.match(/^  - (".*")$/);
    if (item) {
      if (!listKey) throw new Error(`Front matter line ${i + 1}: list item has no list key.`);
      const value = scalar(item[1], i + 1);
      data[listKey].push(value);
      continue;
    }
    const field = line.match(/^([A-Za-z][A-Za-z0-9]*):(.*)$/);
    if (!field) throw new Error(`Front matter line ${i + 1}: invalid field.`);
    const [, key, tail] = field;
    if (Object.hasOwn(data, key)) throw new Error(`Front matter line ${i + 1}: duplicate key "${key}".`);
    const raw = tail.trim();
    if (!raw) {
      data[key] = [];
      listKey = key;
    } else {
      data[key] = scalar(raw, i + 1);
      listKey = null;
    }
  }
  return data;
}

/** Parses the C5 guide format without adding a YAML dependency. */
export function parseGuide(fileName, text) {
  if (typeof fileName !== 'string' || typeof text !== 'string') {
    throw new TypeError('parseGuide expects a file name and Markdown text.');
  }
  const lines = text.replace(/^\uFEFF/, '').split(/\r?\n/);
  if (lines[0] !== '---') throw new Error('Guide must start with a YAML front matter delimiter.');
  const close = lines.indexOf('---', 1);
  if (close < 0) throw new Error('Guide front matter has no closing delimiter.');
  const data = readFrontMatter(lines.slice(0, close));
  data.body = lines.slice(close + 1).join('\n').trim();
  const base = path.basename(fileName);
  const guideId = base.endsWith('.md') ? base.slice(0, -3) : base;
  return { guideId, data };
}

function validUtcDate(value, now) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf()) && date.toISOString().slice(0, 10) === value && date <= now;
}

function guideParts(guide) {
  if (guide && guide.data && typeof guide.data === 'object') return { guideId: guide.guideId, data: guide.data };
  return { guideId: guide?.guideId, data: guide };
}

/** Returns every guide validation problem; an empty list means it can be uploaded. */
export function checkGuide(guide, now = new Date()) {
  const { data } = guideParts(guide);
  const problems = [];
  if (!data || typeof data !== 'object' || Array.isArray(data)) return ['guide data must be an object'];

  for (const key of GUIDE_FIELDS) if (!Object.hasOwn(data, key)) problems.push(`missing key: ${key}`);
  for (const key of Object.keys(data)) if (!GUIDE_FIELDS.includes(key)) problems.push(`extra key: ${key}`);

  if (!['dog', 'cat'].includes(data.species)) problems.push('species must be dog or cat');
  for (const key of ['ageFromWeeks', 'ageToWeeks', 'version']) {
    if (!Number.isInteger(data[key])) problems.push(`${key} must be an integer`);
  }
  if (Number.isInteger(data.ageFromWeeks) && data.ageFromWeeks < 0) problems.push('ageFromWeeks must be at least 0');
  if (Number.isInteger(data.ageFromWeeks) && Number.isInteger(data.ageToWeeks) && data.ageFromWeeks >= data.ageToWeeks) {
    problems.push('ageFromWeeks must be less than ageToWeeks');
  }
  if (typeof data.topic !== 'string') problems.push('topic must be a string');
  if (typeof data.title !== 'string' || !data.title.trim()) problems.push('title must not be empty');
  if (typeof data.body !== 'string') problems.push('body must be a string');
  if (!Array.isArray(data.steps) || data.steps.length < 2 || data.steps.length > 5 || data.steps.some((step) => typeof step !== 'string')) {
    problems.push('steps must contain 2–5 strings');
  }
  if (!Array.isArray(data.sourceUrls) || data.sourceUrls.length < 1 || data.sourceUrls.some((url) => typeof url !== 'string' || !url.startsWith('https://'))) {
    problems.push('sourceUrls must contain at least one HTTPS URL');
  }
  if (typeof data.reviewedBy !== 'string') problems.push('reviewedBy must be a string');
  if (typeof data.published !== 'boolean') problems.push('published must be a boolean');

  const body = typeof data.body === 'string' ? data.body : '';
  const lastNonEmpty = body.split(/\r?\n/).filter((line) => line.trim()).at(-1);
  if (lastNonEmpty !== LAST_LINE) problems.push(`body must end with: ${LAST_LINE}`);

  const text = [typeof data.title === 'string' ? data.title : '', ...(Array.isArray(data.steps) ? data.steps.filter((s) => typeof s === 'string') : []), body].join('\n');
  if (DOSE_PATTERNS.some((pattern) => pattern.test(text))) problems.push('title, steps, or body contains a dose or per-kg pattern');
  if (DANGER_WORDS.test(text) && !text.includes(SOS_LINE)) problems.push(`danger or poison content must include: ${SOS_LINE}`);

  const reviewedByPresent = typeof data.reviewedBy === 'string' && Boolean(data.reviewedBy.trim());
  if (data.published === true) {
    if (!reviewedByPresent) problems.push('published guide needs a non-empty reviewedBy');
    if (!validUtcDate(data.reviewedAt, now)) problems.push('published guide needs a valid reviewedAt date that is not in the future');
  } else if (data.published === false) {
    if (data.reviewedBy !== '') problems.push('draft guide must have an empty reviewedBy');
    if (data.reviewedAt !== '') problems.push('draft guide must have an empty reviewedAt');
  }
  return problems;
}

function dateOnly(value) {
  const date = value && typeof value.toDate === 'function'
    ? value.toDate()
    : value instanceof Date
      ? value
      : null;
  return date ? date.toISOString().slice(0, 10) : value;
}

function sameContent(left, right) {
  return GUIDE_FIELDS.every((key) => {
    const a = key === 'reviewedAt' ? dateOnly(left[key]) : left[key];
    const b = key === 'reviewedAt' ? dateOnly(right[key]) : right[key];
    if (Array.isArray(a) || Array.isArray(b)) {
      return Array.isArray(a) && Array.isArray(b) && a.length === b.length && a.every((value, index) => value === b[index]);
    }
    return a === b;
  });
}

/** Plans exactly one outcome for each local guide. [existing] is a Map keyed by guideId. */
export function planUpload(guides, existing) {
  const lookup = (guideId) => existing instanceof Map ? existing.get(guideId) ?? null : existing?.[guideId] ?? null;
  return guides.map(({ guideId, data }) => {
    const current = lookup(guideId);
    let action;
    let reason;
    if (current && Number.isInteger(current.version) && current.version > data.version) {
      action = 'skip';
      reason = 'Firestore has a newer version';
    } else if (!current && data.published === false) {
      action = 'skip';
      reason = 'draft, not uploaded';
    } else if (current && data.published === false && current.published === true) {
      action = 'unpublish';
      reason = 'local guide is a draft but Firestore guide is published';
    } else if (!current && data.published === true) {
      action = 'create';
      reason = 'published guide does not exist';
    } else if (current && current.version === data.version && sameContent(data, current)) {
      action = 'same';
      reason = 'same version and same content';
    } else {
      action = 'update';
      reason = 'local guide differs from Firestore';
    }
    return { guideId, action, version: data.version, reason };
  });
}

export function reviewedAtDate(value) {
  return new Date(`${value}T00:00:00.000Z`);
}
