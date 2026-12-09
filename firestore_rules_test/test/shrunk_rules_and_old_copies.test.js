import test from 'node:test';
import assert from 'node:assert';
import crypto from 'node:crypto';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { createTestEnv } from '../test_helper.js';

const FieldValue = firebase.firestore.FieldValue;

function sha256Hex(str) {
  return crypto.createHash('sha256').update(str).digest('hex');
}

test('Network slice 5 Step 4: Shrunk Firestore Rules and Old Copies Cleanup', async (t) => {
  const testEnv = await createTestEnv();

  const validHostKey = 'a9f3e210-4b2c-4d8e-9f01-5566778899aa';
  const validHostKeyHash = sha256Hex(validHostKey);
  const otherHostKey = '11223344-5566-4777-8888-99990000aaaa';
  const otherHostKeyHash = sha256Hex(otherHostKey);
  const wrongHostKey = '00000000-0000-0000-0000-000000000000';

  t.afterEach(async () => {
    await testEnv.clearFirestore();
  });

  t.after(async () => {
    await testEnv.cleanup();
  });

  // --- Room create / update restrictions ---

  await t.test('Room create with activePlayers is DENIED', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc('ROOM_CRT_AP').set({
        roomCode: 'ROOM_CRT_AP',
        campaignName: 'Test Room',
        hostKeyHash: validHostKeyHash,
        activePlayers: ['DM'],
      })
    );
  });

  await t.test('Room create with partyTelemetry is DENIED', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc('ROOM_CRT_PT').set({
        roomCode: 'ROOM_CRT_PT',
        campaignName: 'Test Room',
        hostKeyHash: validHostKeyHash,
        partyTelemetry: { lyra: { hp: 20 } },
      })
    );
  });

  await t.test('Room create with sharedCharacters is DENIED', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc('ROOM_CRT_SC').set({
        roomCode: 'ROOM_CRT_SC',
        campaignName: 'Test Room',
        hostKeyHash: validHostKeyHash,
        sharedCharacters: { lyra: { name: 'Lyra' } },
      })
    );
  });

  await t.test('Room update adding activePlayers to a clean document is DENIED', async () => {
    const roomCode = 'ROOM_UPD_ADD_AP';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Clean Room',
        hostKeyHash: validHostKeyHash,
      });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc(roomCode).update({
        activePlayers: ['Lyra'],
      })
    );
  });

  await t.test('Room update changing activePlayers on an old document is DENIED', async () => {
    const roomCode = 'ROOM_UPD_CHG_AP';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Old Room',
        hostKeyHash: validHostKeyHash,
        activePlayers: ['DM'],
      });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc(roomCode).update({
        activePlayers: ['DM', 'Lyra'],
      })
    );
  });

  // --- Old hosted document cleanup & lease renewal ---

  async function seedOldHostedRoom(roomCode) {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: 'Old Hosted Campaign',
        hostKeyHash: validHostKeyHash,
        activePlayers: ['DM', 'Lyra'],
        partyTelemetry: { lyra: { hp: 20 } },
        sharedCharacters: { lyra: { name: 'Lyra' } },
        partyPurse: { gp: 50 },
        memberPurses: { lyra: { gp: 10 } },
        characterRoster: ['lyra'],
        version: 1,
        createdAt: '2026-10-01T12:00:00.000Z',
        lastUpdated: '2026-10-01T12:00:00.000Z',
        expiresAt: '2026-11-01T12:00:00.000Z',
      });
    });
  }

  await t.test('Old hosted document: lease update not touching old keys is ALLOWED', async () => {
    const roomCode = 'ROOM_OLD_LEASE';
    await seedOldHostedRoom(roomCode);
    const db = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(
      db.collection('rooms').doc(roomCode).update({
        lastUpdated: '2026-12-09T12:00:00.000Z',
        expiresAt: '2027-01-08T12:00:00.000Z',
      })
    );
  });

  await t.test('Old hosted document: batch with fresh host proof removing ALL old keys is ALLOWED', async () => {
    const roomCode = 'ROOM_OLD_DEL_ALL';
    await seedOldHostedRoom(roomCode);
    const db = testEnv.unauthenticatedContext().firestore();
    const roomRef = db.collection('rooms').doc(roomCode);
    const proofRef = roomRef.collection('hostProof').doc('current');

    const batch = db.batch();
    batch.set(proofRef, { hostKey: validHostKey, at: FieldValue.serverTimestamp() });
    batch.update(roomRef, {
      activePlayers: FieldValue.delete(),
      partyTelemetry: FieldValue.delete(),
      sharedCharacters: FieldValue.delete(),
      partyPurse: FieldValue.delete(),
      memberPurses: FieldValue.delete(),
      characterRoster: FieldValue.delete(),
    });
    await assertSucceeds(batch.commit());

    const snap = await roomRef.get();
    const data = snap.data();
    assert.strictEqual('activePlayers' in data, false);
    assert.strictEqual('partyTelemetry' in data, false);
    assert.strictEqual('sharedCharacters' in data, false);
    assert.strictEqual('partyPurse' in data, false);
    assert.strictEqual('memberPurses' in data, false);
    assert.strictEqual('characterRoster' in data, false);
  });

  await t.test('Old hosted document: removing all old keys WITHOUT proof is DENIED', async () => {
    const roomCode = 'ROOM_OLD_DEL_NOPROOF';
    await seedOldHostedRoom(roomCode);
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc(roomCode).update({
        activePlayers: FieldValue.delete(),
        partyTelemetry: FieldValue.delete(),
        sharedCharacters: FieldValue.delete(),
        partyPurse: FieldValue.delete(),
        memberPurses: FieldValue.delete(),
        characterRoster: FieldValue.delete(),
      })
    );
  });

  await t.test('Old hosted document: removing all old keys with WRONG host proof is DENIED', async () => {
    const roomCode = 'ROOM_OLD_DEL_WRONG';
    await seedOldHostedRoom(roomCode);
    const db = testEnv.unauthenticatedContext().firestore();
    const roomRef = db.collection('rooms').doc(roomCode);
    const proofRef = roomRef.collection('hostProof').doc('current');

    const batch = db.batch();
    batch.set(proofRef, { hostKey: wrongHostKey, at: FieldValue.serverTimestamp() });
    batch.update(roomRef, {
      activePlayers: FieldValue.delete(),
      partyTelemetry: FieldValue.delete(),
      sharedCharacters: FieldValue.delete(),
      partyPurse: FieldValue.delete(),
      memberPurses: FieldValue.delete(),
      characterRoster: FieldValue.delete(),
    });
    await assertFails(batch.commit());
  });

  await t.test('Old hosted document: removing only SOME old keys with proof is DENIED', async () => {
    const roomCode = 'ROOM_OLD_DEL_PARTIAL';
    await seedOldHostedRoom(roomCode);
    const db = testEnv.unauthenticatedContext().firestore();
    const roomRef = db.collection('rooms').doc(roomCode);
    const proofRef = roomRef.collection('hostProof').doc('current');

    const batch = db.batch();
    batch.set(proofRef, { hostKey: validHostKey, at: FieldValue.serverTimestamp() });
    batch.update(roomRef, {
      activePlayers: FieldValue.delete(),
      partyTelemetry: FieldValue.delete(),
    });
    await assertFails(batch.commit());
  });

  // --- loot and events subcollections ---

  await t.test('loot and events get and list are ALLOWED', async () => {
    const roomCode = 'ROOM_LE_READ';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'Read Room', hostKeyHash: validHostKeyHash });
      await r.collection('loot').doc('l1').set({ id: 'l1', name: 'Silver Ring', gpValue: 50 });
      await r.collection('events').doc('e1').set({
        roomCode,
        type: 'lootAdded',
        playerName: 'DM',
        details: 'Added Silver Ring',
      });
    });

    const db = testEnv.unauthenticatedContext().firestore();
    const r = db.collection('rooms').doc(roomCode);
    await assertSucceeds(r.collection('loot').doc('l1').get());
    await assertSucceeds(r.collection('loot').get());
    await assertSucceeds(r.collection('events').doc('e1').get());
    await assertSucceeds(r.collection('events').get());
  });

  await t.test('loot create denied', async () => {
    const roomCode = 'ROOM_LOOT_CRT';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Loot Create Room',
        hostKeyHash: validHostKeyHash,
      });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc(roomCode).collection('loot').doc('l1').set({
        id: 'l1',
        name: 'Silver Ring',
        gpValue: 50,
      })
    );
  });

  await t.test('loot update denied', async () => {
    const roomCode = 'ROOM_LOOT_UPD';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'Loot Update Room', hostKeyHash: validHostKeyHash });
      await r.collection('loot').doc('l1').set({ id: 'l1', name: 'Silver Ring', gpValue: 50 });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc(roomCode).collection('loot').doc('l1').update({
        claimedByPlayer: 'Lyra',
      })
    );
  });

  await t.test('events create and update denied', async () => {
    const roomCode = 'ROOM_EVT_WR';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'Events Write Room', hostKeyHash: validHostKeyHash });
      await r.collection('events').doc('e1').set({
        roomCode,
        type: 'lootAdded',
        playerName: 'DM',
        details: 'Old event',
      });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    const r = db.collection('rooms').doc(roomCode);
    await assertFails(
      r.collection('events').doc('e2').set({
        roomCode,
        type: 'lootAdded',
        playerName: 'DM',
        details: 'New event',
      })
    );
    await assertFails(
      r.collection('events').doc('e1').update({ details: 'Edited' })
    );
  });

  await t.test('loot and events batch delete of 400 documents with fresh host proof is ALLOWED', async () => {
    const roomCode = 'ROOM_BATCH_400';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'Batch 400 Room', hostKeyHash: validHostKeyHash });
      const seedBatch = ctx.firestore().batch();
      for (let i = 0; i < 200; i++) {
        seedBatch.set(r.collection('loot').doc(`l_${i}`), {
          id: `l_${i}`,
          name: `Item ${i}`,
          gpValue: 10,
        });
        seedBatch.set(r.collection('events').doc(`e_${i}`), {
          roomCode,
          type: 'lootAdded',
          playerName: 'DM',
          details: `Event ${i}`,
        });
      }
      await seedBatch.commit();
    });

    const db = testEnv.unauthenticatedContext().firestore();
    const r = db.collection('rooms').doc(roomCode);
    const batch = db.batch();
    batch.set(r.collection('hostProof').doc('current'), {
      hostKey: validHostKey,
      at: FieldValue.serverTimestamp(),
    });
    for (let i = 0; i < 200; i++) {
      batch.delete(r.collection('loot').doc(`l_${i}`));
      batch.delete(r.collection('events').doc(`e_${i}`));
    }
    await assertSucceeds(batch.commit());
  });

  await t.test('loot delete without proof denied', async () => {
    const roomCode = 'ROOM_LOOT_DEL_NP';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'No Proof Delete', hostKeyHash: validHostKeyHash });
      await r.collection('loot').doc('l1').set({ id: 'l1', name: 'Silver Ring', gpValue: 50 });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc(roomCode).collection('loot').doc('l1').delete()
    );
  });

  await t.test('loot and events delete with proof of another room is DENIED', async () => {
    const roomA = 'ROOM_CROSS_A';
    const roomB = 'ROOM_CROSS_B';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const rA = ctx.firestore().collection('rooms').doc(roomA);
      await rA.set({ roomCode: roomA, campaignName: 'Room A', hostKeyHash: validHostKeyHash });
      await rA.collection('loot').doc('l1').set({ id: 'l1', name: 'Silver Ring', gpValue: 50 });
      await rA.collection('events').doc('e1').set({
        roomCode: roomA,
        type: 'lootAdded',
        playerName: 'DM',
        details: 'Event',
      });
      const rB = ctx.firestore().collection('rooms').doc(roomB);
      await rB.set({ roomCode: roomB, campaignName: 'Room B', hostKeyHash: otherHostKeyHash });
    });

    const db = testEnv.unauthenticatedContext().firestore();
    const batch = db.batch();
    batch.set(
      db.collection('rooms').doc(roomB).collection('hostProof').doc('current'),
      { hostKey: otherHostKey, at: FieldValue.serverTimestamp() }
    );
    batch.delete(db.collection('rooms').doc(roomA).collection('loot').doc('l1'));
    await assertFails(batch.commit());

    const batch2 = db.batch();
    batch2.set(
      db.collection('rooms').doc(roomB).collection('hostProof').doc('current'),
      { hostKey: otherHostKey, at: FieldValue.serverTimestamp() }
    );
    batch2.delete(db.collection('rooms').doc(roomA).collection('events').doc('e1'));
    await assertFails(batch2.commit());
  });

  await t.test('loot and events delete in a room with no hostKeyHash is DENIED', async () => {
    const roomCode = 'ROOM_HOSTLESS_DEL';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'Hostless Room', hostKeyHash: '' });
      await r.collection('loot').doc('l1').set({ id: 'l1', name: 'Silver Ring', gpValue: 50 });
      await r.collection('events').doc('e1').set({
        roomCode,
        type: 'lootAdded',
        playerName: 'DM',
        details: 'Event',
      });
    });

    const db = testEnv.unauthenticatedContext().firestore();
    const r = db.collection('rooms').doc(roomCode);
    await assertFails(r.collection('loot').doc('l1').delete());
    await assertFails(r.collection('events').doc('e1').delete());
  });

  // --- rolls and signaling denied ---

  await t.test('rolls get, list, and create are DENIED', async () => {
    const roomCode = 'ROOM_ROLLS_DENY';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'Rolls Denied', hostKeyHash: validHostKeyHash });
      await r.collection('rolls').doc('r1').set({
        roomCode,
        playerName: 'Lyra',
        total: 15,
      });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    const r = db.collection('rooms').doc(roomCode);
    await assertFails(r.collection('rolls').doc('r1').get());
    await assertFails(r.collection('rolls').get());
    await assertFails(
      r.collection('rolls').doc('r2').set({
        roomCode,
        playerName: 'Lyra',
        total: 18,
      })
    );
  });

  await t.test('signaling get, list, create, update, delete are DENIED', async () => {
    const roomCode = 'ROOM_SIG_DENY';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const r = ctx.firestore().collection('rooms').doc(roomCode);
      await r.set({ roomCode, campaignName: 'Signaling Denied', hostKeyHash: validHostKeyHash });
      await r.collection('signaling').doc('s1').set({ type: 'offer', sdp: 'x' });
    });
    const db = testEnv.unauthenticatedContext().firestore();
    const r = db.collection('rooms').doc(roomCode);
    await assertFails(r.collection('signaling').doc('s1').get());
    await assertFails(r.collection('signaling').get());
    await assertFails(r.collection('signaling').doc('s2').set({ type: 'offer' }));
    await assertFails(r.collection('signaling').doc('s1').update({ type: 'answer' }));
    await assertFails(r.collection('signaling').doc('s1').delete());
  });
});
