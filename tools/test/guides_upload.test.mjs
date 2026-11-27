import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { parseGuide, checkGuide, planUpload } from '../guides_seed/lib.mjs';

const guidesDir = new URL('../guides_seed/', import.meta.url);
const articleFiles = [
  'dog-vaccines.md',
  'dog-deworming.md',
  'cat-vaccines.md',
  'cat-foods-never-feed.md',
];

function realGuide(fileName = articleFiles[0]) {
  return parseGuide(fileName, readFileSync(new URL(fileName, guidesDir), 'utf8'));
}

function alteredGuide(edit, fileName) {
  const guide = realGuide(fileName);
  guide.data = { ...guide.data, steps: [...guide.data.steps], sourceUrls: [...guide.data.sourceUrls], ...edit };
  return guide;
}

function publishedGuide(fileName) {
  const guide = alteredGuide({ published: true, reviewedBy: 'Dr Example', reviewedAt: '2020-01-01' }, fileName);
  return guide;
}

describe('guide upload parsing and checks', () => {
  for (const fileName of articleFiles) {
    it(`parses and accepts the real C5 file ${fileName}`, () => {
      const guide = realGuide(fileName);
      assert.equal(guide.guideId, fileName.slice(0, -3));
      assert.deepEqual(checkGuide(guide), []);
    });
  }

  it('requires reviewedBy for a published guide', () => {
    const guide = alteredGuide({ published: true, reviewedBy: '', reviewedAt: '2020-01-01' });
    assert.ok(checkGuide(guide).some((problem) => problem.includes('reviewedBy')));
  });

  it('rejects a published reviewedAt date in the future', () => {
    const tomorrow = new Date(Date.now() + 2 * 86400000).toISOString().slice(0, 10);
    const guide = alteredGuide({ published: true, reviewedBy: 'Dr Example', reviewedAt: tomorrow });
    assert.ok(checkGuide(guide).some((problem) => problem.includes('reviewedAt')));
  });

  it('requires a draft to have empty review fields', () => {
    const guide = alteredGuide({ reviewedBy: 'Dr Example' });
    assert.ok(checkGuide(guide).some((problem) => problem.includes('empty reviewedBy')));
  });

  it('rejects dose amounts and per-kg wording in title, steps, or body', () => {
    for (const edit of [
      { title: 'give 5 mg' },
      { steps: ['give 1 tablet', 'ask your vet'] },
      { body: `${realGuide().data.body.replace('General guide only.', 'Give this per kg. General guide only.')}` },
    ]) {
      assert.ok(checkGuide(alteredGuide(edit)).some((problem) => problem.includes('dose or per-kg')));
    }
  });

  it('requires the SOS line when danger or poison wording appears', () => {
    const guide = realGuide('cat-foods-never-feed.md');
    guide.data = { ...guide.data, body: guide.data.body.replace('Tap SOS to find the nearest 24/7 vet.', '') };
    assert.ok(checkGuide(guide).some((problem) => problem.includes('must include')));
  });

  it('requires the exact final body line', () => {
    const guide = alteredGuide({ body: 'A guide with a wrong ending.' });
    assert.ok(checkGuide(guide).some((problem) => problem.includes('body must end with')));
  });

  it('rejects extra data keys', () => {
    const guide = realGuide();
    guide.data.unexpected = true;
    assert.ok(checkGuide(guide).some((problem) => problem.includes('extra key: unexpected')));
  });
});

describe('guide upload plan', () => {
  it('covers create, update, unpublish, same, draft skip, and newer-version skip', () => {
    const create = publishedGuide('dog-vaccines.md');
    const update = publishedGuide('dog-deworming.md');
    const unpublish = realGuide('cat-vaccines.md');
    const same = realGuide('cat-foods-never-feed.md');
    const newer = publishedGuide('cat-vaccines.md');
    const olderDraft = realGuide('dog-vaccines.md');
    const equalDraftBase = realGuide('dog-deworming.md');
    const equalDraft = { ...equalDraftBase, data: { ...equalDraftBase.data, version: 2 } };
    const plan = [
      planUpload([create], new Map()),
      planUpload([update], new Map([[update.guideId, { ...update.data, title: 'Old title', version: update.data.version - 1 }]])),
      planUpload([unpublish], new Map([[unpublish.guideId, { ...unpublish.data, published: true }]])),
      planUpload([same], new Map([[same.guideId, { ...same.data }]])),
      planUpload([same], new Map()),
      planUpload([newer], new Map([[newer.guideId, { ...newer.data, version: newer.data.version + 1 }]])),
      planUpload([olderDraft], new Map([[olderDraft.guideId, { ...olderDraft.data, version: 2, published: true }]])),
      planUpload([equalDraft], new Map([[equalDraft.guideId, { ...equalDraft.data, version: 2, published: true }]])),
    ].map(([item]) => item);
    assert.deepEqual(plan.map(({ action }) => action), ['create', 'update', 'unpublish', 'same', 'skip', 'skip', 'skip', 'unpublish']);
    assert.equal(plan[2].reason, 'local guide is a draft but Firestore guide is published');
    assert.equal(plan[4].reason, 'draft, not uploaded');
    assert.equal(plan[5].reason, 'Firestore has a newer version');
    assert.equal(plan[6].reason, 'Firestore has a newer version');
    assert.equal(plan[7].reason, 'local guide is a draft but Firestore guide is published');
  });
});
