// users/{uid}/pets/{petId}: BR-07 (20-pet counter), BR-08 (limits),
// BR-09 (delete batch), BR-10 (passed away), BR-37 (owner only).
// Text limits are UTF-16 units, like Dart's String.length: '🐶' counts 2.
import { describe, it } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, deleteField, doc, getDoc, getDocs, increment, serverTimestamp, setDoc,
  Timestamp, updateDoc, writeBatch,
} from 'firebase/firestore';
import {
  ALICE, BOB, PET_1, PET_2, PET_3, addPetBatch, dbAs, dbSignedOut, deletePetBatch, minimalPetData,
  petData, seedPet, seedPetCount, seedUser, useTestEnv,
} from './helpers.mjs';

const t = useTestEnv();

const DAY_MS = 24 * 60 * 60 * 1000;
const DOG = '🐶'; // 2 UTF-16 units

/** Seeds Alice and tries to add PET_1 with `pet` through the app's batch. */
async function addAs(pet, user = ALICE) {
  await seedUser(t.env, ALICE);
  return addPetBatch(dbAs(t.env, user), ALICE, PET_1, pet);
}

/** An update as the app sends it: changed keys + updatedAt. */
function editPet(db, petId, changes) {
  return updateDoc(doc(db, `users/alice/pets/${petId}`), { updatedAt: serverTimestamp(), ...changes });
}

describe('pets: create (BR-07, BR-08)', () => {
  it('allows a full pet with the counter +1 in the same batch', async () => {
    await assertSucceeds(addAs(petData()));
  });

  it('allows a pet with only the required keys', async () => {
    await assertSucceeds(addAs(minimalPetData()));
  });

  for (const species of ['dog', 'cat', 'rabbit', 'bird', 'hamster', 'reptile', 'other']) {
    it(`allows species "${species}"`, async () => {
      await assertSucceeds(addAs(petData({ species })));
    });
  }

  it("denies another user creating Alice's pet", async () => {
    await seedUser(t.env, BOB);
    await assertFails(addAs(petData(), BOB));
  });

  it('denies a signed-out user', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(addPetBatch(dbSignedOut(t.env), ALICE, PET_1));
  });

  it('denies when the user doc does not exist (BR-02)', async () => {
    const db = dbAs(t.env, ALICE);
    await assertFails(setDoc(doc(db, `users/alice/pets/${PET_1}`), petData()));
    await assertFails(addPetBatch(db, ALICE, PET_1));
  });

  it('denies a pet id that is not a 20-character auto-id', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertFails(addPetBatch(db, ALICE, 'Kaido'));
    await assertFails(addPetBatch(db, ALICE, 'Pet1aaaaaaaaaaaaaaa-'));
  });

  it('denies "createdAt" or "updatedAt" that is not the server time', async () => {
    const past = Timestamp.fromMillis(Date.now() - DAY_MS);
    await assertFails(addAs(petData({ createdAt: past })));
    await assertFails(addAs(petData({ updatedAt: past })));
  });

  it('denies a pet created as passed away', async () => {
    await assertFails(addAs(petData({ passedAway: true, passedAwayAt: serverTimestamp() })));
  });

  it('denies a pet without passedAway', async () => {
    const { passedAway, ...pet } = petData();
    await assertFails(addAs(pet));
  });

  it('denies extra keys (photoPath, role)', async () => {
    await assertFails(addAs(petData({ photoPath: '/data/pets/x.jpg' })));
    await assertFails(addAs(petData({ role: 'admin' })));
  });
});

describe('pets: field limits (BR-08)', () => {
  it('name: 30 units ok', async () => {
    await assertSucceeds(addAs(petData({ name: 'a'.repeat(30) })));
  });

  it('name: 31 units denied', async () => {
    await assertFails(addAs(petData({ name: 'a'.repeat(31) })));
  });

  it('name: 15 emoji (30 units) ok', async () => {
    await assertSucceeds(addAs(petData({ name: DOG.repeat(15) })));
  });

  it('name: 15 emoji + 1 letter (31 units) denied', async () => {
    await assertFails(addAs(petData({ name: DOG.repeat(15) + 'a' })));
  });

  it('name: empty or only spaces denied', async () => {
    await assertFails(addAs(petData({ name: '' })));
    await assertFails(addAs(petData({ name: '   ' })));
  });

  for (const key of ['breed', 'motherBreed', 'fatherBreed']) {
    it(`${key}: 50 units and 25 emoji ok`, async () => {
      await assertSucceeds(addAs(petData({ [key]: 'b'.repeat(50) })));
      await assertSucceeds(
        addPetBatch(dbAs(t.env, ALICE), ALICE, PET_2, petData({ [key]: DOG.repeat(25) })),
      );
    });

    it(`${key}: 51 units, 25 emoji + 1, or "" denied`, async () => {
      await assertFails(addAs(petData({ [key]: 'b'.repeat(51) })));
      await assertFails(addAs(petData({ [key]: DOG.repeat(25) + 'b' })));
      await assertFails(addAs(petData({ [key]: '' })));
    });
  }

  it('allergies: 500 units ok', async () => {
    await assertSucceeds(addAs(petData({ allergies: 'c'.repeat(500) })));
  });

  it('allergies: 501 units or "" denied', async () => {
    await assertFails(addAs(petData({ allergies: 'c'.repeat(501) })));
    await assertFails(addAs(petData({ allergies: '' })));
  });

  it('otherSpecies: 40 units and 20 emoji ok', async () => {
    await assertSucceeds(addAs(petData({ species: 'other', otherSpecies: 'g'.repeat(40) })));
    await assertSucceeds(
      addPetBatch(dbAs(t.env, ALICE), ALICE, PET_2, petData({ species: 'other', otherSpecies: DOG.repeat(20) })),
    );
  });

  it('otherSpecies: 41 units, 20 emoji + 1, or "" denied', async () => {
    await assertFails(addAs(petData({ species: 'other', otherSpecies: 'g'.repeat(41) })));
    await assertFails(addAs(petData({ species: 'other', otherSpecies: DOG.repeat(20) + 'g' })));
    await assertFails(addAs(petData({ species: 'other', otherSpecies: '' })));
  });

  it('species outside the list denied ("dragon", "Dog")', async () => {
    await assertFails(addAs(petData({ species: 'dragon' })));
    await assertFails(addAs(petData({ species: 'Dog' })));
  });

  it('sex: only male or female', async () => {
    await assertSucceeds(addAs(petData({ sex: 'female' })));
    await assertFails(
      addPetBatch(dbAs(t.env, ALICE), ALICE, PET_2, petData({ sex: 'other' })),
    );
  });

  it('weight: 0.05, 150 and a whole number ok', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(addPetBatch(db, ALICE, PET_1, petData({ weightKg: 0.05 })));
    await assertSucceeds(addPetBatch(db, ALICE, PET_2, petData({ weightKg: 150 })));
    await assertSucceeds(addPetBatch(db, ALICE, PET_3, petData({ weightKg: 12 })));
  });

  it('weight: 0.04, 150.1 or a string denied', async () => {
    await assertFails(addAs(petData({ weightKg: 0.04 })));
    await assertFails(addAs(petData({ weightKg: 150.1 })));
    await assertFails(addAs(petData({ weightKg: '12' })));
  });

  it("birthday: past date and today's local midnight (UTC+8) ok", async () => {
    await assertSucceeds(addAs(petData({ birthday: Timestamp.fromMillis(Date.now() - 400 * DAY_MS) })));
    // The app saves a birthday as local midnight; in the Philippines that's
    // 16:00 UTC the day before, so "today" is never in the future.
    const ph = new Date(Date.now() + 8 * 60 * 60 * 1000);
    const phMidnight = Date.UTC(ph.getUTCFullYear(), ph.getUTCMonth(), ph.getUTCDate()) - 8 * 60 * 60 * 1000;
    await assertSucceeds(
      addPetBatch(dbAs(t.env, ALICE), ALICE, PET_2, petData({ birthday: Timestamp.fromMillis(phMidnight) })),
    );
  });

  it('birthday: tomorrow or a string denied', async () => {
    await assertFails(addAs(petData({ birthday: Timestamp.fromMillis(Date.now() + DAY_MS) })));
    await assertFails(addAs(petData({ birthday: '2023-03-14' })));
  });
});

describe('pets: the 20-pet counter (BR-07)', () => {
  it('first pet with petCount missing (= 0) ok', async () => {
    await assertSucceeds(addAs(minimalPetData()));
    let user;
    await t.env.withSecurityRulesDisabled(async (ctx) => {
      user = (await getDoc(doc(ctx.firestore(), 'users/alice'))).data();
    });
    if (user.petCount !== 1 || user.lastPetId !== PET_1) {
      throw new Error('counter not written as expected');
    }
  });

  it('20th pet ok', async () => {
    await seedUser(t.env, ALICE);
    await seedPetCount(t.env, ALICE, 19);
    await assertSucceeds(addPetBatch(dbAs(t.env, ALICE), ALICE, PET_1));
  });

  it('21st pet denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPetCount(t.env, ALICE, 20);
    await assertFails(addPetBatch(dbAs(t.env, ALICE), ALICE, PET_1));
  });

  it('pet without the counter change denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(setDoc(doc(dbAs(t.env, ALICE), `users/alice/pets/${PET_1}`), petData()));
  });

  it('counter +1 pointing at another pet id denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      addPetBatch(dbAs(t.env, ALICE), ALICE, PET_1, petData(), { petCount: increment(1), lastPetId: PET_2 }),
    );
  });

  it('counter +2 denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      addPetBatch(dbAs(t.env, ALICE), ALICE, PET_1, petData(), { petCount: increment(2), lastPetId: PET_1 }),
    );
  });

  it('two pets on one +1 denied', async () => {
    await seedUser(t.env, ALICE);
    const db = dbAs(t.env, ALICE);
    const batch = writeBatch(db);
    batch.set(doc(db, `users/alice/pets/${PET_1}`), petData());
    batch.set(doc(db, `users/alice/pets/${PET_2}`), petData());
    batch.update(doc(db, 'users/alice'), { petCount: increment(1), lastPetId: PET_2 });
    await assertFails(batch.commit());
  });

  it('counter +1 alone (no pet) denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { petCount: increment(1), lastPetId: PET_1 }));
  });

  it('counter -1 alone (no pet deleted) denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { petCount: increment(-1), lastPetId: PET_1 }));
  });

  it('counter set to any value denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { petCount: 7, lastPetId: PET_1 }));
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { petCount: 0 }));
  });

  it('lastPetId alone denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    await assertFails(updateDoc(doc(dbAs(t.env, ALICE), 'users/alice'), { lastPetId: PET_2 }));
  });

  it('counter +1 pointing at a pet that already exists denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    const db = dbAs(t.env, ALICE);
    const batch = writeBatch(db);
    batch.update(doc(db, `users/alice/pets/${PET_1}`), { name: 'Kai', updatedAt: serverTimestamp() });
    batch.update(doc(db, 'users/alice'), { petCount: increment(1), lastPetId: PET_1 });
    await assertFails(batch.commit());
  });

  it('counter change mixed with a profile change denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      addPetBatch(dbAs(t.env, ALICE), ALICE, PET_1, petData(), {
        petCount: increment(1), lastPetId: PET_1, name: 'Alicia',
      }),
    );
  });

  it('counter -1 below 0 denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1, { petCount: 0 });
    await assertFails(deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_1));
  });

  it('petCount that is not a number denied', async () => {
    await seedUser(t.env, ALICE);
    await assertFails(
      addPetBatch(dbAs(t.env, ALICE), ALICE, PET_1, petData(), { petCount: '1', lastPetId: PET_1 }),
    );
  });
});

describe('pets: read (BR-37)', () => {
  it('owner can get and list pets', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    const db = dbAs(t.env, ALICE);
    await assertSucceeds(getDoc(doc(db, `users/alice/pets/${PET_1}`)));
    await assertSucceeds(getDocs(collection(db, 'users/alice/pets')));
  });

  it('another user cannot get or list them', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    const db = dbAs(t.env, BOB);
    await assertFails(getDoc(doc(db, `users/alice/pets/${PET_1}`)));
    await assertFails(getDocs(collection(db, 'users/alice/pets')));
  });

  it('a signed-out user cannot read them', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    await assertFails(getDoc(doc(dbSignedOut(t.env), `users/alice/pets/${PET_1}`)));
  });
});

describe('pets: update (BR-08)', () => {
  async function seeded() {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    return dbAs(t.env, ALICE);
  }

  it('owner can edit fields with updatedAt = server time', async () => {
    const db = await seeded();
    await assertSucceeds(editPet(db, PET_1, { name: 'Kai', weightKg: 13, sex: 'male' }));
  });

  it('another user cannot edit', async () => {
    await seeded();
    await assertFails(editPet(dbAs(t.env, BOB), PET_1, { name: 'Kai' }));
  });

  it('createdAt cannot change; updatedAt must be the server time', async () => {
    const db = await seeded();
    await assertFails(editPet(db, PET_1, { createdAt: serverTimestamp() }));
    await assertFails(
      updateDoc(doc(db, `users/alice/pets/${PET_1}`), { name: 'Kai' }), // no updatedAt
    );
  });

  it('limits apply to edits (name 31 units denied)', async () => {
    const db = await seeded();
    await assertFails(editPet(db, PET_1, { name: 'a'.repeat(31) }));
  });

  it('a cleared optional field is removed: breed "" denied, deleting breed ok', async () => {
    const db = await seeded();
    await assertFails(editPet(db, PET_1, { breed: '' }));
    await assertSucceeds(editPet(db, PET_1, { breed: deleteField() }));
  });

  it('removing a required key (passedAway) denied', async () => {
    const db = await seeded();
    await assertFails(editPet(db, PET_1, { passedAway: deleteField() }));
  });

  // Dec 15 demo bug: Edit pet saves these two and they must pass Rules.
  it('allergies can be edited, up to 500 units, and cleared', async () => {
    const db = await seeded();
    await assertSucceeds(editPet(db, PET_1, { allergies: 'Allergic to chicken' }));
    await assertSucceeds(editPet(db, PET_1, { allergies: 'c'.repeat(500) }));
    await assertSucceeds(editPet(db, PET_1, { allergies: DOG.repeat(250) }));
    await assertFails(editPet(db, PET_1, { allergies: 'c'.repeat(501) }));
    await assertFails(editPet(db, PET_1, { allergies: '' }));
    await assertSucceeds(editPet(db, PET_1, { allergies: deleteField() }));
  });

  it('otherSpecies can be edited with species "other", and cleared', async () => {
    const db = await seeded();
    await assertSucceeds(
      editPet(db, PET_1, { species: 'other', otherSpecies: 'Guinea pig' }),
    );
    await assertSucceeds(editPet(db, PET_1, { otherSpecies: 'c'.repeat(40) }));
    await assertFails(editPet(db, PET_1, { otherSpecies: 'c'.repeat(41) }));
    await assertFails(editPet(db, PET_1, { otherSpecies: '' }));
    await assertSucceeds(
      editPet(db, PET_1, { species: 'dog', otherSpecies: deleteField() }),
    );
  });
});

describe('pets: passed away (BR-10)', () => {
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

  it('mark as passed away (only passedAway + passedAwayAt) ok', async () => {
    const db = await seeded();
    await assertSucceeds(editPet(db, PET_1, { passedAway: true, passedAwayAt: serverTimestamp() }));
  });

  it('mark as passed away together with another change denied', async () => {
    const db = await seeded();
    await assertFails(
      editPet(db, PET_1, { passedAway: true, passedAwayAt: serverTimestamp(), name: 'Kai' }),
    );
  });

  it('passedAway without passedAwayAt, or the reverse, denied', async () => {
    const db = await seeded();
    await assertFails(editPet(db, PET_1, { passedAway: true }));
    await assertFails(editPet(db, PET_1, { passedAwayAt: serverTimestamp() }));
  });

  it('passedAwayAt that is not the server time denied', async () => {
    const db = await seeded();
    await assertFails(
      editPet(db, PET_1, { passedAway: true, passedAwayAt: Timestamp.fromMillis(Date.now() - DAY_MS) }),
    );
  });

  it('a passed-away pet cannot be edited', async () => {
    const db = await seeded({ passedAway: true });
    await assertFails(editPet(db, PET_1, { name: 'Kai' }));
    await assertFails(editPet(db, PET_1, { weightKg: 10 }));
  });

  it('undo passed away ok', async () => {
    const db = await seeded({ passedAway: true });
    await assertSucceeds(editPet(db, PET_1, { passedAway: false, passedAwayAt: deleteField() }));
  });

  it('undo passed away together with another change denied', async () => {
    const db = await seeded({ passedAway: true });
    await assertFails(
      editPet(db, PET_1, { passedAway: false, passedAwayAt: deleteField(), name: 'Kai' }),
    );
  });
});

describe('pets: delete (BR-09)', () => {
  it('pet + counter -1 in one batch ok', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    await assertSucceeds(deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_1));
  });

  it('pet alone (no counter change) denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1);
    await assertFails(deleteDoc(doc(dbAs(t.env, ALICE), `users/alice/pets/${PET_1}`)));
  });

  it('counter -1 pointing at another pet denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1, { petCount: 2 });
    await assertFails(
      deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_1, { counter: { petCount: increment(-1), lastPetId: PET_2 } }),
    );
  });

  it('counter -2 denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1, { petCount: 2 });
    await assertFails(
      deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_1, { counter: { petCount: increment(-2), lastPetId: PET_1 } }),
    );
  });

  it('another user denied', async () => {
    await seedUser(t.env, ALICE);
    await seedUser(t.env, BOB);
    await seedPet(t.env, ALICE, PET_1);
    await assertFails(deletePetBatch(dbAs(t.env, BOB), ALICE, PET_1));
  });

  it('a passed-away pet can be deleted', async () => {
    await seedUser(t.env, ALICE);
    await seedPet(t.env, ALICE, PET_1, { passedAway: true, passedAwayAt: Timestamp.now() });
    await assertSucceeds(deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_1));
  });

  it('a pet that does not exist + counter -1 denied', async () => {
    await seedUser(t.env, ALICE);
    await seedPetCount(t.env, ALICE, 1);
    await assertFails(deletePetBatch(dbAs(t.env, ALICE), ALICE, PET_2));
  });
});
