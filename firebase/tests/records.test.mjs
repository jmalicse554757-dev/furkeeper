// users/{uid}/pets/{petId}/records/{recordId} in M3 (call 6):
// the owner can read and delete (delete pet needs it); create/update open in M4.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';
import {
  ALICE, BOB, PET_1, dbAs, dbSignedOut, deletePetBatch, seedPet, seedRecord, seedUser, useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();

const RECORD_PATH = `users/alice/pets/${PET_1}/records/r1`;

async function seeded() {
  await seedUser(t.env, ALICE);
  await seedPet(t.env, ALICE, PET_1);
  await seedRecord(t.env, ALICE, PET_1, 'r1');
}

describe('records: owner', () => {
  it('can get and list records', async () => {
    await seeded();
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(getDoc(doc(db, RECORD_PATH)));
    await assertSucceeds(getDocs(collection(db, `users/alice/pets/${PET_1}/records`)));
  });

  it('can delete a record', async () => {
    await seeded();
    await assertSucceeds(deleteDoc(doc(dbAs(t.env, ALICE), RECORD_PATH)));
  });

  it('cannot create a record yet (M4)', async () => {
    await seeded();
    await assertFails(
      setDoc(doc(dbAs(t.env, ALICE), `users/alice/pets/${PET_1}/records/r2`), { type: 'vaccine' }),
    );
  });

  it('cannot update a record yet (M4)', async () => {
    await seeded();
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), RECORD_PATH), { title: 'Distemper' }));
  });

  it('delete pet batch: records + pet + counter -1 ok (BR-09)', async () => {
    await seeded();
    await seedRecord(t.env, ALICE, PET_1, 'r2');
    await assertSucceeds(
      deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_1, { recordIds: ['r1', 'r2'] }),
    );
  });
});

describe('records: other users', () => {
  it('another user cannot read or list them', async () => {
    await seeded();
    const db = dbAs(t.env, BOB);
    await assertFails(getDoc(doc(db, RECORD_PATH)));
    await assertFails(getDocs(collection(db, `users/alice/pets/${PET_1}/records`)));
  });

  it('another user cannot delete them', async () => {
    await seeded();
    await assertFails(deleteDoc(doc(dbAs(t.env, BOB), RECORD_PATH)));
  });

  it('a signed-out user cannot read them', async () => {
    await seeded();
    await assertFails(getDoc(doc(dbSignedOut(t.env), RECORD_PATH)));
  });
});
