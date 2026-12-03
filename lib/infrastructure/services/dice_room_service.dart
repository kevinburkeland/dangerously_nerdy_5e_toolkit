import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../domain/opaque_id.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../application/ports/remote_roll_ingestor.dart';
import '../../application/services/room_sync_orchestrator.dart';
import '../../application/services/room_session_starter.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import '../../domain/utils/secure_random.dart';
import 'logging_service.dart';
import '../party/campaign_registry_service.dart';

class RoomSession {
  final String roomCode;
  final String playerName;
  final bool isRemembered;

  RoomSession({
    required this.roomCode,
    required this.playerName,
    this.isRemembered = true,
  });
}

class DiceRoomService implements IRemoteRollIngestor {
  static const _kPersistedRoomCode = 'dice_room_persisted_code';
  static const _kPersistedPlayerName = 'dice_room_persisted_player_name';
  static const _kPersistedRemember = 'dice_room_persisted_remember';
  static const _kPersistedRoomRollsPrefix = 'dice_room_rolls_';

  static final DiceRoomService _instance = DiceRoomService._internal();
  factory DiceRoomService() => _instance;

  DiceRoomService._internal();

  DiceRoomService.newInstance() : this._internal();

  IP2pTransportPort? _transport;
  RoomSyncOrchestrator? _orchestrator;
  RoomSessionStarter? _sessionStarter;

  /// Binds runtime collaborators on this instance.
  void bind({
    required IP2pTransportPort transport,
    required RoomSyncOrchestrator orchestrator,
    required RoomSessionStarter sessionStarter,
  }) {
    _transport = transport;
    _orchestrator = orchestrator;
    _sessionStarter = sessionStarter;
  }

  /// Binds runtime collaborators established during container bootstrap.
  static void configure({
    required IP2pTransportPort transport,
    required RoomSyncOrchestrator orchestrator,
    required RoomSessionStarter sessionStarter,
  }) {
    _instance.bind(
      transport: transport,
      orchestrator: orchestrator,
      sessionStarter: sessionStarter,
    );
  }

  @visibleForTesting
  static void resetForTesting() {
    _instance._transport = null;
    _instance._orchestrator = null;
    _instance._sessionStarter = null;
  }

  IP2pTransportPort _requireTransport() {
    final t = _transport;
    if (t != null) return t;
    throw StateError(
      'DiceRoomService has no IP2pTransportPort bound. '
      'Call initServiceLocator() before using it, or configure it in test setup.',
    );
  }

  RoomSyncOrchestrator _requireOrchestrator() {
    final o = _orchestrator;
    if (o != null) return o;
    throw StateError(
      'DiceRoomService has no RoomSyncOrchestrator bound. '
      'Call initServiceLocator() before using it, or configure it in test setup.',
    );
  }

  RoomSessionStarter _requireSessionStarter() {
    final s = _sessionStarter;
    if (s != null) return s;
    throw StateError(
      'DiceRoomService has no RoomSessionStarter bound. '
      'Call initServiceLocator() before using it, or configure it in test setup.',
    );
  }

  // Centralized active room session notifier
  final ValueNotifier<RoomSession?> activeSessionNotifier =
      ValueNotifier<RoomSession?>(null);

  String? get activeRoomCode => activeSessionNotifier.value?.roomCode;
  String? get playerName => activeSessionNotifier.value?.playerName;
  bool get isSessionRemembered =>
      activeSessionNotifier.value?.isRemembered ?? false;

  /// Restores any previously remembered room session from persistent storage.
  /// Must be invoked explicitly during application startup, never from the constructor.
  Future<void> restorePersistedSession() async {
    final transport = _requireTransport();
    final orchestrator = _requireOrchestrator();
    final starter = _requireSessionStarter();
    try {
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool(_kPersistedRemember) ?? false;
      final savedRoom = prefs.getString(_kPersistedRoomCode);
      final savedName = prefs.getString(_kPersistedPlayerName);

      if (remember &&
          savedRoom != null &&
          savedRoom.isNotEmpty &&
          savedName != null &&
          savedName.isNotEmpty) {
        final cleanRoom = savedRoom.trim().toUpperCase();
        final cleanName = savedName.trim();
        // Only set if not already overridden by an in-flight session
        if (activeSessionNotifier.value == null) {
          activeSessionNotifier.value = RoomSession(
            roomCode: cleanRoom,
            playerName: cleanName,
            isRemembered: true,
          );
        }
        await _loadPersistedRolls(cleanRoom);
        unawaited(
          _connectTransport(
            cleanRoom,
            cleanName,
            transport: transport,
            orchestrator: orchestrator,
            starter: starter,
          ),
        );
      }
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'Failed to restore persisted dice room session',
      );
    }
  }

  /// Connects the P2P mesh transport and starts room synchronization.
  Future<void> _connectTransport(
    String roomCode,
    String playerName, {
    required IP2pTransportPort transport,
    required RoomSyncOrchestrator orchestrator,
    required RoomSessionStarter starter,
  }) async {
    try {
      final localNodeId = newOpaqueId('$playerName-${roomCode.toLowerCase()}-');
      await transport.initializeRoom(roomCode, localNodeId);
      if (!orchestrator.isSynchronizing) {
        final isHost =
            CampaignRegistryService().getMembership(roomCode)?.isHost ?? false;
        starter.start(isHost: isHost);
      }
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason:
            'Failed to connect transport in DiceRoomService for room $roomCode',
      );
    }
  }

  /// Gracefully tears down P2P transport and synchronization when leaving a room
  Future<void> _disconnectTransport({
    required RoomSyncOrchestrator orchestrator,
    required IP2pTransportPort transport,
  }) async {
    try {
      orchestrator.stopSynchronization();
      await transport.disconnect();
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'Failed to disconnect transport in DiceRoomService',
      );
    }
  }

  /// Joins a room, with optional persistent storage across app visits
  void joinRoom(String roomCode, String playerName, {bool remember = true}) {
    final transport = _requireTransport();
    final orchestrator = _requireOrchestrator();
    final starter = _requireSessionStarter();
    final cleanCode = roomCode.trim().toUpperCase();
    final cleanName = playerName.trim();
    if (cleanCode.isNotEmpty && cleanName.isNotEmpty) {
      activeSessionNotifier.value = RoomSession(
        roomCode: cleanCode,
        playerName: cleanName,
        isRemembered: remember,
      );

      // Async write to persistent storage
      _persistSession(cleanCode, cleanName, remember);
      _loadPersistedRolls(cleanCode);

      // Connect P2P transport mesh & start room synchronization
      unawaited(
        _connectTransport(
          cleanCode,
          cleanName,
          transport: transport,
          orchestrator: orchestrator,
          starter: starter,
        ),
      );

      // Immediately touch/initialize room document in Firestore so campaign features & other players connect instantly
      if (isFirebaseAvailable) {
        _touchRoomInFirestore(cleanCode, cleanName);
      }
    }
  }

  Future<void> _touchRoomInFirestore(String roomCode, String playerName) async {
    try {
      final docRef =
          FirebaseFirestore.instance.collection('rooms').doc(roomCode);
      final snapshot = await docRef.get();
      final now = DateTime.now();
      if (snapshot.exists && snapshot.data() != null) {
        // Document already exists (e.g. campaign created with DM's custom campaignName) -> preserve campaignName!
        await docRef.update({
          'activePlayers': FieldValue.arrayUnion([playerName]),
          'lastUpdated': now.toIso8601String(),
        });
      } else {
        // Only set default fallback name if document does NOT exist yet
        await docRef.set({
          'roomCode': roomCode,
          'code': roomCode,
          'campaignName': 'Dice Room $roomCode',
          'activePlayers': [playerName],
          'lastUpdated': now.toIso8601String(),
          'createdAt': now.toIso8601String(),
          'expiresAt': now.add(const Duration(days: 30)).toIso8601String(),
        });
      }
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'Failed to touch room $roomCode in Firestore on join',
      );
    }
  }

  Future<void> _persistSession(
      String roomCode, String playerName, bool remember) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (remember) {
        await Future.wait([
          prefs.setBool(_kPersistedRemember, true),
          prefs.setString(_kPersistedRoomCode, roomCode),
          prefs.setString(_kPersistedPlayerName, playerName),
        ]);
      } else {
        await Future.wait([
          prefs.remove(_kPersistedRemember),
          prefs.remove(_kPersistedRoomCode),
          prefs.remove(_kPersistedPlayerName),
        ]);
      }
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'Failed to write persisted dice room session',
      );
    }
  }

  /// Leaves the current room session and clears any remembered room persistence
  void leaveRoom() {
    final orchestrator = _requireOrchestrator();
    final transport = _requireTransport();
    final currentCode = activeRoomCode;
    if (currentCode != null) {
      disposeRoomStream(currentCode);
    }
    activeSessionNotifier.value = null;

    // Disconnect transport & stop synchronization
    unawaited(
      _disconnectTransport(
        orchestrator: orchestrator,
        transport: transport,
      ),
    );

    // Clear persisted room storage
    _clearPersistedSession();
  }

  /// Asynchronously leaves room and awaits transport disconnection.
  Future<void> leaveRoomAsync() async {
    final orchestrator = _requireOrchestrator();
    final transport = _requireTransport();
    leaveRoom();
    await _disconnectTransport(
      orchestrator: orchestrator,
      transport: transport,
    );
  }

  Future<void> _clearPersistedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await Future.wait([
        prefs.remove(_kPersistedRemember),
        prefs.remove(_kPersistedRoomCode),
        prefs.remove(_kPersistedPlayerName),
      ]);
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'Failed to clear persisted dice room session',
      );
    }
  }

  // Unified in-memory room rolls cache, broadcast stream controllers & Firestore subscriptions
  final Map<String, List<RoomRoll>> _localRooms = {};
  final Map<String, StreamController<List<RoomRoll>>> _localControllers = {};
  final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _firestoreSubscriptions = {};

  /// Deterministically checks if Firebase Core has been initialized with active apps.
  bool get isFirebaseAvailable => Firebase.apps.isNotEmpty;

  /// Returns a synchronous unmodifiable list of all currently cached rolls for the room (last 24 hours, up to 100).
  List<RoomRoll> getCachedRolls(String roomCode) {
    final cleanCode = roomCode.trim().toUpperCase();
    final cutoff24h = DateTime.now().subtract(const Duration(hours: 24));
    final rolls = _localRooms[cleanCode] ?? [];
    return List.unmodifiable(
      rolls.where((r) => r.timestamp.isAfter(cutoff24h)),
    );
  }

  Future<void> _loadPersistedRolls(String roomCode) async {
    final cleanCode = roomCode.trim().toUpperCase();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_kPersistedRoomRollsPrefix$cleanCode');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        final cutoff24h = DateTime.now().subtract(const Duration(hours: 24));
        final loaded = decoded
            .map((item) =>
                RoomRoll.fromMap(Map<String, dynamic>.from(item as Map)))
            .where((r) => r.timestamp.isAfter(cutoff24h))
            .toList();

        final current = _localRooms[cleanCode] ?? [];
        final map = <String, RoomRoll>{};
        for (final r in current) {
          map[r.id] = r;
        }
        for (final r in loaded) {
          map.putIfAbsent(r.id, () => r);
        }
        final merged = map.values.toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
        _localRooms[cleanCode] = merged.take(100).toList();

        if (_localControllers.containsKey(cleanCode) &&
            !_localControllers[cleanCode]!.isClosed) {
          _localControllers[cleanCode]!.add(getCachedRolls(cleanCode));
        }
      }
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'Failed to load persisted rolls for room $cleanCode',
      );
    }
  }

  void _persistRolls(String roomCode) {
    final cleanCode = roomCode.trim().toUpperCase();
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final rolls = _localRooms[cleanCode] ?? [];
        final raw = jsonEncode(
            rolls.map((r) => r.toJsonMap()).toList());
        await prefs.setString('$_kPersistedRoomRollsPrefix$cleanCode', raw);
      } catch (e, stackTrace) {
        LoggingService().logNonFatal(
          e,
          stackTrace,
          reason: 'Failed to persist rolls for room $cleanCode',
        );
      }
    }());
  }

  /// Returns a unified broadcast stream of real-time rolls for a given room code (last 24 hours, up to 100 rolls).
  /// Every new subscriber immediately receives the latest cached rolls on subscription, followed by live broadcasts.
  Stream<List<RoomRoll>> streamRoomRolls(String roomCode) {
    final cleanCode = roomCode.trim().toUpperCase();
    final cutoff24h = DateTime.now().subtract(const Duration(hours: 24));

    // Ensure unified broadcast controller exists for this room
    if (!_localControllers.containsKey(cleanCode) ||
        _localControllers[cleanCode]!.isClosed) {
      _localControllers[cleanCode] =
          StreamController<List<RoomRoll>>.broadcast();
      _localRooms[cleanCode] ??= [];
    }

    // If local room is empty, attempt to load persisted rolls from local storage
    if ((_localRooms[cleanCode] ?? []).isEmpty) {
      _loadPersistedRolls(cleanCode);
    }

    // Connect Firestore real-time listener if available and not already listening
    if (isFirebaseAvailable &&
        !_firestoreSubscriptions.containsKey(cleanCode)) {
      try {
        _firestoreSubscriptions[cleanCode] = FirebaseFirestore.instance
            .collection('rooms')
            .doc(cleanCode)
            .collection('rolls')
            .orderBy('timestamp', descending: true)
            .limit(100)
            .snapshots()
            .listen((snapshot) {
          final remoteRolls = snapshot.docs
              .map((doc) => RoomRoll.fromMap(doc.data()))
              .where((r) => r.timestamp.isAfter(cutoff24h))
              .toList();

          final localList = _localRooms[cleanCode] ?? [];
          final rollMap = <String, RoomRoll>{};
          for (final r in remoteRolls) {
            rollMap[r.id] = r;
          }
          for (final r in localList) {
            rollMap.putIfAbsent(r.id, () => r);
          }
          final merged = rollMap.values.toList()
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
          _localRooms[cleanCode] = merged.take(100).toList();

          if (_localControllers.containsKey(cleanCode) &&
              !_localControllers[cleanCode]!.isClosed) {
            _localControllers[cleanCode]!.add(getCachedRolls(cleanCode));
          }
          _persistRolls(cleanCode);
        }, onError: (Object error, StackTrace stackTrace) {
          LoggingService().logNonFatal(
            error,
            stackTrace,
            reason:
                'Firestore streamRoomRolls error for room $cleanCode; falling back to local rolls',
          );
        });
      } catch (e, stackTrace) {
        LoggingService().logNonFatal(
          e,
          stackTrace,
          reason:
              'Firestore stream initialization failed for room $cleanCode; falling back to in-memory',
        );
      }
    }

    final roomBroadcast = _localControllers[cleanCode]!;

    late StreamController<List<RoomRoll>> subscriberController;
    StreamSubscription<List<RoomRoll>>? sub;

    subscriberController = StreamController<List<RoomRoll>>.broadcast(
      onListen: () {
        final currentRolls = getCachedRolls(cleanCode);
        if (currentRolls.isNotEmpty) {
          subscriberController.add(currentRolls);
        }

        sub = roomBroadcast.stream.listen(
          (rolls) {
            if (!subscriberController.isClosed) {
              subscriberController.add(rolls);
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!subscriberController.isClosed) {
              subscriberController.addError(error, stackTrace);
            }
          },
        );
      },
      onCancel: () {
        sub?.cancel();
      },
    );

    return subscriberController.stream;
  }

  /// Ingests a roll received from a remote transport (P2P mesh, relay, or network bridge)
  @override
  void ingestRemoteRoll(RoomRoll roll) {
    final cleanCode = roll.roomCode.trim().toUpperCase();
    if (!_localRooms.containsKey(cleanCode)) {
      _localRooms[cleanCode] = [];
    }
    if (!_localControllers.containsKey(cleanCode) ||
        _localControllers[cleanCode]!.isClosed) {
      _localControllers[cleanCode] =
          StreamController<List<RoomRoll>>.broadcast();
    }

    if (!_localRooms[cleanCode]!.any((r) => r.id == roll.id)) {
      _localRooms[cleanCode]!.insert(0, roll);
      _localRooms[cleanCode]!
          .sort((a, b) => b.timestamp.compareTo(a.timestamp));
      final cutoff24h = DateTime.now().subtract(const Duration(hours: 24));
      _localRooms[cleanCode] = _localRooms[cleanCode]!
          .where((r) => r.timestamp.isAfter(cutoff24h))
          .take(100)
          .toList();
      if (!_localControllers[cleanCode]!.isClosed) {
        _localControllers[cleanCode]!.add(getCachedRolls(cleanCode));
      }
      _persistRolls(cleanCode);
    }
  }

  /// Broadcasts a roll to the specified room across local cache, P2P mesh, and cloud Firestore
  Future<void> broadcastRoll(RoomRoll roll) async {
    final transport = _requireTransport();
    final cleanCode = roll.roomCode.trim().toUpperCase();

    // 1. Immediately cache in local room list and notify local listeners for instant 0ms latency UI
    if (!_localRooms.containsKey(cleanCode)) {
      _localRooms[cleanCode] = [];
    }
    if (!_localControllers.containsKey(cleanCode) ||
        _localControllers[cleanCode]!.isClosed) {
      _localControllers[cleanCode] =
          StreamController<List<RoomRoll>>.broadcast();
    }

    if (!_localRooms[cleanCode]!.any((r) => r.id == roll.id)) {
      _localRooms[cleanCode]!.insert(0, roll);
      final cutoff24h = DateTime.now().subtract(const Duration(hours: 24));
      _localRooms[cleanCode] = _localRooms[cleanCode]!
          .where((r) => r.timestamp.isAfter(cutoff24h))
          .take(100)
          .toList();
      if (!_localControllers[cleanCode]!.isClosed) {
        _localControllers[cleanCode]!.add(getCachedRolls(cleanCode));
      }
      _persistRolls(cleanCode);
    }

    // 2. Broadcast via P2P transport mesh
    try {
      final p2pPayload = jsonEncode({
        'type': 'dice_roll',
        'roomCode': cleanCode,
        'payload': roll.toJsonMap(),
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      unawaited(transport.broadcastPayload(p2pPayload));
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason:
            'P2P broadcastRoll failed for room $cleanCode; cloud transport preserved',
      );
    }

    // 3. Broadcast to Firestore if available
    if (isFirebaseAvailable) {
      try {
        await FirebaseFirestore.instance
            .collection('rooms')
            .doc(cleanCode)
            .collection('rolls')
            .doc(roll.id)
            .set(roll.toFirestoreMap(Timestamp.fromDate));
      } catch (e, stackTrace) {
        LoggingService().logNonFatal(
          e,
          stackTrace,
          reason:
              'Firestore broadcastRoll failed for room $cleanCode; local fallback preserved',
        );
      }
    }
  }

  /// Helper to generate a random 6-character uppercase room code
  String generateRoomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    String result = '';
    for (int i = 0; i < 6; i++) {
      result += chars[secureRandom.nextInt(chars.length)];
    }
    return 'ROOM-$result';
  }

  void disposeRoomStream(String roomCode) {
    final cleanCode = roomCode.trim().toUpperCase();
    if (_firestoreSubscriptions.containsKey(cleanCode)) {
      _firestoreSubscriptions[cleanCode]?.cancel();
      _firestoreSubscriptions.remove(cleanCode);
    }
    if (_localControllers.containsKey(cleanCode)) {
      _localControllers[cleanCode]?.close();
      _localControllers.remove(cleanCode);
      _localRooms.remove(cleanCode);
    }
  }
}
