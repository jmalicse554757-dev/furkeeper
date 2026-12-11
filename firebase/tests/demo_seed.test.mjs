// The demo_seed admin tool (tools/demo_seed) writes sample pets and records
// with the Admin SDK, which skips Rules. These tests check that what it writes
// then works for the signed-in app under firestore.rules: the shapes pass
// validPet/validRecord, and the app can delete a demo pet and a demo record.
//
// Two regressions Freebuff found are guarded here:
//   - pet ids must be 20 alphanumeric chars, because the delete batch sets the
//     user doc's lastPetId to the pet id and validUser (isPetId) would reject a
//     shorter id, blocking the delete;
//   - the tool must set users.petCount, or the delete's counter -1 underflows
//     (petCountChangeOk needs after >= 0).
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, serverTimestamp, setDoc, updateDoc } from 'firebase/firestore';
import { buildSeedDocs } from '../../tools/demo_seed/plan.mjs';
import { ALICE, dbAs, deletePetBatch, seedUser, useTestEnv } from './helpers.mjs';

const t = useTestEnv();
const TODAY = new Date(2026, 11, 14);

/** The ids of the records the tool writes under [petId]. */
function recordIdsFor(docs, petId) {
  return docs.records.filter((r) => r.petId === petId).map((r) => r.id);
}

/**
 * Writes the demo docs the way the tool does (Admin SDK = Rules off): the
 * pets, their records, and the user counter (+pets.length, lastPetId = the
 * last pet). [petCount]/[lastPetId] override the counter for the regression
 * guards.
 */
async function seedDemo(docs, { petCount, lastPetId } = {}) {
  const last = docs.pets[docs.pets.length - 1];
  await seedUser(t.env, ALICE);
  await t.env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const pet of docs.pets) {
      await setDoc(doc(db, `users/alice/pets/${pet.id}`), pet.data);
    }
    for (const rec of docs.records) {
      await setDoc(doc(db, `users/alice/pets/${rec.petId}/records/${rec.id}`), rec.data);
    }
    await updateDoc(doc(db, 'users/alice'), {
      petCount: petCount ?? docs.pets.length,
      lastPetId: lastPetId ?? last.id,
    });
  });
}

describe('demo_seed: the seeded data works under the Rules', () => {
  it('the app can edit a seeded pet (shape passes validPet)', async () => {
    const docs = buildSeedDocs({ uid: 'alice', today: TODAY });
    await seedDemo(docs);
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(
      updateDoc(doc(db, `users/alice/pets/${docs.pets[0].id}`), {
        name: 'Rex (edited)',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('the app can edit a seeded record (shape passes validRecord)', async () => {
    const docs = buildSeedDocs({ uid: 'alice', today: TODAY });
    await seedDemo(docs);
    const db = dbAs(t.env, ALICE);
    const rec = docs.records[0];
    await assertSucceeds(
      updateDoc(doc(db, `users/alice/pets/${rec.petId}/records/${rec.id}`), {
        notes: 'seen',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('the app can delete a seeded demo pet with its records', async () => {
    const docs = buildSeedDocs({ uid: 'alice', today: TODAY });
    await seedDemo(docs);
    const db = dbAs(t.env, ALICE);
    const petId = docs.pets[0].id;
    await assertSucceeds(
      deletePetBatch(db, ALICE, petId, { recordIds: recordIdsFor(docs, petId) }),
    );
  });

  it('the app can delete a single seeded record (living pet)', async () => {
    const docs = buildSeedDocs({ uid: 'alice', today: TODAY });
    await seedDemo(docs);
    const db = dbAs(t.env, ALICE);
    const rec = docs.records[0];
    await assertSucceeds(deleteDoc(doc(db, `users/alice/pets/${rec.petId}/records/${rec.id}`)));
  });
});

describe('demo_seed: the regressions Freebuff found', () => {
  // Seed exactly one pet at [petId] with petCount, Rules off.
  async function seedOnePet(petId, petCount) {
    const docs = buildSeedDocs({ uid: 'alice', today: TODAY });
    const pet = docs.pets[0].data;
    await seedUser(t.env, ALICE);
    await t.env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, `users/alice/pets/${petId}`), pet);
      await updateDoc(doc(db, 'users/alice'), { petCount, lastPetId: petId });
    });
  }

  it('a short pet id would block the delete (lastPetId fails isPetId)', async () => {
    // The old 8-char style; the delete sets lastPetId to it → validUser rejects.
    await seedOnePet('demo-rex', 1);
    await assertFails(deletePetBatch(dbAs(t.env, ALICE), ALICE, 'demo-rex'));
  });

  it('a missing petCount would make the delete underflow the counter', async () => {
    const [petId] = buildSeedDocs({ uid: 'alice', today: TODAY }).pets.map((p) => p.id);
    await seedOnePet(petId, 0); // petCount 0 → delete's -1 would be < 0
    await assertFails(deletePetBatch(dbAs(t.env, ALICE), ALICE, petId));
  });

  it('the same pet with a 20-char id and petCount deletes fine', async () => {
    const [petId] = buildSeedDocs({ uid: 'alice', today: TODAY }).pets.map((p) => p.id);
    await seedOnePet(petId, 1);
    await assertSucceeds(deletePetBatch(dbAs(t.env, ALICE), ALICE, petId));
  });
});
