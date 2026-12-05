// users/{uid}/pets/{petId}/records/{recordId}: M4, BR-11–16, BR-10 memorial lock.
// Text limits are UTF-16 units: '🐶' counts 2.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, deleteField, doc, getDoc, getDocs, serverTimestamp, setDoc, Timestamp,
  updateDoc, writeBatch,
} from 'firebase/firestore';
import {
  ALICE, BOB, PET_1, dbAs, dbSignedOut, deletePetBatch, seedPet, seedRecord, seedUser, useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();

// A client time that can never equal request.time (Timestamp.now() can land in
// the same millisecond on the local emulator and pass by chance).
const CLIENT_TIME = Timestamp.fromMillis(Date.now() - 60_000);

const DAY_MS = 24 * 60 * 60 * 1000;
const DOG = '🐶';
const RECORD_PATH = `users/alice/pets/${PET_1}/records/r1`;

function recordData(overrides = {}) {
  const given = Date.now() - 2 * DAY_MS;
  return {
    type: 'deworming',
    title: 'Deworming',
    dateGiven: Timestamp.fromMillis(given),
    nextDue: Timestamp.fromMillis(given + 90 * DAY_MS),
    product: 'Drontal',
    clinicName: 'Sample Animal Hospital',
    vetName: 'Dr. A. Santos',
    notes: 'Ate well after.',
    remind: { d3: true, d1: true, d0: true },
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

async function seeded({ passedAway = false } = {}) {
  await seedUser(t.env, ALICE);
  await seedPet(
    t.env,
    ALICE,
    PET_1,
    passedAway ? { passedAway: true, passedAwayAt: Timestamp.now() } : {},
  );
  return dbAs(t.env, ALICE);
}

function create(db, data = recordData(), path = RECORD_PATH) {
  return setDoc(doc(db, path), data);
}

describe('records: create (BR-11, BR-12)', () => {
  it('owner adds a full record', async () => {
    await assertSucceeds(create(await seeded()));
  });

  it('a minimal record (type, title, date given)', async () => {
    const db = await seeded();
    const { type, title, dateGiven, createdAt, updatedAt } = recordData();
    await assertSucceeds(create(db, { type, title, dateGiven, createdAt, updatedAt }));
  });

  for (const type of ['vaccine', 'deworming', 'flea_tick', 'heartworm', 'medication', 'vet_visit']) {
    it(`type "${type}" ok`, async () => {
      await assertSucceeds(create(await seeded(), recordData({ type })));
    });
  }

  it('weight type needs weightKg (0.05–150)', async () => {
    const db = await seeded();
    await assertFails(create(db, recordData({ type: 'weight' })));
    await assertSucceeds(create(db, recordData({ type: 'weight', weightKg: 12.5 })));
    await assertFails(
      create(db, recordData({ type: 'weight', weightKg: 150.1 }), `${RECORD_PATH}x`),
    );
  });

  it('unknown type, extra key, or a photo path denied', async () => {
    const db = await seeded();
    await assertFails(create(db, recordData({ type: 'surgery' })));
    await assertFails(create(db, recordData({ photoPaths: ['/x.jpg'] })));
    await assertFails(create(db, recordData({ status: 'done' })));
  });

  it('nextDue must be after dateGiven', async () => {
    const db = await seeded();
    const given = recordData().dateGiven;
    await assertFails(create(db, recordData({ nextDue: given })));
    await assertFails(
      create(db, recordData({ nextDue: Timestamp.fromMillis(given.toMillis() - DAY_MS) })),
    );
  });

  it('dateGiven in the future denied', async () => {
    const db = await seeded();
    const { nextDue, ...noNextDue } = recordData({
      dateGiven: Timestamp.fromMillis(Date.now() + DAY_MS),
    });
    await assertFails(create(db, noNextDue));
  });

  it('title: 60 units and 30 emoji ok; 61 units, 30 emoji + 1, blank denied', async () => {
    const db = await seeded();
    await assertSucceeds(create(db, recordData({ title: 't'.repeat(60) })));
    await assertSucceeds(create(db, recordData({ title: DOG.repeat(30) }), `${RECORD_PATH}b`));
    await assertFails(create(db, recordData({ title: 't'.repeat(61) }), `${RECORD_PATH}c`));
    await assertFails(create(db, recordData({ title: DOG.repeat(30) + 't' }), `${RECORD_PATH}d`));
    await assertFails(create(db, recordData({ title: '  ' }), `${RECORD_PATH}e`));
  });

  it('notes: 500 units ok, 501 or "" denied', async () => {
    const db = await seeded();
    await assertSucceeds(create(db, recordData({ notes: 'n'.repeat(500) })));
    await assertFails(create(db, recordData({ notes: 'n'.repeat(501) }), `${RECORD_PATH}b`));
    await assertFails(create(db, recordData({ notes: '' }), `${RECORD_PATH}c`));
  });

  it('remind map: only d3/d1/d0 bools', async () => {
    const db = await seeded();
    await assertFails(create(db, recordData({ remind: { d7: true } })));
    await assertFails(create(db, recordData({ remind: { d3: 'yes' } }), `${RECORD_PATH}b`));
  });

  it('createdAt/updatedAt must be the server time', async () => {
    const db = await seeded();
    await assertFails(create(db, recordData({ createdAt: CLIENT_TIME })));
  });

  it('another user, signed out, or no pet denied', async () => {
    await seeded();
    await assertFails(create(dbAs(t.env, BOB)));
    await assertFails(create(dbSignedOut(t.env)));
    await assertFails(create(dbAs(t.env, ALICE), recordData(), 'users/alice/pets/Pet9zzzzzzzzzzzzzzzz/records/r1'));
  });

  it('BR-10: no new record for a pet in memory', async () => {
    await assertFails(create(await seeded({ passedAway: true })));
  });
});

describe('records: suggested from the guide (M12, BR-43)', () => {
  it('a suggested record with a due date is allowed', async () => {
    const db = await seeded();
    await assertSucceeds(create(db, recordData({ suggested: true })));
    await assertSucceeds(create(db, recordData({ suggested: false }), `${RECORD_PATH}b`));
  });

  it('suggested without a due date, or not a bool, is denied', async () => {
    const db = await seeded();
    const { nextDue, ...noDue } = recordData({ suggested: true });
    await assertFails(create(db, noDue));
    await assertFails(create(db, recordData({ suggested: 'yes' }), `${RECORD_PATH}b`));
  });

  it('update never flips suggested (either way); other edits and Done still work', async () => {
    const db = await seeded();
    await setDoc(doc(db, RECORD_PATH), recordData({ suggested: true }));
    await assertFails(updateDoc(doc(db, RECORD_PATH), { suggested: false, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(db, RECORD_PATH), { suggested: deleteField(), updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(db, RECORD_PATH), { product: 'Nobivac', updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(db, RECORD_PATH), { doneAt: serverTimestamp(), updatedAt: serverTimestamp() }));

    const real = `${RECORD_PATH}b`;
    await setDoc(doc(db, real), recordData());
    await assertFails(updateDoc(doc(db, real), { suggested: true, updatedAt: serverTimestamp() }));
  });

  it('BR-10: no suggestions for a pet in memory', async () => {
    await assertFails(create(await seeded({ passedAway: true }), recordData({ suggested: true })));
  });
});

describe('records: update', () => {
  it('owner edits and marks done (doneAt)', async () => {
    const db = await seeded();
    await setDoc(doc(db, RECORD_PATH), recordData());
    await assertSucceeds(
      updateDoc(doc(db, RECORD_PATH), { doneAt: serverTimestamp(), updatedAt: serverTimestamp() }),
    );
  });

  it('BR-14 mark done batch, then its undo batch (doneAt removed, new record deleted)', async () => {
    const db = await seeded();
    await setDoc(doc(db, RECORD_PATH), recordData());
    const next = `users/alice/pets/${PET_1}/records/r2`;
    const done = writeBatch(db);
    done.update(doc(db, RECORD_PATH), { doneAt: serverTimestamp(), updatedAt: serverTimestamp() });
    done.set(doc(db, next), recordData({ dateGiven: Timestamp.fromMillis(Date.now() - 60 * 1000) }));
    await assertSucceeds(done.commit());

    const undo = writeBatch(db);
    undo.update(doc(db, RECORD_PATH), { doneAt: deleteField(), updatedAt: serverTimestamp() });
    undo.delete(doc(db, next));
    await assertSucceeds(undo.commit());
    const back = await getDoc(doc(db, RECORD_PATH));
    if ('doneAt' in back.data()) throw new Error('doneAt should be gone');
  });

  it('createdAt locked; updatedAt must be the server time', async () => {
    const db = await seeded();
    // Seeded with a fixed earlier time: a record created with
    // serverTimestamp() could have updatedAt == request.time when the
    // update lands in the same millisecond, and pass by chance (flaky).
    await t.env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(
        doc(ctx.firestore(), RECORD_PATH),
        recordData({ createdAt: CLIENT_TIME, updatedAt: CLIENT_TIME }),
      );
    });
    await assertFails(updateDoc(doc(db, RECORD_PATH), { createdAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(db, RECORD_PATH), { title: 'New' }));
  });

  it('a cleared optional field is removed, never ""', async () => {
    const db = await seeded();
    await setDoc(doc(db, RECORD_PATH), recordData());
    await assertFails(updateDoc(doc(db, RECORD_PATH), { product: '', updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(db, RECORD_PATH), { product: deleteField(), updatedAt: serverTimestamp() }));
  });

  it('BR-10: records of a pet in memory are read-only', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1, { passedAway: true, passedAwayAt: Timestamp.now() });
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await assertFails(
      updateDoc(doc(dbAs(t.env, ALICE), RECORD_PATH), { title: 'New', updatedAt: serverTimestamp() }),
    );
  });
});

describe('records: read and delete', () => {
  it('owner can get, list and delete', async () => {
    const db = await seeded();
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await assertSucceeds(getDoc(doc(db, RECORD_PATH)));
    await assertSucceeds(getDocs(collection(db, `users/alice/pets/${PET_1}/records`)));
    await assertSucceeds(deleteDoc(doc(db, RECORD_PATH)));
  });

  it('BR-10 (A1 F7): one record of a pet in memory cannot be deleted alone', async () => {
    const db = await seeded({ passedAway: true });
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await assertFails(deleteDoc(doc(db, RECORD_PATH)));
  });

  it('BR-10 + BR-09: a pet in memory is deleted with its records in one batch', async () => {
    const db = await seeded({ passedAway: true });
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await seedRecord(t.env, ALICE, PET_1, 'r2');
    await assertSucceeds(deletePetBatch(db, ALICE, PET_1, { recordIds: ['r1', 'r2'] }));
  });

  // Accepted edge (A1 F7): deletePet sends records in chunks of 450 and only
  // the last chunk has the pet. A pet in memory with more than 450 records
  // gets its early chunks denied. See the comment in the Rules.
  it('BR-10: an early delete-pet chunk (records only, pet still there) is denied for a pet in memory', async () => {
    const db = await seeded({ passedAway: true });
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await seedRecord(t.env, ALICE, PET_1, 'r2');
    const chunk = writeBatch(db);
    chunk.delete(doc(db, RECORD_PATH));
    chunk.delete(doc(db, `users/alice/pets/${PET_1}/records/r2`));
    await assertFails(chunk.commit());
  });

  // Pin (A1 F7, Codex review): BR-10 protects a pet in memory while it
  // exists; a record left after its pet is gone must stay deletable for
  // cleanup (RA 10173).
  it('owner can delete an orphan record after the pet is deleted', async () => {
    await seedUser(t.env, ALICE);
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(deleteDoc(doc(db, RECORD_PATH)));
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await assertFails(deleteDoc(doc(dbAs(t.env, BOB), RECORD_PATH)));
  });

  it('delete pet batch: records + pet + counter -1 ok (BR-09)', async () => {
    await seeded();
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await seedRecord(t.env, ALICE, PET_1, 'r2');
    await assertSucceeds(deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_1, { recordIds: ['r1', 'r2'] }));
  });

  it('another user cannot read, list or delete', async () => {
    await seeded();
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    const db = dbAs(t.env, BOB);
    await assertFails(getDoc(doc(db, RECORD_PATH)));
    await assertFails(getDocs(collection(db, `users/alice/pets/${PET_1}/records`)));
    await assertFails(deleteDoc(doc(db, RECORD_PATH)));
  });

  it('a signed-out user cannot read', async () => {
    await seeded();
    await seedRecord(t.env, ALICE, PET_1, 'r1');
    await assertFails(getDoc(doc(dbSignedOut(t.env), RECORD_PATH)));
  });
});
