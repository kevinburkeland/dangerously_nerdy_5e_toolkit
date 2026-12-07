import 'package:flutter_test/flutter_test.dart';
import 'package:vtt_engine_core/crdt/hybrid_logical_clock.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/animated_object.dart';
import 'package:vtt_engine_core/models/campaign_profile.dart';
import 'package:dangerously_nerdy_5e_toolkit/infrastructure/dtos/campaign_profile_dto.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/dm_screen_data.dart';
import 'package:dangerously_nerdy_5e_toolkit/domain/models/domain/session_graph_models.dart';

void main() {
  group('CampaignProfileDto Round-Trip & Migration Tests', () {
    test('Round-trip serialization preserves all fields', () {
      final now = DateTime.now();
      final domain = CampaignProfile(
        id: 'camp_roundtrip_1',
        name: 'The Lost Tomb',
        edition: DmRulesEdition.v2024,
        createdAt: now,
        lastPlayedAt: now,
        roomState: RoomNodeState.fromLists(
          roomId: 'r1',
          roomCode: 'TOMB',
          title: 'Tomb Entrance',
          activeEncounter: [
            EncounterParticipant(
              participantId: 'c1',
              entityLink: RoomEntityLink(
                refType: SessionRefType.monster,
                entityId: 'skeleton',
                displayName: 'Skeleton',
              ),
              currentHp: 13,
              maxHp: 13,
              initiativeScore: 14,
            ),
          ],
          activeMinions: [
            AnimatedObjectInstance(
              id: 'min1',
              name: 'Tiny Dagger',
              size: ObjectSize.tiny,
              currentHp: 20,
              maxHp: 20,
            ),
          ],
        ),
        partyCharacterIds: const ['char_alpha', 'char_beta'],
        pinnedRuleIds: const {'cover', 'flanking'},
        notesMarkdown: '# Note Heading',
        nodeId: 'test_node',
      );

      final dto = CampaignProfileDto.fromDomain(domain);
      final map = dto.toMap();
      final restoredDto = CampaignProfileDto.fromMap(map);
      final restoredDomain = restoredDto.toDomain();

      expect(restoredDomain.id, equals('camp_roundtrip_1'));
      expect(restoredDomain.name, equals('The Lost Tomb'));
      expect(restoredDomain.edition, equals(DmRulesEdition.v2024));
      expect(restoredDomain.partyCharacterIds,
          equals(['char_alpha', 'char_beta']));
      expect(restoredDomain.pinnedRuleIds, contains('cover'));
      expect(restoredDomain.notesMarkdown, equals('# Note Heading'));
      expect(restoredDomain.roomState.activeEncounter.length, equals(1));
      expect(restoredDomain.roomState.activeMinions.length, equals(1));
      expect(restoredDomain.roomState.activeMinions.first.name,
          equals('Tiny Dagger'));
    });

    test(
        'Migrates legacy partyRoster and activeMinions from root into proper locations',
        () {
      final legacyRaw = {
        'id': 'legacy_camp',
        'name': 'Old School Vault',
        'partyRoster': [
          {
            'id': {'slug': 'fighter_old', 'ruleset': 'v2024'},
            'name': 'Old Fighter',
            'speciesRef': {
              'slug': 'human',
              'refType': 'species',
              'displayName': 'Human'
            },
          },
        ],
        'activeMinions': [
          {
            'id': 'coin_1',
            'name': 'Flying Coin',
            'size': 'tiny',
            'currentHp': 20,
            'maxHp': 20,
          }
        ],
      };

      final dto = CampaignProfileDto.fromMap(legacyRaw);
      final domain = dto.toDomain();

      expect(domain.partyCharacterIds, equals(['fighter_old']));
      final legacyChars = CampaignProfileDto.extractLegacyCharacters(legacyRaw);
      expect(legacyChars.length, equals(1));
      expect(legacyChars.first.name, equals('Old Fighter'));
      expect(domain.roomState.activeMinions.length, equals(1));
      expect(domain.roomState.activeMinions.first.name, equals('Flying Coin'));
    });

    test('Preserves unparsed payload when character data is corrupted', () {
      final corruptRaw = {
        'id': 'corrupt_camp',
        'name': 'Corrupted Run',
        'partyRoster': [
          {'invalid_schema': true, 'id': 'broken_999'},
        ],
      };

      final dto = CampaignProfileDto.fromMap(corruptRaw);
      expect(dto.unparsedPartyRoster.length, equals(1));
      expect(dto.unparsedPartyRoster.first['id'], equals('broken_999'));

      final domain = dto.toDomain();
      expect(domain.partyCharacterIds.isEmpty, isTrue);
    });

    group('Strict Root Register Null Rejection (Pass 4.2.3)', () {
      final baseMap = {
        'id': 'camp_1',
        'name': 'Campaign One',
        'createdAt': DateTime.now().toIso8601String(),
        'lastPlayedAt': DateTime.now().toIso8601String(),
      };

      test('nameRegister: explicit null value throws FormatException', () {
        final map = {
          ...baseMap,
          'nameRegister': {
            'v': null,
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        expect(() => CampaignProfileDto.fromMap(map), throwsA(isA<FormatException>()));
      });

      test('nameRegister: missing value throws FormatException', () {
        final map = {
          ...baseMap,
          'nameRegister': {
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        expect(() => CampaignProfileDto.fromMap(map), throwsA(isA<FormatException>()));
      });

      test('nameRegister: valid non-null string is accepted', () {
        final map = {
          ...baseMap,
          'nameRegister': {
            'v': 'Authoritative Campaign Name',
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        final dto = CampaignProfileDto.fromMap(map);
        final profile = dto.toDomain();
        expect(profile.nameRegister.value, equals('Authoritative Campaign Name'));
        expect(profile.nameRegister.timestamp.physicalTime, equals(100));
      });

      test('nameRegister: absent register triggers deterministic legacy/genesis migration', () {
        final map = {...baseMap};
        final dto = CampaignProfileDto.fromMap(map);
        final profile = dto.toDomain();
        expect(profile.nameRegister.value, equals('Campaign One'));
        expect(profile.nameRegister.timestamp.nodeId, equals('genesis'));
      });

      test('Campaign notesRegister: explicit null value throws FormatException', () {
        final map = {
          ...baseMap,
          'notesRegister': {
            'v': null,
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        expect(() => CampaignProfileDto.fromMap(map), throwsA(isA<FormatException>()));
      });

      test('Campaign notesRegister: missing value throws FormatException', () {
        final map = {
          ...baseMap,
          'notesRegister': {
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        expect(() => CampaignProfileDto.fromMap(map), throwsA(isA<FormatException>()));
      });

      test('Campaign notesRegister: valid non-null string is accepted', () {
        final map = {
          ...baseMap,
          'notesRegister': {
            'v': 'Secret campaign GM notes',
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        final dto = CampaignProfileDto.fromMap(map);
        final profile = dto.toDomain();
        expect(profile.notesRegister.value, equals('Secret campaign GM notes'));
        expect(profile.notesRegister.timestamp.physicalTime, equals(100));
      });

      test('Campaign notesRegister: absent register triggers deterministic legacy/genesis migration', () {
        final map = {...baseMap};
        final dto = CampaignProfileDto.fromMap(map);
        final profile = dto.toDomain();
        expect(profile.notesRegister.value, equals(''));
        expect(profile.notesRegister.timestamp.nodeId, equals('genesis'));
      });

      test('RoomEntityLink.notesRegister keeps explicit null as valid authoritative clear', () {
        final linkMap = {
          'entityId': 'link_1',
          'notesRegister': {
            'v': null,
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        final link = RoomEntityLink.fromMap(linkMap);
        expect(link.notesRegister.value, isNull);
        expect(link.notes, isNull);
        expect(link.notesRegister.timestamp.physicalTime, equals(100));
      });

      test('RoomEntityLink.notesRegister: missing value key throws FormatException', () {
        final linkMap = {
          'entityId': 'link_1',
          'notesRegister': {
            'ts': {'physicalTime': 100, 'logicalCounter': 0, 'nodeId': 'n1'},
          },
        };
        expect(() => RoomEntityLink.fromMap(linkMap), throwsA(isA<FormatException>()));
      });
    });

    group('Party Status CRDT (Fix 3.3)', () {
      test('Fix 3.3: partyStatus round trip preserves adds, updates, and removals', () {
        const ts1 = HybridLogicalClock(physicalTime: 1000, logicalCounter: 1, nodeId: 'n1');
        const ts2 = HybridLogicalClock(physicalTime: 2000, logicalCounter: 1, nodeId: 'n1');
        const ts3 = HybridLogicalClock(physicalTime: 3000, logicalCounter: 1, nodeId: 'n2');

        final profile = CampaignProfile.initial(
          id: 'camp_ps_1',
          name: 'Status Campaign',
          nodeId: 'n1',
          edition: DmRulesEdition.v2024,
        )
            .withPartyStatus('char-a', '{"hp":10}', ts1)
            .withPartyStatus('char-a', '{"hp":8}', ts2)
            .withPartyStatus('char-b', '{"hp":20}', ts1)
            .withoutPartyStatus('char-b', ts3);

        final map = CampaignProfileDto.fromDomain(profile).toMap();
        expect(map.containsKey('partyStatus_crdt'), isTrue);

        final loaded = CampaignProfileDto.fromMap(map).toDomain();
        expect(loaded, equals(profile));
        expect(loaded.partyStatusOf('char-a'), equals('{"hp":8}'));
        expect(loaded.partyStatusOf('char-b'), isNull);
        expect(loaded.partyStatus.tombstones.containsKey('char-b'), isTrue);
      });

      test('Fix 3.3: malformed partyStatus_crdt throws FormatException naming partyStatus_crdt', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_ps_bad',
            name: 'Bad Status',
            nodeId: 'n1',
          ),
        ).toMap();

        expect(
          () => CampaignProfileDto.fromMap({...baseMap, 'partyStatus_crdt': 'not-a-map'}),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('partyStatus_crdt'),
            ),
          ),
        );

        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyStatus_crdt': {
              'items': {
                'char-a': {
                  'v': 123,
                  'ts': {'pt': 1000, 'lc': 0, 'n': 'n1'},
                },
              },
              'tombstones': <String, dynamic>{},
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('partyStatus_crdt'),
            ),
          ),
        );
      });

      test('Fix 3.3: missing partyStatus_crdt key loads with an empty partyStatus set', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_ps_empty',
            name: 'Legacy Empty Status',
            nodeId: 'n1',
          ),
        ).toMap();
        expect(baseMap.containsKey('partyStatus_crdt'), isFalse);

        final loaded = CampaignProfileDto.fromMap(baseMap).toDomain();
        expect(loaded.partyStatus.items, isEmpty);
        expect(loaded.partyStatus.tombstones, isEmpty);
      });

      test('Fix 2.3: partyStatus_crdt enforces core item slug length limit', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_ps_slug_lim',
            name: 'Slug Limit',
            nodeId: 'n1',
          ),
        ).toMap();
        final tsMap = const HybridLogicalClock(
          physicalTime: 1000,
          logicalCounter: 0,
          nodeId: 'n1',
        ).toMap();
        final atLimitSlug = 's' * CampaignProfile.maxPartyStatusSlugLength;
        final overLimitSlug = 's' * (CampaignProfile.maxPartyStatusSlugLength + 1);

        final okLoaded = CampaignProfileDto.fromMap({
          ...baseMap,
          'partyStatus_crdt': {
            'items': {
              atLimitSlug: {
                'v': '{"hp":10}',
                'ts': tsMap,
              },
            },
            'tombstones': <String, dynamic>{},
          },
        }).toDomain();
        expect(okLoaded.partyStatusOf(atLimitSlug), equals('{"hp":10}'));

        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyStatus_crdt': {
              'items': {
                overLimitSlug: {
                  'v': '{"hp":10}',
                  'ts': tsMap,
                },
              },
              'tombstones': <String, dynamic>{},
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('partyStatus_crdt'),
                contains('${CampaignProfile.maxPartyStatusSlugLength}'),
              ),
            ),
          ),
        );
      });

      test('Fix 2.3: partyStatus_crdt enforces core tombstone slug length limit', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_ps_tomb_lim',
            name: 'Tombstone Limit',
            nodeId: 'n1',
          ),
        ).toMap();
        final tsMap = const HybridLogicalClock(
          physicalTime: 1000,
          logicalCounter: 0,
          nodeId: 'n1',
        ).toMap();
        final atLimitSlug = 't' * CampaignProfile.maxPartyStatusSlugLength;
        final overLimitSlug = 't' * (CampaignProfile.maxPartyStatusSlugLength + 1);

        final okLoaded = CampaignProfileDto.fromMap({
          ...baseMap,
          'partyStatus_crdt': {
            'items': <String, dynamic>{},
            'tombstones': {
              atLimitSlug: tsMap,
            },
          },
        }).toDomain();
        expect(okLoaded.partyStatus.tombstones.containsKey(atLimitSlug), isTrue);

        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyStatus_crdt': {
              'items': <String, dynamic>{},
              'tombstones': {
                overLimitSlug: tsMap,
              },
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('partyStatus_crdt'),
                contains('${CampaignProfile.maxPartyStatusSlugLength}'),
              ),
            ),
          ),
        );
      });

      test('Fix 2.3: partyStatus_crdt enforces core status length limit', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_ps_val_lim',
            name: 'Status Length Limit',
            nodeId: 'n1',
          ),
        ).toMap();
        final tsMap = const HybridLogicalClock(
          physicalTime: 1000,
          logicalCounter: 0,
          nodeId: 'n1',
        ).toMap();
        final atLimitVal = 'v' * CampaignProfile.maxPartyStatusLength;
        final overLimitVal = 'v' * (CampaignProfile.maxPartyStatusLength + 1);

        final okLoaded = CampaignProfileDto.fromMap({
          ...baseMap,
          'partyStatus_crdt': {
            'items': {
              'char-ok': {
                'v': atLimitVal,
                'ts': tsMap,
              },
            },
            'tombstones': <String, dynamic>{},
          },
        }).toDomain();
        expect(okLoaded.partyStatusOf('char-ok')?.length, equals(CampaignProfile.maxPartyStatusLength));

        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyStatus_crdt': {
              'items': {
                'char-too-big': {
                  'v': overLimitVal,
                  'ts': tsMap,
                },
              },
              'tombstones': <String, dynamic>{},
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('partyStatus_crdt'),
                contains('${CampaignProfile.maxPartyStatusLength}'),
              ),
            ),
          ),
        );
      });
    });

    group('Party Loot & Event Limits (Net4 Fix 3.3)', () {
      test('Net4 Fix 3.3: partyLoot round trip preserves adds, updates, and removals', () {
        const ts1 = HybridLogicalClock(physicalTime: 1000, logicalCounter: 0, nodeId: 'n1');
        const ts2 = HybridLogicalClock(physicalTime: 2000, logicalCounter: 0, nodeId: 'n1');
        const ts3 = HybridLogicalClock(physicalTime: 3000, logicalCounter: 0, nodeId: 'n1');

        final profile = CampaignProfile.initial(
          id: 'camp_pl_1',
          name: 'Loot Campaign',
          nodeId: 'n1',
          edition: DmRulesEdition.v2024,
        )
            .withPartyLootItem('loot-a', '{"n":"Silver Ring"}', ts1)
            .withPartyLootItem('loot-a', '{"n":"Silver Ring +1"}', ts2)
            .withPartyLootItem('loot-b', '{"n":"Azurite"}', ts1)
            .withoutPartyLootItem('loot-b', ts3);

        final map = CampaignProfileDto.fromDomain(profile).toMap();
        expect(map.containsKey('partyLoot_crdt'), isTrue);

        final loaded = CampaignProfileDto.fromMap(map).toDomain();
        expect(loaded, equals(profile));
        expect(loaded.partyLootItemOf('loot-a'), equals('{"n":"Silver Ring +1"}'));
        expect(loaded.partyLootItemOf('loot-b'), isNull);
        expect(loaded.partyLoot.tombstones.containsKey('loot-b'), isTrue);
      });

      test('Net4 Fix 3.3: malformed partyLoot_crdt throws FormatException naming partyLoot_crdt', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_pl_bad',
            name: 'Bad Loot',
            nodeId: 'n1',
          ),
        ).toMap();
        final tsMap = const HybridLogicalClock(
          physicalTime: 1000,
          logicalCounter: 0,
          nodeId: 'n1',
        ).toMap();

        expect(
          () => CampaignProfileDto.fromMap({...baseMap, 'partyLoot_crdt': 'not-a-map'}),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('partyLoot_crdt'),
            ),
          ),
        );

        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyLoot_crdt': {
              'items': {
                'loot-a': {'v': 123, 'ts': tsMap},
              },
              'tombstones': <String, dynamic>{},
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('partyLoot_crdt'),
            ),
          ),
        );
      });

      test('Net4 Fix 3.3: missing partyLoot_crdt key loads with an empty partyLoot set', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_pl_empty',
            name: 'Legacy Empty Loot',
            nodeId: 'n1',
          ),
        ).toMap();
        expect(baseMap.containsKey('partyLoot_crdt'), isFalse);

        final loaded = CampaignProfileDto.fromMap(baseMap).toDomain();
        expect(loaded.partyLoot.items, isEmpty);
        expect(loaded.partyLoot.tombstones, isEmpty);
      });

      test('Net4 Fix 3.3: partyLoot_crdt enforces core id, tombstone id, and item length limits', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_pl_lim',
            name: 'Loot Limits',
            nodeId: 'n1',
          ),
        ).toMap();
        final tsMap = const HybridLogicalClock(
          physicalTime: 1000,
          logicalCounter: 0,
          nodeId: 'n1',
        ).toMap();
        final maxId = 'l' * CampaignProfile.maxPartyLootIdLength;
        final overId = 'l' * (CampaignProfile.maxPartyLootIdLength + 1);
        final maxVal = 'v' * CampaignProfile.maxPartyLootItemLength;
        final overVal = 'v' * (CampaignProfile.maxPartyLootItemLength + 1);

        // At limits: accepted
        final ok = CampaignProfileDto.fromMap({
          ...baseMap,
          'partyLoot_crdt': {
            'items': {
              maxId: {'v': maxVal, 'ts': tsMap},
            },
            'tombstones': {
              't' * CampaignProfile.maxPartyLootIdLength: tsMap,
            },
          },
        }).toDomain();
        expect(ok.partyLootItemOf(maxId)?.length, equals(CampaignProfile.maxPartyLootItemLength));

        // Over item id limit
        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyLoot_crdt': {
              'items': {
                overId: {'v': '{"n":"x"}', 'ts': tsMap},
              },
              'tombstones': <String, dynamic>{},
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('partyLoot_crdt'),
                contains('${CampaignProfile.maxPartyLootIdLength}'),
              ),
            ),
          ),
        );

        // Over tombstone id limit
        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyLoot_crdt': {
              'items': <String, dynamic>{},
              'tombstones': {overId: tsMap},
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('partyLoot_crdt'),
                contains('${CampaignProfile.maxPartyLootIdLength}'),
              ),
            ),
          ),
        );

        // Over item value length limit
        expect(
          () => CampaignProfileDto.fromMap({
            ...baseMap,
            'partyLoot_crdt': {
              'items': {
                'loot-big': {'v': overVal, 'ts': tsMap},
              },
              'tombstones': <String, dynamic>{},
            },
          }),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('partyLoot_crdt'),
                contains('${CampaignProfile.maxPartyLootItemLength}'),
              ),
            ),
          ),
        );
      });

      test('Net4 Fix 3.3: changeLog enforces core PartyEvent field types and length limits', () {
        final baseMap = CampaignProfileDto.fromDomain(
          CampaignProfile.initial(
            id: 'camp_ev_lim',
            name: 'Event Limits',
            nodeId: 'n1',
          ),
        ).toMap();

        final validAtLimit = {
          'id': 'i' * CampaignProfile.maxPartyEventIdLength,
          'roomCode': 'r' * CampaignProfile.maxPartyEventRoomCodeLength,
          'type': 't' * CampaignProfile.maxPartyEventTypeLength,
          'playerName': 'p' * CampaignProfile.maxPartyEventPlayerNameLength,
          'details': 'd' * CampaignProfile.maxPartyEventDetailsLength,
          'entityId': 'e' * CampaignProfile.maxPartyEventEntityIdLength,
          'timestamp': '2026-01-01T00:00:00.000Z',
        };
        final ok = CampaignProfileDto.fromMap({
          ...baseMap,
          'changeLog': [validAtLimit],
        }).toDomain();
        expect(ok.changeLog, hasLength(1));

        void expectBadEvent(Map<String, Object?> bad, String fieldName) {
          expect(
            () => CampaignProfileDto.fromMap({
              ...baseMap,
              'changeLog': [bad],
            }),
            throwsA(
              isA<FormatException>().having(
                (e) => e.message,
                'message',
                allOf(contains('changeLog'), contains(fieldName)),
              ),
            ),
            reason: 'Expected FormatException naming changeLog and $fieldName',
          );
        }

        expectBadEvent({...validAtLimit, 'id': ''}, 'id');
        expectBadEvent({...validAtLimit, 'id': 'i' * (CampaignProfile.maxPartyEventIdLength + 1)}, 'id');
        expectBadEvent({...validAtLimit, 'id': 123}, 'id');
        expectBadEvent({...validAtLimit, 'roomCode': 'r' * (CampaignProfile.maxPartyEventRoomCodeLength + 1)}, 'roomCode');
        expectBadEvent({...validAtLimit, 'roomCode': 42}, 'roomCode');
        expectBadEvent({...validAtLimit, 'type': 't' * (CampaignProfile.maxPartyEventTypeLength + 1)}, 'type');
        expectBadEvent({...validAtLimit, 'type': 42}, 'type');
        expectBadEvent({...validAtLimit, 'playerName': 'p' * (CampaignProfile.maxPartyEventPlayerNameLength + 1)}, 'playerName');
        expectBadEvent({...validAtLimit, 'details': 'd' * (CampaignProfile.maxPartyEventDetailsLength + 1)}, 'details');
        expectBadEvent({...validAtLimit, 'entityId': 'e' * (CampaignProfile.maxPartyEventEntityIdLength + 1)}, 'entityId');
        expectBadEvent({...validAtLimit, 'entityId': 99}, 'entityId');
      });
    });
  });
}
