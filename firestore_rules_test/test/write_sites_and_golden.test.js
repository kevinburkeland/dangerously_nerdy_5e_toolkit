import test from 'node:test';
import assert from 'node:assert';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import crypto from 'node:crypto';
import firebase from 'firebase/compat/app';
import 'firebase/compat/firestore';
import { assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { createTestEnv } from '../test_helper.js';

const FieldValue = firebase.firestore.FieldValue;
const Timestamp = firebase.firestore.Timestamp;

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const FIXTURES_DIR = path.resolve(__dirname, '..', '..', 'test', 'fixtures', 'firestore_payloads');

function sha256Hex(str) {
  return crypto.createHash('sha256').update(str).digest('hex');
}

function loadFixture(filename) {
  const raw = fs.readFileSync(path.join(FIXTURES_DIR, filename), 'utf8');
  return JSON.parse(raw);
}

function preparePayload(raw) {
  const data = JSON.parse(JSON.stringify(raw));
  for (const [key, val] of Object.entries(data)) {
    if (val && typeof val === 'object' && val.__timestamp__) {
      const dt = new Date(val.__timestamp__);
      if (key === 'expireAt' && dt <= new Date()) {
        const ttlMs = typeof data.type === 'string' ? 10 * 60 * 1000 : 3600 * 1000;
        data[key] = Timestamp.fromDate(new Date(Date.now() + ttlMs));
      } else {
        data[key] = Timestamp.fromDate(dt);
      }
    }
  }
  if (typeof data.timestamp === 'number') {
    data.timestamp = Date.now();
  }
  return data;
}

test('Write Sites and Golden Payloads Test Suite (R6)', async (t) => {
  const testEnv = await createTestEnv();

  const validHostKey = 'e4a29c10-1234-5678-abcd-001122334455';
  const validHostKeyHash = sha256Hex(validHostKey);

  t.afterEach(async () => {
    await testEnv.clearFirestore();
  });

  t.after(async () => {
    await testEnv.cleanup();
  });

  // =========================================================================
  // 1. GOLDEN PAYLOADS TESTS
  // =========================================================================
  await t.test('Golden Payload: lobby_hosted.json is ALLOWED on create', async () => {
    const raw = loadFixture('lobby_hosted.json');
    const data = preparePayload(raw);
    const roomCode = data.roomCode;

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(unauthDb.collection('rooms').doc(roomCode).set(data));
  });

  await t.test('Golden Payload: lobby_hostless.json is ALLOWED on create', async () => {
    const raw = loadFixture('lobby_hostless.json');
    const data = preparePayload(raw);
    const roomCode = data.roomCode;

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(unauthDb.collection('rooms').doc(roomCode).set(data));
  });

  await t.test('Golden Payload: party_loot_item.json is DENIED on create in loot subcollection', async () => {
    const roomCode = 'ROOM_GLOOT';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Golden Loot Room',
        hostKeyHash: validHostKeyHash,
      });
    });

    const raw = loadFixture('party_loot_item.json');
    const data = preparePayload(raw);

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).collection('loot').doc(data.id).set(data)
    );
  });

  await t.test('Golden Payload: party_event.json is DENIED on create in events subcollection', async () => {
    const roomCode = 'ROOM_GEVT';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Golden Event Room',
        hostKeyHash: validHostKeyHash,
      });
    });

    const raw = loadFixture('party_event.json');
    const data = preparePayload(raw);
    data.roomCode = roomCode;

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).collection('events').doc('evt_golden_1').set(data)
    );
  });

  await t.test('Golden Payload: signaling_message.json is ALLOWED on create in nodes signals subcollection', async () => {
    const roomCode = 'ROOM_GSIG';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Golden Signal Room',
        hostKeyHash: validHostKeyHash,
      });
    });

    const raw = loadFixture('signaling_message.json');
    const data = preparePayload(raw);
    data.roomCode = roomCode;

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(
      unauthDb
        .collection('rooms')
        .doc(roomCode)
        .collection('nodes')
        .doc(data.toNodeId)
        .collection('signals')
        .doc(data.id)
        .set(data)
    );
  });

  await t.test('Golden Payload: room_roll.json is DENIED on create in rolls subcollection', async () => {
    const roomCode = 'ROOM_GROLL';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Golden Roll Room',
        hostKeyHash: validHostKeyHash,
      });
    });

    const raw = loadFixture('room_roll.json');
    const data = preparePayload(raw);
    data.roomCode = roomCode;

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).collection('rolls').doc('roll_golden_1').set(data)
    );
  });

  await t.test('Golden Payload: relay_message.json is ALLOWED on create in relay_messages subcollection', async () => {
    const roomCode = 'ROOM_GRELAY';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Golden Relay Room',
        hostKeyHash: validHostKeyHash,
      });
    });

    const raw = loadFixture('relay_message.json');
    const data = preparePayload(raw);

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(
      unauthDb
        .collection('rooms')
        .doc(roomCode)
        .collection('relay_messages')
        .doc(data.id)
        .set(data)
    );
  });

  // =========================================================================
  // 2. APP WRITE SITES (HAND-CRAFTED FROM DART CALL SITES)
  // =========================================================================

  // lib/services/party/party_room_service.dart: createCampaign
  await t.test('party_room_service.dart: createCampaign write is ALLOWED', async () => {
    const roomCode = 'ROOM-QUGXZ2J5G5G3W43N2BFE4LM8UL';
    const payload = {
      roomCode,
      campaignName: 'New Adventure',
      hostKeyHash: validHostKeyHash,
      version: 1,
      lastUpdated: '2026-10-19T12:00:00.000Z',
      expiresAt: '2026-11-19T12:00:00.000Z',
      campaignId: 'camp-created-1',
      rulesetId: 'dnd5e_2024',
    };

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(unauthDb.collection('rooms').doc(roomCode).set(payload));
  });

  // lib/services/party/party_room_service.dart: joinCampaign
  await t.test('party_room_service.dart: joinCampaign merge write is ALLOWED', async () => {
    const roomCode = 'ROOM_JOIN_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Existing Campaign',
        hostKeyHash: validHostKeyHash,
        version: 1,
        lastUpdated: '2026-10-19T12:00:00.000Z',
        expiresAt: '2026-11-19T12:00:00.000Z',
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    // In joinCampaign: updatedLobby.toMap() with SetOptions(merge: true)
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).set(
        {
          version: 2,
          lastUpdated: '2026-10-19T12:10:00.000Z',
          expiresAt: '2026-11-19T12:10:00.000Z',
        },
        { merge: true }
      )
    );
  });

  // lib/services/party/party_room_service.dart: ensureRoomExists (lease touch)
  await t.test('party_room_service.dart: ensureRoomExists lease touch write is ALLOWED', async () => {
    const roomCode = 'ROOM_TOUCH_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: 'Lease Campaign',
        hostKeyHash: validHostKeyHash,
        lastUpdated: '2026-10-19T10:00:00.000Z',
        expiresAt: '2026-11-19T10:00:00.000Z',
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).update({
        lastUpdated: '2026-10-19T12:00:00.000Z',
        expiresAt: '2026-11-19T12:00:00.000Z',
        isStateless: false,
      })
    );
  });

  // lib/services/party/party_room_service.dart: linkCharacterToCampaign
  await t.test('party_room_service.dart: linkCharacterToCampaign merge write with FieldValue.increment is ALLOWED', async () => {
    const roomCode = 'ROOM_LINK_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: 'Link Campaign',
        hostKeyHash: validHostKeyHash,
        version: 1,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).set(
        {
          roomCode,
          code: roomCode,
          campaignName: 'Link Campaign',
          version: FieldValue.increment(1),
          lastUpdated: '2026-10-19T12:15:00.000Z',
          expiresAt: '2026-11-19T12:15:00.000Z',
        },
        { merge: true }
      )
    );
  });

  // lib/services/party/party_room_service.dart: legacy updateCharacterTelemetry
  await t.test('party_room_service.dart: legacy updateCharacterTelemetry merge write is DENIED', async () => {
    const roomCode = 'ROOM_TELEM_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Telemetry Campaign',
        hostKeyHash: validHostKeyHash,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).set(
        {
          roomCode,
          partyTelemetry: {
            'thorin-slug': { currentHp: 38, maxHp: 45 },
          },
          sharedCharacters: {
            'thorin-slug': { currentHp: 38, maxHp: 45 },
          },
          lastUpdated: '2026-10-19T12:20:00.000Z',
        },
        { merge: true }
      )
    );
  });

  // lib/services/party/party_room_service.dart: legacy rehydrateCampaign (lobby + loot batch)
  await t.test('party_room_service.dart: legacy rehydrateCampaign batch write with loot is DENIED', async () => {
    const roomCode = 'ROOM_REHYD_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Rehydrate Campaign',
        hostKeyHash: validHostKeyHash,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    const docRef = unauthDb.collection('rooms').doc(roomCode);
    const lootDoc = docRef.collection('loot').doc('loot-rehyd-1');

    const batch = unauthDb.batch();
    batch.set(
      docRef,
      {
        roomCode,
        campaignName: 'Rehydrate Campaign',
        hostKeyHash: validHostKeyHash,
        version: 2,
        lastUpdated: '2026-10-19T12:25:00.000Z',
      },
      { merge: true }
    );
    batch.set(lootDoc, {
      id: 'loot-rehyd-1',
      name: 'Sunblade',
      gpValue: 5000,
    });

    await assertFails(batch.commit());
  });

  // lib/services/party/party_room_service.dart: legacy leaveCampaign with activePlayers
  await t.test('party_room_service.dart: legacy leaveCampaign write with FieldValue.arrayRemove is DENIED', async () => {
    const roomCode = 'ROOM_LEAVE_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: 'Leave Campaign',
        hostKeyHash: validHostKeyHash,
        activePlayers: ['DM', 'Bob'],
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).set(
        {
          roomCode,
          code: roomCode,
          campaignName: 'Leave Campaign',
          activePlayers: FieldValue.arrayRemove('Bob'),
          lastUpdated: '2026-10-19T12:30:00.000Z',
        },
        { merge: true }
      )
    );
  });

  // lib/services/party/party_room_service.dart: legacy setActiveCharacter with activePlayers
  await t.test('party_room_service.dart: legacy setActiveCharacter write with FieldValue.arrayUnion is DENIED', async () => {
    const roomCode = 'ROOM_SETACT_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: 'Active Character Campaign',
        hostKeyHash: validHostKeyHash,
        activePlayers: ['DM'],
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).set(
        {
          roomCode,
          code: roomCode,
          campaignName: 'Active Character Campaign',
          activePlayers: FieldValue.arrayUnion('Gimli'),
          lastUpdated: '2026-10-19T12:35:00.000Z',
        },
        { merge: true }
      )
    );
  });

  // lib/services/party/party_room_service.dart: deleteCampaign
  await t.test('party_room_service.dart: deleteCampaign with host proof batch is ALLOWED', async () => {
    const roomCode = 'ROOM_DEL_SEAM';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Delete Seam Campaign',
        hostKeyHash: validHostKeyHash,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    const roomRef = unauthDb.collection('rooms').doc(roomCode);
    const proofRef = roomRef.collection('hostProof').doc('current');

    const batch = unauthDb.batch();
    batch.set(proofRef, { hostKey: validHostKey, at: FieldValue.serverTimestamp() });
    batch.delete(roomRef);

    await assertSucceeds(batch.commit());
  });

  // lib/services/party/party_room_service.dart: flushOutbox (createRoom allowed; legacy loot batch denied)
  await t.test('party_room_service.dart: flushOutbox createRoom is ALLOWED and legacy addLoot/claimLoot batch is DENIED', async () => {
    const roomCode = 'ROOM-WZU7BGYHBTHC6TEHZ35TMK8YG2';
    const unauthDb = testEnv.unauthenticatedContext().firestore();

    // 1. Replay createRoom
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Outbox Campaign',
        hostKeyHash: validHostKeyHash,
      })
    );

    // 2. Replay legacy addLoot and claimLoot in a batch -> DENIED
    const docRef = unauthDb.collection('rooms').doc(roomCode);
    const lootDoc = docRef.collection('loot').doc('loot-outbox-1');

    const batch = unauthDb.batch();
    batch.set(lootDoc, {
      id: 'loot-outbox-1',
      name: 'Cloak of Elvenkind',
      gpValue: 250,
    });
    batch.set(
      lootDoc,
      {
        claimedByPlayer: 'Legolas',
      },
      { merge: true }
    );

    await assertFails(batch.commit());
  });

  // lib/services/party/party_room_service.dart: legacy loot CRUD & conflict resolutions
  await t.test('party_room_service.dart: legacy loot CRUD & conflict resolutions are DENIED', async () => {
    const roomCode = 'ROOM_LOOT_OPS';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      const r = adminContext.firestore().collection('rooms').doc(roomCode);
      await r.set({
        roomCode,
        campaignName: 'Loot Ops Campaign',
        hostKeyHash: validHostKeyHash,
      });
      await r.collection('loot').doc('loot-op-existing').set({
        id: 'loot-op-existing',
        name: 'Boots of Speed',
        gpValue: 400,
        count: 1,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    const lootRef = unauthDb.collection('rooms').doc(roomCode).collection('loot').doc('loot-op-1');
    const existingLootRef = unauthDb.collection('rooms').doc(roomCode).collection('loot').doc('loot-op-existing');

    // addLootItem -> DENIED
    await assertFails(
      lootRef.set({
        id: 'loot-op-1',
        name: 'Boots of Speed',
        gpValue: 400,
        count: 1,
      })
    );

    // claimLootItem (update) -> DENIED
    await assertFails(
      existingLootRef.update({
        claimedByPlayer: 'Flash',
      })
    );

    // toggleAttunement / archiveLootItem / restoreLootItem -> DENIED
    await assertFails(
      existingLootRef.set(
        {
          id: 'loot-op-existing',
          name: 'Boots of Speed',
          gpValue: 400,
          count: 1,
          claimedByPlayer: null,
        },
        { merge: true }
      )
    );
  });

  // lib/services/party/party_room_service.dart: legacy logEvent
  await t.test('party_room_service.dart: legacy logEvent write is DENIED', async () => {
    const roomCode = 'ROOM_LOG_EVT';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        campaignName: 'Event Log Campaign',
        hostKeyHash: validHostKeyHash,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).collection('events').doc('evt-100').set({
        roomCode,
        type: 'lootClaimed',
        playerName: 'Gimli',
        details: 'Gimli claimed Boots of Speed',
      })
    );
  });

  // lib/infrastructure/adapters/p2p/firebase_signaling_adapter.dart: initialize (refresh existing room), _sendSignal, _deletePath
  await t.test('firebase_signaling_adapter.dart: existing room refresh, _sendSignal and _deletePath are ALLOWED', async () => {
    const roomCode = 'ROOM_SIG_ADAPT';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: `Campaign ${roomCode}`,
        hostKeyHash: validHostKeyHash,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();

    // initialize refresh on existing room
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).update({
        lastUpdated: '2026-10-19T12:00:00.000Z',
        expiresAt: '2026-11-19T12:00:00.000Z',
      })
    );

    // _sendSignal
    const signalDoc = unauthDb
      .collection('rooms')
      .doc(roomCode)
      .collection('nodes')
      .doc('target-node-99')
      .collection('signals')
      .doc('sig-uuid-1');

    await assertSucceeds(
      signalDoc.set({
        id: 'sig-uuid-1',
        roomCode,
        fromNodeId: 'source-node-1',
        toNodeId: 'target-node-99',
        type: 'offer',
        sdp: 'v=0\r\ntest-sdp',
        timestamp: Date.now(),
        expireAt: Timestamp.fromDate(new Date(Date.now() + 10 * 60 * 1000)),
      })
    );

    // _deletePath (delete signal)
    await assertSucceeds(signalDoc.delete());
  });

  // lib/infrastructure/adapters/p2p/firebase_fallback_adapter.dart: initializeRoom (refresh existing room), broadcastPayload
  await t.test('firebase_fallback_adapter.dart: existing room refresh and broadcastPayload are ALLOWED', async () => {
    const roomCode = 'ROOM_FALLBACK_1';
    await testEnv.withSecurityRulesDisabled(async (adminContext) => {
      await adminContext.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: `Campaign ${roomCode}`,
        hostKeyHash: validHostKeyHash,
      });
    });

    const unauthDb = testEnv.unauthenticatedContext().firestore();

    // initializeRoom refresh on existing room
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).update({
        lastUpdated: '2026-10-19T12:00:00.000Z',
        expiresAt: '2026-11-19T12:00:00.000Z',
      })
    );

    // broadcastPayload
    await assertSucceeds(
      unauthDb
        .collection('rooms')
        .doc(roomCode)
        .collection('relay_messages')
        .doc('relay-msg-1')
        .set({
          id: 'relay-msg-1',
          senderId: 'source-node-1',
          payload: '{"delta":123}',
          timestamp: Date.now(),
          expireAt: Timestamp.fromDate(new Date(Date.now() + 3600 * 1000)),
        })
    );
  });

  // R8: relay_messages payload size boundary check
  await t.test('R8: relay_messages size boundary: 999,999 characters is ALLOWED, 1,000,000 characters is DENIED', async () => {
    const roomCode = 'ROOM_RELAY_SIZE_BOUND';
    const unauthDb = testEnv.unauthenticatedContext().firestore();

    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: `Relay Size ${roomCode}`,
        lastUpdated: '2026-10-19T12:00:00.000Z',
        expiresAt: '2026-11-19T12:00:00.000Z',
      });
    });

    // 999,999 characters: ALLOWED
    const payload999k = 'x'.repeat(999999);
    await assertSucceeds(
      unauthDb
        .collection('rooms')
        .doc(roomCode)
        .collection('relay_messages')
        .doc('relay-msg-allowed')
        .set({
          id: 'relay-msg-allowed',
          senderId: 'source-node-1',
          payload: payload999k,
          timestamp: Date.now(),
          expireAt: Timestamp.fromDate(new Date(Date.now() + 3600 * 1000)),
        })
    );

    // 1,000,000 characters: DENIED
    const payload1m = 'x'.repeat(1000000);
    await assertFails(
      unauthDb
        .collection('rooms')
        .doc(roomCode)
        .collection('relay_messages')
        .doc('relay-msg-denied')
        .set({
          id: 'relay-msg-denied',
          senderId: 'source-node-1',
          payload: payload1m,
          timestamp: Date.now(),
          expireAt: Timestamp.fromDate(new Date(Date.now() + 3600 * 1000)),
        })
    );
  });

  // lib/services/dice_room_service.dart: _touchRoomInFirestore allowed; legacy broadcastRoll denied
  await t.test('dice_room_service.dart: _touchRoomInFirestore is ALLOWED and legacy broadcastRoll is DENIED', async () => {
    const roomCode = 'ROOM-XD8MMHHASRMSCUMTNWYBBH4TE7';
    const unauthDb = testEnv.unauthenticatedContext().firestore();

    // 1. _touchRoomInFirestore when doc does not exist
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).set({
        roomCode,
        code: roomCode,
        campaignName: `Dice Room ${roomCode}`,
        createdAt: '2026-10-19T12:00:00.000Z',
        lastUpdated: '2026-10-19T12:00:00.000Z',
        expiresAt: '2026-11-19T12:00:00.000Z',
      })
    );

    // 2. _touchRoomInFirestore when doc exists (lease touch only)
    await assertSucceeds(
      unauthDb.collection('rooms').doc(roomCode).update({
        lastUpdated: '2026-10-19T12:05:00.000Z',
      })
    );

    // 3. legacy broadcastRoll -> DENIED
    await assertFails(
      unauthDb.collection('rooms').doc(roomCode).collection('rolls').doc('roll-dice-1').set({
        roomCode,
        playerName: 'PlayerDice',
        total: 19,
        formulaString: '1d20+2',
        details: ['d20: 17 + 2 = 19'],
      })
    );
  });
});
