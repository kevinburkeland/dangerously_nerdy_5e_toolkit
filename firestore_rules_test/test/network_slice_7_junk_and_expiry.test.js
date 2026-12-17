import test from 'node:test';
import assert from 'node:assert';
import crypto from 'node:crypto';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { createTestEnv } from '../test_helper.js';

const Timestamp = firebase.firestore.Timestamp;
const FieldValue = firebase.firestore.FieldValue;

function sha256Hex(str) {
  return crypto.createHash('sha256').update(str).digest('hex');
}

function seededRandomKeys(count, seedStart = 7000) {
  let state = seedStart >>> 0;
  const keys = [];
  for (let i = 0; i < count; i++) {
    state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
    const suffix = state.toString(36);
    keys.push(`extra_junk_${i}_${suffix}`);
  }
  return keys;
}

const ALLOWED_LOBBY_KEYS = [
  'roomCode',
  'code',
  'campaignId',
  'rulesetId',
  'campaignName',
  'hostKeyHash',
  'version',
  'createdAt',
  'lastUpdated',
  'expiresAt',
  'isStateless',
];

const UNPROVEN_ALLOWED_KEYS = new Set([
  'lastUpdated',
  'expiresAt',
  'isStateless',
  'version',
]);

test('Network slice 7: relay/signal junk, expiry caps, hosted lobby proof, and bounded queries', async (t) => {
  const testEnv = await createTestEnv();
  const hostKey = 'net7-host-key-0000-1111-2222-333344445555';
  const hostKeyHash = sha256Hex(hostKey);

  t.afterEach(async () => {
    await testEnv.clearFirestore();
  });

  t.after(async () => {
    await testEnv.cleanup();
  });

  async function seedHostedRoom(roomCode) {
    const now = new Date();
    const expires = new Date(now.getTime() + 30 * 24 * 3600 * 1000);
    await testEnv.withSecurityRulesDisabled(async (adminCtx) => {
      await adminCtx.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignId: 'camp_net7_1',
        rulesetId: 'dnd5e_2024',
        campaignName: 'Hosted Net7 Campaign',
        hostKeyHash,
        version: 1,
        createdAt: now.toISOString(),
        lastUpdated: now.toISOString(),
        expiresAt: expires.toISOString(),
        isStateless: true,
      });
    });
  }

  function validRelayData(id, overrides = {}) {
    const nowMs = Date.now();
    return {
      id,
      senderId: 'node_alice',
      payload: '{"type":"room_sync_full","payload":{}}',
      timestamp: nowMs,
      expireAt: Timestamp.fromMillis(nowMs + 60 * 60 * 1000),
      ...overrides,
    };
  }

  function validSignalData(roomCode, id, overrides = {}) {
    const nowMs = Date.now();
    return {
      id,
      roomCode,
      fromNodeId: 'node_alice',
      toNodeId: 'node_bob',
      type: 'offer',
      sdp: 'v=0\r\no=- 123 2 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n',
      candidate: {
        candidate: 'candidate:1 1 UDP 2122252543 192.0.2.1 54400 typ host',
        sdpMid: '0',
        sdpMLineIndex: 0,
      },
      timestamp: nowMs,
      expireAt: Timestamp.fromMillis(nowMs + 10 * 60 * 1000),
      ...overrides,
    };
  }

  // =========================================================================
  // Fix 4.1: Relay messages
  // =========================================================================
  await t.test('valid relay message in an existing room: allowed', async () => {
    await seedHostedRoom('RELAY1');
    const db = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(
      db.collection('rooms').doc('RELAY1').collection('relay_messages').doc('m1').set(validRelayData('m1')),
    );
  });

  await t.test('relay message in a room that does not exist: denied', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc('NO_SUCH_ROOM').collection('relay_messages').doc('m1').set(validRelayData('m1')),
    );
  });

  await t.test('relay message with any extra key (20 seeded random keys): denied', async () => {
    await seedHostedRoom('RELAY2');
    const db = testEnv.unauthenticatedContext().firestore();
    const extraKeys = seededRandomKeys(20, 4101);
    for (let i = 0; i < extraKeys.length; i++) {
      const key = extraKeys[i];
      const id = `m_extra_${i}`;
      const data = validRelayData(id, { [key]: `junk_val_${i}` });
      await assertFails(
        db.collection('rooms').doc('RELAY2').collection('relay_messages').doc(id).set(data),
      ).catch((err) => {
        throw new Error(`Seed index ${i} extra key "${key}" was unexpectedly allowed: ${err}`);
      });
    }
  });

  await t.test('relay expireAt boundaries: +1h 59m allowed, +2h 1m and year 9999 denied', async () => {
    await seedHostedRoom('RELAY3');
    const db = testEnv.unauthenticatedContext().firestore();
    const nowMs = Date.now();
    await assertSucceeds(
      db.collection('rooms').doc('RELAY3').collection('relay_messages').doc('m_ok').set(
        validRelayData('m_ok', { expireAt: Timestamp.fromMillis(nowMs + 119 * 60 * 1000) }),
      ),
    );
    await assertFails(
      db.collection('rooms').doc('RELAY3').collection('relay_messages').doc('m_2h1m').set(
        validRelayData('m_2h1m', { expireAt: Timestamp.fromMillis(nowMs + 121 * 60 * 1000) }),
      ),
    );
    await assertFails(
      db.collection('rooms').doc('RELAY3').collection('relay_messages').doc('m_9999').set(
        validRelayData('m_9999', { expireAt: Timestamp.fromDate(new Date('9999-12-31T23:59:59Z')) }),
      ),
    );
  });

  await t.test('relay timestamp future cap: +9 min allowed, +11 min denied', async () => {
    await seedHostedRoom('RELAY4');
    const db = testEnv.unauthenticatedContext().firestore();
    const nowMs = Date.now();
    await assertSucceeds(
      db.collection('rooms').doc('RELAY4').collection('relay_messages').doc('m_9m').set(
        validRelayData('m_9m', { timestamp: nowMs + 9 * 60 * 1000 }),
      ),
    );
    await assertFails(
      db.collection('rooms').doc('RELAY4').collection('relay_messages').doc('m_11m').set(
        validRelayData('m_11m', { timestamp: nowMs + 11 * 60 * 1000 }),
      ),
    );
  });

  // =========================================================================
  // Fix 4.2: Signals
  // =========================================================================
  await t.test('valid signals (with and without sdp/candidate) in an existing room: allowed', async () => {
    await seedHostedRoom('SIG1');
    const db = testEnv.unauthenticatedContext().firestore();
    const ref = db.collection('rooms').doc('SIG1').collection('nodes').doc('node_bob').collection('signals');

    await assertSucceeds(ref.doc('s_both').set(validSignalData('SIG1', 's_both')));

    const noSdp = validSignalData('SIG1', 's_nosdp');
    delete noSdp.sdp;
    await assertSucceeds(ref.doc('s_nosdp').set(noSdp));

    const noCand = validSignalData('SIG1', 's_nocand');
    delete noCand.candidate;
    await assertSucceeds(ref.doc('s_nocand').set(noCand));

    const minimal = validSignalData('SIG1', 's_min', { type: 'peerJoin' });
    delete minimal.sdp;
    delete minimal.candidate;
    await assertSucceeds(ref.doc('s_min').set(minimal));
  });

  await t.test('signal in a room that does not exist: denied', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      db.collection('rooms').doc('NO_ROOM_SIG').collection('nodes').doc('node_bob').collection('signals').doc('s1').set(
        validSignalData('NO_ROOM_SIG', 's1'),
      ),
    );
  });

  await t.test('signal with any extra top-level key (20 seeded random keys): denied', async () => {
    await seedHostedRoom('SIG2');
    const db = testEnv.unauthenticatedContext().firestore();
    const ref = db.collection('rooms').doc('SIG2').collection('nodes').doc('node_bob').collection('signals');
    const extraKeys = seededRandomKeys(20, 4201);
    for (let i = 0; i < extraKeys.length; i++) {
      const key = extraKeys[i];
      const id = `s_extra_${i}`;
      const data = validSignalData('SIG2', id, { [key]: `junk_${i}` });
      await assertFails(ref.doc(id).set(data)).catch((err) => {
        throw new Error(`Seed index ${i} extra signal key "${key}" was unexpectedly allowed: ${err}`);
      });
    }
  });

  await t.test('signal with extra key inside candidate: denied', async () => {
    await seedHostedRoom('SIG3');
    const db = testEnv.unauthenticatedContext().firestore();
    const ref = db.collection('rooms').doc('SIG3').collection('nodes').doc('node_bob').collection('signals');
    const data = validSignalData('SIG3', 's_cand_junk', {
      candidate: {
        candidate: 'candidate:1 1 UDP 1 192.0.2.1 54400 typ host',
        sdpMid: '0',
        sdpMLineIndex: 0,
        junkField: 'x'.repeat(100),
      },
    });
    await assertFails(ref.doc('s_cand_junk').set(data));
  });

  await t.test('signal without expireAt: denied', async () => {
    await seedHostedRoom('SIG4');
    const db = testEnv.unauthenticatedContext().firestore();
    const ref = db.collection('rooms').doc('SIG4').collection('nodes').doc('node_bob').collection('signals');
    const data = validSignalData('SIG4', 's_no_exp');
    delete data.expireAt;
    await assertFails(ref.doc('s_no_exp').set(data));
  });

  await t.test('signal expireAt at +14 min: allowed', async () => {
    await seedHostedRoom('SIG5');
    const db = testEnv.unauthenticatedContext().firestore();
    const ref = db.collection('rooms').doc('SIG5').collection('nodes').doc('node_bob').collection('signals');
    const nowMs = Date.now();
    await assertSucceeds(
      ref.doc('s_14m').set(validSignalData('SIG5', 's_14m', {
        expireAt: Timestamp.fromMillis(nowMs + 14 * 60 * 1000),
      })),
    );
  });

  await t.test('signal expireAt 16 minutes in the future: denied', async () => {
    await seedHostedRoom('SIG6');
    const db = testEnv.unauthenticatedContext().firestore();
    const ref = db.collection('rooms').doc('SIG6').collection('nodes').doc('node_bob').collection('signals');
    const nowMs = Date.now();
    await assertFails(
      ref.doc('s_16m').set(validSignalData('SIG6', 's_16m', {
        expireAt: Timestamp.fromMillis(nowMs + 16 * 60 * 1000),
      })),
    );
  });

  await t.test('signal timestamp at +11 min: denied', async () => {
    await seedHostedRoom('SIG7');
    const db = testEnv.unauthenticatedContext().firestore();
    const ref = db.collection('rooms').doc('SIG7').collection('nodes').doc('node_bob').collection('signals');
    const nowMs = Date.now();
    await assertFails(
      ref.doc('s_11m').set(validSignalData('SIG7', 's_11m', {
        timestamp: nowMs + 11 * 60 * 1000,
      })),
    );
  });

  await t.test('stranger can delete a signal: allowed, by design until Network slice 8', async () => {
    await seedHostedRoom('SIG8');
    const db = testEnv.unauthenticatedContext().firestore();
    const docRef = db.collection('rooms').doc('SIG8').collection('nodes').doc('node_bob').collection('signals').doc('s_del');
    await assertSucceeds(docRef.set(validSignalData('SIG8', 's_del')));
    await assertSucceeds(docRef.delete());
  });

  // =========================================================================
  // Fix 4.3: Hosted room lobby changes need host proof
  // =========================================================================
  await t.test('hosted room lobby key law: unauthenticated updates restricted to four keys', async () => {
    const db = testEnv.unauthenticatedContext().firestore();

    const changedValues = {
      roomCode: 'hosted1', // different casing
      code: 'hosted1',
      campaignId: 'camp_hijacked',
      rulesetId: 'dnd5e_2014',
      campaignName: 'Vandalized Name',
      hostKeyHash: sha256Hex('other-host-key'),
      version: 2,
      createdAt: new Date(Date.now() - 10000).toISOString(),
      lastUpdated: new Date(Date.now() + 5000).toISOString(),
      expiresAt: new Date(Date.now() + 29 * 24 * 3600 * 1000).toISOString(),
      isStateless: false,
    };

    for (const key of ALLOWED_LOBBY_KEYS) {
      const roomCode = `HL_${key}`.slice(0, 20);
      await seedHostedRoom(roomCode);
      const roomRef = db.collection('rooms').doc(roomCode);
      if (UNPROVEN_ALLOWED_KEYS.has(key)) {
        await assertSucceeds(roomRef.update({ [key]: changedValues[key] })).catch((err) => {
          throw new Error(`Expected unproven update of "${key}" to succeed: ${err}`);
        });
      } else {
        await assertFails(roomRef.update({ [key]: changedValues[key] })).catch((err) => {
          throw new Error(`Expected unproven update of "${key}" on hosted room to be DENIED, but it succeeded: ${err}`);
        });
      }
    }

    // Version +2 and -1 without host proof must be denied; +1 allowed
    await seedHostedRoom('HL_VER');
    const verRef = db.collection('rooms').doc('HL_VER');
    await assertFails(verRef.update({ version: 3 }));
    await assertFails(verRef.update({ version: 0 }));
    await assertSucceeds(verRef.update({ version: FieldValue.increment(1) }));

    // With fresh host proof, changing campaignName, campaignId, rulesetId, createdAt succeeds
    await seedHostedRoom('HL_PROOF');
    const proofBatch = db.batch();
    proofBatch.set(db.collection('rooms').doc('HL_PROOF').collection('hostProof').doc('current'), {
      hostKey,
      at: FieldValue.serverTimestamp(),
    });
    proofBatch.update(db.collection('rooms').doc('HL_PROOF'), {
      campaignName: 'Legit DM Rename',
      campaignId: 'camp_net7_2',
      rulesetId: 'dnd5e_2014',
      createdAt: new Date().toISOString(),
      lastUpdated: new Date().toISOString(),
    });
    await assertSucceeds(proofBatch.commit());

    // Replay legitimate player-side write sites on hosted room (all must succeed)
    await seedHostedRoom('HL_PLAY');
    const playRef = db.collection('rooms').doc('HL_PLAY');
    const nowIso = new Date().toISOString();
    const expIso = new Date(Date.now() + 30 * 24 * 3600 * 1000).toISOString();
    // 1. Signaling / fallback adapter lease refresh
    await assertSucceeds(playRef.update({ isStateless: true, lastUpdated: nowIso, expiresAt: expIso }));
    // 2. PartyRoomService.linkCharacterToCampaign (rewrites unchanged roomCode/code/campaignName + version +1)
    await assertSucceeds(playRef.set({
      roomCode: 'HL_PLAY',
      code: 'HL_PLAY',
      campaignName: 'Hosted Net7 Campaign',
      version: FieldValue.increment(1),
      lastUpdated: nowIso,
      expiresAt: expIso,
    }, { merge: true }));
    // 3. PartyRoomService.leaveCampaign / setActiveCharacter
    await assertSucceeds(playRef.set({
      roomCode: 'HL_PLAY',
      code: 'HL_PLAY',
      campaignName: 'Hosted Net7 Campaign',
      lastUpdated: nowIso,
    }, { merge: true }));
    // 4. DiceRoomService._touchRoomInFirestore
    await assertSucceeds(playRef.update({ lastUpdated: nowIso }));
  });

  // =========================================================================
  // Fix 4.4: Bounded 100-doc query shape works in Firestore without composite index
  // =========================================================================
  await t.test('bounded relay query over 150 messages returns at most 100 newest documents', async () => {
    await seedHostedRoom('BOUND1');
    const baseMs = Date.now() - 20000;
    await testEnv.withSecurityRulesDisabled(async (adminCtx) => {
      const col = adminCtx.firestore().collection('rooms').doc('BOUND1').collection('relay_messages');
      const batch = adminCtx.firestore().batch();
      for (let i = 0; i < 150; i++) {
        batch.set(col.doc(`m_${String(i).padStart(3, '0')}`), {
          id: `m_${String(i).padStart(3, '0')}`,
          senderId: 'node_alice',
          payload: `{"seq":${i}}`,
          timestamp: baseMs + i * 100,
          expireAt: Timestamp.fromMillis(Date.now() + 3600 * 1000),
        });
      }
      await batch.commit();
    });

    const db = testEnv.unauthenticatedContext().firestore();
    const snap = await assertSucceeds(
      db.collection('rooms')
        .doc('BOUND1')
        .collection('relay_messages')
        .where('timestamp', '>=', baseMs)
        .orderBy('timestamp')
        .limitToLast(100)
        .get(),
    );
    assert.strictEqual(snap.docs.length, 100);
    assert.strictEqual(snap.docs[0].id, 'm_050');
    assert.strictEqual(snap.docs[99].id, 'm_149');
  });
});
