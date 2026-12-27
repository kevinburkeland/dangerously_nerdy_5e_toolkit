import { test, describe, before, after, beforeEach } from 'node:test';
import { readFileSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import { doc, setDoc, Timestamp } from 'firebase/firestore';

const __dirname = dirname(fileURLToPath(import.meta.url));
const RULES_PATH = resolve(__dirname, '../../firestore.rules');
const PROJECT_ID = 'demo-dnd5e';
const ROOM_ID = 'ROOM-CLOCK1';

describe('Network slice 8 Fix 2.2: fast-clock signal rejection', () => {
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
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, 'rooms', ROOM_ID), {
        isStateless: true,
        campaignName: 'Clock Test Room',
        lastUpdated: new Date().toISOString(),
        expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000).toISOString(),
      });
    });
  });

  test('signal stamped with server-correct clock (+10 min expireAt) is allowed', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    const nowMs = Date.now();
    await assertSucceeds(
      setDoc(doc(db, 'rooms', ROOM_ID, 'nodes', 'peer-b', 'signals', 'sig-ok'), {
        id: 'sig-ok',
        roomCode: ROOM_ID,
        fromNodeId: 'peer-a',
        toNodeId: 'peer-b',
        type: 'peerJoin',
        timestamp: nowMs,
        expireAt: Timestamp.fromMillis(nowMs + 10 * 60 * 1000),
      }),
    );
  });

  test('signal stamped with clock 8 minutes fast (+18 min expireAt) is denied', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    const fastNowMs = Date.now() + 8 * 60 * 1000;
    await assertFails(
      setDoc(doc(db, 'rooms', ROOM_ID, 'nodes', 'peer-b', 'signals', 'sig-fast'), {
        id: 'sig-fast',
        roomCode: ROOM_ID,
        fromNodeId: 'peer-a',
        toNodeId: 'peer-b',
        type: 'peerJoin',
        timestamp: fastNowMs,
        expireAt: Timestamp.fromMillis(fastNowMs + 10 * 60 * 1000),
      }),
    );
  });
});
