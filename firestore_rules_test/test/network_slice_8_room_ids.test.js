import { test, describe, before, after, beforeEach } from 'node:test';
import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, Timestamp } from 'firebase/firestore';
import { createHash } from 'node:crypto';

const __dirname = dirname(fileURLToPath(import.meta.url));
const RULES_PATH = resolve(__dirname, '../../firestore.rules');
const PROJECT_ID = 'demo-dnd5e';

function sha256Hex(s) {
  return createHash('sha256').update(s, 'utf8').digest('hex');
}

function validRoomDoc(roomCode, extra = {}) {
  return {
    roomCode,
    code: roomCode,
    campaignName: 'Derived Room Test',
    isStateless: true,
    version: 1,
    lastUpdated: new Date().toISOString(),
    expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
    ...extra,
  };
}

// Seeded PRNG (mulberry32) for deterministic invalid room ids
function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const KNOWN_DERIVED_IDS = [
  'ROOM-QUGXZ2J5G5G3W43N2BFE4LM8UL',
  'ROOM-WZU7BGYHBTHC6TEHZ35TMK8YG2',
  'ROOM-XD8MMHHASRMSCUMTNWYBBH4TE7',
];

const RANDOM_INVALID_IDS = (() => {
  const rng = mulberry32(80304);
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789_-ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  const out = [];
  for (let i = 0; i < 20; i++) {
    const len = 3 + Math.floor(rng() * 20); // 3..22 chars (never 31)
    let s = '';
    for (let j = 0; j < len; j++) {
      s += chars[Math.floor(rng() * chars.length)];
    }
    if (/^ROOM-[2-9A-HJ-NP-Z]{26}$/.test(s)) {
      s = 'BAD_' + s.slice(0, 10);
    }
    out.push(s);
  }
  return out;
})();

describe('Network slice 8 Fix 3.4: derived room id creation', () => {
  let testEnv;

  before(async () => {
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        rules: readFileSync(RULES_PATH, 'utf8'),
      },
    });
  });

  after(async () => {
    await testEnv.cleanup();
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
  });

  for (const id of KNOWN_DERIVED_IDS) {
    test(`known-answer derived id ${id}: allowed`, async () => {
      const db = testEnv.unauthenticatedContext().firestore();
      await assertSucceeds(setDoc(doc(db, 'rooms', id), validRoomDoc(id)));
    });
  }

  test('old shape ROOM-ABC234: denied', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      setDoc(doc(db, 'rooms', 'ROOM-ABC234'), validRoomDoc('ROOM-ABC234')),
    );
  });

  test('25-char body ROOM-QUGXZ2J5G5G3W43N2BFE4LM8U: denied', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    const id = 'ROOM-QUGXZ2J5G5G3W43N2BFE4LM8U';
    await assertFails(setDoc(doc(db, 'rooms', id), validRoomDoc(id)));
  });

  test('27-char body ROOM-QUGXZ2J5G5G3W43N2BFE4LM8ULA: denied', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    const id = 'ROOM-QUGXZ2J5G5G3W43N2BFE4LM8ULA';
    await assertFails(setDoc(doc(db, 'rooms', id), validRoomDoc(id)));
  });

  test('lowercase derived id: denied', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    const id = KNOWN_DERIVED_IDS[0].toLowerCase();
    await assertFails(setDoc(doc(db, 'rooms', id), validRoomDoc(id)));
  });

  for (const badChar of ['I', 'O', '0', '1']) {
    test(`valid length with forbidden char ${badChar}: denied`, async () => {
      const db = testEnv.unauthenticatedContext().firestore();
      const id = 'ROOM-' + badChar + KNOWN_DERIVED_IDS[0].slice(6);
      await assertFails(setDoc(doc(db, 'rooms', id), validRoomDoc(id)));
    });
  }

  for (const badId of RANDOM_INVALID_IDS) {
    test(`random invalid room id "${badId}": denied`, async () => {
      const db = testEnv.unauthenticatedContext().firestore();
      await assertFails(setDoc(doc(db, 'rooms', badId), validRoomDoc(badId)));
    });
  }

  test('control: existing old-style room seeded without rules still accepts relay, signal, host-proven update, and unproven lastUpdated', async () => {
    const oldId = 'ROOM-OLD123';
    const hostKey = 'secret-host-key-1234';
    const hostKeyHash = sha256Hex(hostKey);
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'rooms', oldId), validRoomDoc(oldId, { hostKeyHash }));
    });

    const db = testEnv.unauthenticatedContext().firestore();
    const nowMs = Date.now();

    // Relay message allowed
    await assertSucceeds(
      setDoc(doc(db, 'rooms', oldId, 'relay_messages', 'r1'), {
        id: 'r1',
        senderId: 'peer-1',
        payload: '{"ok":true}',
        timestamp: nowMs,
        expireAt: Timestamp.fromMillis(nowMs + 60 * 60 * 1000),
      }),
    );

    // Signal allowed
    await assertSucceeds(
      setDoc(doc(db, 'rooms', oldId, 'nodes', 'peer-2', 'signals', 's1'), {
        id: 's1',
        roomCode: oldId,
        fromNodeId: 'peer-1',
        toNodeId: 'peer-2',
        type: 'peerJoin',
        timestamp: nowMs,
        expireAt: Timestamp.fromMillis(nowMs + 10 * 60 * 1000),
      }),
    );

    // Unproven lastUpdated allowed
    await assertSucceeds(
      updateDoc(doc(db, 'rooms', oldId), {
        lastUpdated: new Date().toISOString(),
      }),
    );

    // Host-proven campaignName update allowed
    const { writeBatch, serverTimestamp } = await import('firebase/firestore');
    const batch = writeBatch(db);
    batch.set(doc(db, 'rooms', oldId, 'hostProof', 'current'), {
      hostKey,
      at: serverTimestamp(),
    });
    batch.update(doc(db, 'rooms', oldId), {
      campaignName: 'Renamed Old Room',
    });
    await assertSucceeds(batch.commit());
  });
});
