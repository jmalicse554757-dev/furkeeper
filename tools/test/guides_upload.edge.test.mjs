import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { checkGuide, planUpload } from '../guides_seed/lib.mjs';

// C5/C6 edge cases for the guide upload safety checks (BR-41/42/44).
//
// Already covered by guides_upload.test.mjs, not repeated here: the real C5
// files parsing and passing, a published guide needing reviewedBy, a future
// reviewedAt, a draft with reviewedBy set, "5 mg" / "1 tablet" / per-kg, the
// missing SOS line in the real cat file, the final body line, extra keys, and
// the create/update/unpublish/same/draft/newer-version plan.

const LAST = 'General guide only. Your vet decides the exact schedule for your pet.';
const SOS = 'Tap SOS to find the nearest 24/7 vet.';
const NOW = new Date('2026-11-28T12:00:00.000Z');

function guide(overrides = {}) {
  return {
    guideId: 'dog-vaccines',
    data: {
      species: 'dog',
      ageFromWeeks: 0,
      ageToWeeks: 52,
      topic: 'vaccines',
      title: 'Vaccines for your dog',
      body: `Ask your vet about the schedule.\n\n${LAST}`,
      steps: ['Ask your vet.', 'Keep the record.'],
      sourceUrls: ['https://example.org/dog-vaccines'],
      reviewedBy: 'Dr. Ana',
      reviewedAt: '2026-11-01',
      version: 2,
      published: true,
      ...overrides,
    },
  };
}

const has = (problems, text) => problems.some((problem) => problem.includes(text));

describe('dose patterns are refused', () => {
  for (const dose of [
    '5 mg',
    '5mg',
    '0.5 ml',
    '1/2 tablet',
    '2 tabs',
    '10 mg/kg',
    'once daily 1 tablet',
  ]) {
    it(`refuses "${dose}" in a step`, () => {
      const problems = checkGuide(
        guide({ steps: [`Give ${dose} today.`, 'Ask your vet.'] }),
        NOW,
      );
      assert.ok(has(problems, 'dose or per-kg'), dose);
    });
  }

  it('refuses a dose in the title too', () => {
    assert.ok(has(checkGuide(guide({ title: 'Give 0.5 ml' }), NOW), 'dose or per-kg'));
  });
});

describe('harmless numbers are allowed', () => {
  for (const text of ['3 months old', 'every 2 weeks', '7 days']) {
    it(`allows "${text}"`, () => {
      const problems = checkGuide(
        guide({ steps: [`${text}.`, 'Ask your vet.'] }),
        NOW,
      );
      assert.deepEqual(problems, [], text);
    });
  }

  it('allows a harmless number in the body', () => {
    const problems = checkGuide(
      guide({ body: `Start at 3 months old.\n\n${LAST}` }),
      NOW,
    );
    assert.deepEqual(problems, []);
  });
});

describe('reviewedAt edges', () => {
  it('today is allowed', () => {
    assert.deepEqual(checkGuide(guide({ reviewedAt: '2026-11-28' }), NOW), []);
  });

  it('tomorrow is refused', () => {
    assert.ok(has(checkGuide(guide({ reviewedAt: '2026-11-29' }), NOW), 'reviewedAt'));
  });

  it('a date that does not exist is refused', () => {
    assert.ok(has(checkGuide(guide({ reviewedAt: '2026-02-30' }), NOW), 'reviewedAt'));
  });

  it('a badly shaped date is refused', () => {
    assert.ok(has(checkGuide(guide({ reviewedAt: '2026-1-1' }), NOW), 'reviewedAt'));
  });

  it('a whitespace-only reviewedBy is refused for a published guide', () => {
    assert.ok(
      has(checkGuide(guide({ reviewedBy: '   ' }), NOW), 'non-empty reviewedBy'),
    );
  });
});

describe('drafts', () => {
  it('a clean draft passes the checks but is never uploaded', () => {
    const draft = guide({ published: false, reviewedBy: '', reviewedAt: '' });
    assert.deepEqual(checkGuide(draft, NOW), []);
    assert.deepEqual(planUpload([draft], new Map()), [
      { guideId: 'dog-vaccines', action: 'skip', version: 2, reason: 'draft, not uploaded' },
    ]);
  });

  it('a draft with a reviewedAt is refused', () => {
    const problems = checkGuide(
      guide({ published: false, reviewedBy: '', reviewedAt: '2026-11-01' }),
      NOW,
    );
    assert.ok(has(problems, 'empty reviewedAt'));
  });

  it('a draft is never created, even at version 9', () => {
    const draft = guide({ published: false, reviewedBy: '', reviewedAt: '', version: 9 });
    assert.equal(planUpload([draft], new Map())[0].action, 'skip');
  });

  it('a newer Firestore version wins over a local draft', () => {
    const draft = guide({ published: false, reviewedBy: '', reviewedAt: '', version: 3 });
    const [item] = planUpload([draft], new Map([
      ['dog-vaccines', { ...guide().data, version: 5 }],
    ]));
    assert.equal(item.action, 'skip');
    assert.equal(item.reason, 'Firestore has a newer version');
  });

  it('a local draft newer than Firestore is unpublished', () => {
    const draft = guide({ published: false, reviewedBy: '', reviewedAt: '', version: 3 });
    const [item] = planUpload([draft], new Map([
      ['dog-vaccines', { ...guide({ version: 2 }).data, published: true }],
    ]));
    assert.equal(item.action, 'unpublish');
  });
});

describe('which Firestore versions win', () => {
  it('extra Firestore metadata does not count as a change', () => {
    const g = guide();
    const [item] = planUpload([g], new Map([
      ['dog-vaccines', { ...g.data, updatedAt: '2026-11-20', adminNote: 'loaded' }],
    ]));
    assert.equal(item.action, 'same');
  });

  it('a Firestore Timestamp on the same day is the same content', () => {
    const g = guide();
    const [item] = planUpload([g], new Map([
      ['dog-vaccines', {
        ...g.data,
        reviewedAt: { toDate: () => new Date('2026-11-01T00:00:00.000Z') },
      }],
    ]));
    assert.equal(item.action, 'same');
  });

  it('the same content at an older version is updated', () => {
    const g = guide();
    const [item] = planUpload([g], new Map([
      ['dog-vaccines', { ...g.data, version: 1 }],
    ]));
    assert.equal(item.action, 'update');
  });

  it('a published guide with no document is created', () => {
    const g = guide({ version: 1, reviewedAt: '2026-11-27' });
    const [item] = planUpload([g], new Map());
    assert.equal(item.action, 'create');
  });

  it('a missing key in an old Firestore guide makes it different', () => {
    const g = guide();
    const old = { ...g.data };
    delete old.sourceUrls;
    assert.equal(planUpload([g], new Map([['dog-vaccines', old]]))[0].action, 'update');
  });
});

describe('danger wording needs the SOS line', () => {
  it('a danger word in a heading only still needs SOS', () => {
    const problems = checkGuide(
      guide({ body: `# Emergency signs\n\nCall your vet.\n\n${LAST}` }),
      NOW,
    );
    assert.ok(has(problems, 'must include'));
  });

  it('the heading is fine with the SOS line', () => {
    const problems = checkGuide(
      guide({ body: `# Emergency signs\n\n${SOS}\n\nCall your vet.\n\n${LAST}` }),
      NOW,
    );
    assert.deepEqual(problems, []);
  });

  it('the poison word in a step needs SOS too', () => {
    const problems = checkGuide(
      guide({ steps: ['Poison signs? Call right away.', 'Ask your vet.'] }),
      NOW,
    );
    assert.ok(has(problems, 'must include'));
  });
});
