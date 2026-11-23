import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';

const dir = new URL('../guides_seed/', import.meta.url);
const requiredKeys = [
  'species', 'ageFromWeeks', 'ageToWeeks', 'topic', 'title', 'steps',
  'sourceUrls', 'reviewedBy', 'reviewedAt', 'version', 'published',
];
const expectedLastLine = 'General guide only. Your vet decides the exact schedule for your pet.';
const sosLine = 'Tap SOS to find the nearest 24/7 vet.';

function parseFrontMatter(text) {
  const match = text.match(/^---\r?\n([\s\S]*?)\r?\n---\r?\n([\s\S]*)$/);
  assert.ok(match, 'article has YAML front matter');
  const lines = match[1].split(/\r?\n/);
  const data = {};
  let listKey = null;
  for (const line of lines) {
    const item = line.match(/^  - "(.*)"$/);
    if (item) {
      assert.ok(listKey, `list item follows a list key: ${line}`);
      data[listKey].push(item[1]);
      continue;
    }
    const field = line.match(/^([A-Za-z][A-Za-z0-9]*):(?: (.*))?$/);
    assert.ok(field, `valid front matter line: ${line}`);
    const [, key, raw = ''] = field;
    assert.ok(!(key in data), `no duplicate key: ${key}`);
    if (raw === '') {
      data[key] = [];
      listKey = key;
    } else {
      data[key] = raw.startsWith('"') ? raw.slice(1, -1) : raw;
      listKey = null;
    }
  }
  return { data, body: match[2] };
}

describe('guide seed drafts', () => {
  const files = readdirSync(dir).filter((name) => name.endsWith('.md') && name !== 'README.md').sort();
  it('contains the four requested article files', () => {
    assert.deepEqual(files, ['cat-foods-never-feed.md', 'cat-vaccines.md', 'dog-deworming.md', 'dog-vaccines.md']);
  });

  for (const file of files) {
    it(`${file} has safe, unpublished front matter and body`, () => {
      const text = readFileSync(new URL(file, dir), 'utf8');
      const { data, body } = parseFrontMatter(text);
      assert.deepEqual(Object.keys(data), requiredKeys);
      assert.ok(['dog', 'cat'].includes(data.species));
      assert.equal(data.published, 'false');
      assert.equal(data.reviewedBy, '');
      assert.equal(data.reviewedAt, '');
      assert.ok(Array.isArray(data.sourceUrls) && data.sourceUrls.length >= 1);
      assert.ok(data.sourceUrls.every((url) => url.startsWith('https://')));
      assert.ok(Array.isArray(data.steps) && data.steps.length >= 2 && data.steps.length <= 5);
      assert.equal(body.trimEnd().split(/\r?\n/).filter((line) => line.trim()).at(-1), expectedLastLine);
      assert.ok(!/\b\d+(\.\d+)?\s*(mg|mcg|ml|mL|cc|g|tablets?|tabs?|drops?|units?)\b/i.test(text), 'no medicine dose or amount');
      assert.ok(!/per\s*kg/i.test(text), 'no per-kg instructions');
      assert.ok(body.trim().split(/\s+/).length >= 150 && body.trim().split(/\s+/).length <= 300, 'body is about 150–300 words');
      if (/poison|toxic|danger|emergency|seizure|bleeding|collapse|never feed/i.test(text)) {
        assert.ok(text.includes(sosLine), 'danger or toxic-food content includes the SOS line');
      }
    });
  }
});
