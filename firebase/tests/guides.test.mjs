// guides/{guideId}: M12, BR-41 (only vet-reviewed, published articles).
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, query, setDoc, Timestamp, updateDoc, where,
} from 'firebase/firestore';
import { ALICE, BOB, dbAs, dbSignedOut, useTestEnv } from './helpers.mjs';

const t = useTestEnv();

function guide(overrides = {}) {
  return {
    species: 'dog',
    ageFromWeeks: 0,
    ageToWeeks: 1040,
    topic: 'vaccines',
    title: "Your dog's vaccines",
    body: '## Start with your vet\n\nGeneral guide only. Your vet decides the exact schedule for your pet.',
    steps: ['Ask your vet', 'Keep the record'],
    sourceUrls: ['https://wsava.org/'],
    reviewedBy: 'Dr. A. Santos, DVM',
    reviewedAt: Timestamp.now(),
    version: 1,
    published: true,
    ...overrides,
  };
}

async function seed() {
  await t.env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'guides/dog-vaccines'), guide());
    await setDoc(
      doc(db, 'guides/cat-vaccines'),
      guide({ species: 'cat', published: false, reviewedBy: '', reviewedAt: '' }),
    );
  });
}

describe('guides: read (BR-41)', () => {
  it('signed-in users read a published guide', async () => {
    await seed();
    await assertSucceeds(getDoc(doc(dbAs(t.env, ALICE), 'guides/dog-vaccines')));
  });

  it('a draft (not published) cannot be read', async () => {
    await seed();
    await assertFails(getDoc(doc(dbAs(t.env, ALICE), 'guides/cat-vaccines')));
  });

  it('signed out cannot read, even a published guide', async () => {
    await seed();
    await assertFails(getDoc(doc(dbSignedOut(t.env), 'guides/dog-vaccines')));
  });

  it('a list must ask for published guides only', async () => {
    await seed();
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(
      getDocs(query(collection(db, 'guides'), where('published', '==', true), where('species', '==', 'dog'))),
    );
    await assertFails(getDocs(collection(db, 'guides')));
    await assertFails(getDocs(query(collection(db, 'guides'), where('species', '==', 'cat'))));
  });
});

describe('guides: write', () => {
  it('users never write guides (create, update, delete)', async () => {
    await seed();
    const db = dbAs(t.env, ALICE);
    await assertFails(setDoc(doc(db, 'guides/new'), guide()));
    await assertFails(updateDoc(doc(db, 'guides/dog-vaccines'), { title: 'x' }));
    await assertFails(deleteDoc(doc(db, 'guides/dog-vaccines')));
  });

  it('not even the admin claim from the app: only the laptop script (Admin SDK)', async () => {
    await seed();
    const admin = dbAs(t.env, BOB, { admin: true });
    await assertFails(setDoc(doc(admin, 'guides/new'), guide()));
    await assertFails(updateDoc(doc(admin, 'guides/cat-vaccines'), { published: true }));
  });
});
