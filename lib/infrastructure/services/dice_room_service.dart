import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../domain/opaque_id.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../application/ports/remote_roll_ingestor.dart';
import '../../application/rules/dice/dice_roll_limits.dart';
import '../../application/services/room_sync_orchestrator.dart';
import '../../application/services/room_session_starter.dart';
import 'package:vtt_engine_core/ports/i_p2p_transport_port.dart';
import 'package:vtt_engine_core/models/room_roll.dart';
import '../../domain/utils/join_secret.dart';
import 'logging_service.dart';
import '../party/campaign_registry_service.dart';

class RoomSession {
  final String roomCode;
  final String playerName;
  final bool isRemembered;
  final JoinSecret? joinSecret;

  RoomSession({
    required this.roomCode,
    required this.playerName,
    this.isRemembered = true,
    this.joinSecret,
  });
}

class DiceRoomService implements IRemoteRollIngestor {
  static const _kPersistedRoomCode = 'dice_room_persisted_code';
  static const _kPersistedPlayerName = 'dice_room_persisted_player_name';
  static const _kPersistedRemember = 'dice_room_persisted_remember';
  static const _kPersistedJoinSecret = 'dice_room_persisted_join_secret';
  static const _kPersistedRoomRollsPrefix = 'dice_room_rolls_';

  static final DiceRoomService _instance = DiceRoomService._internal();
  factory DiceRoomService() => _instance;

  DiceRoomService._internal();

  DiceRoomService.newInstance() : this._internal();

  IP2pTransportPort? _transport;
  RoomSyncOrchestrator? _orchestrator;
  RoomSessionStarter? _sessionStarter;
  int Function()? _nowMs;

  /// Binds runtime collaborators on this instance.
  void bind({
    required IP2pTransportPort transport,
    required RoomSyncOrchestrator orchestrator,
    required RoomSessionStarter sessionStarter,
    required int Function() nowMs,
  }) {
    _transport = transport;
    _orchestrator = orchestrator;
    _sessionStarter = sessionStarter;
    _nowMs = nowMs;
  }

  /// Binds runtime collaborators established during container bootstrap.
  static void configure({
    required IP2pTransportPort transport,
    required RoomSyncOrchestrator orchestrator,
    required RoomSessionStarter sessionStarter,
    required int Function() nowMs,
  }) {
    _instance.bind(
      transport: transport,
      orchestrator: orchestrator,
      sessionStarter: sessionStarter,
      nowMs: nowMs,
    );
  }

  @visibleForTesting
  static void resetForTesting() {
    _instance._transport = null;
    _instance._orchestrator = null;
    _instance._sessionStarter = null;
    _instance._nowMs = null;
  }

  int Function() _requireNowMs() {
    final clock = _nowMs;
    if (clock != null) return clock;
    throw StateError(
      'DiceRoomService has no nowMs clock bound. '
      'Call initServiceLocator() before using it, or configure it in test setup.',
    );
  }

  DateTime _cutoffTime() {
    final nowMs = _requireNowMs()();
    return DateTime.fromMillisecondsSinceEpoch(
      nowMs - DiceRollLimits.rollHistoryWindow.inMilliseconds,
    );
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
  JoinSecret? get activeJoinSecret => activeSessionNotifier.value?.joinSecret;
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
      final savedSecretRaw = prefs.getString(_kPersistedJoinSecret);
      final savedSecret =
          savedSecretRaw != null ? JoinSecret.tryParse(savedSecretRaw) : null;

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
            joinSecret: savedSecret,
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

  /// Joins a dice room using a cryptographic [JoinSecret], deriving its room id.
  void joinRoomBySecret({
    required JoinSecret secret,
    required String playerName,
    bool remember = true,
  }) {
    final transport = _requireTransport();
    final orchestrator = _requireOrchestrator();
    final starter = _requireSessionStarter();
    _joinRoomInternal(
      secret.roomId,
      playerName,
      remember: remember,
      joinSecret: secret,
      transport: transport,
      orchestrator: orchestrator,
      starter: starter,
    );
  }

  /// Joins an existing room by legacy room code or campaign room id.
  void joinRoom(String roomCode, String playerName, {bool remember = true}) {
    final transport = _requireTransport();
    final orchestrator = _requireOrchestrator();
    final starter = _requireSessionStarter();
    _joinRoomInternal(
      roomCode,
      playerName,
      remember: remember,
      joinSecret: null,
      transport: transport,
      orchestrator: orchestrator,
      starter: starter,
    );
  }

  void _joinRoomInternal(
    String roomCode,
    String playerName, {
    required bool remember,
    required JoinSecret? joinSecret,
    required IP2pTransportPort transport,
    required RoomSyncOrchestrator orchestrator,
    required RoomSessionStarter starter,
  }) {
    final cleanCode = roomCode.trim().toUpperCase();
    final cleanName = playerName.trim();
    if (cleanCode.isNotEmpty && cleanName.isNotEmpty) {
      activeSessionNotifier.value = RoomSession(
        roomCode: cleanCode,
        playerName: cleanName,
        isRemembered: remember,
        joinSecret: joinSecret,
      );

      // Async write to persistent storage
      _persistSession(cleanCode, cleanName, remember, joinSecret: joinSecret);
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
      final now = DateTime.fromMillisecondsSinceEpoch(_requireNowMs()());
      if (snapshot.exists && snapshot.data() != null) {
        // Document already exists (e.g. campaign created with DM's custom campaignName) -> preserve campaignName!
        await docRef.update({
          'lastUpdated': now.toIso8601String(),
        });
      } else {
        // Only set default fallback name if document does NOT exist yet
        await docRef.set({
          'roomCode': roomCode,
          'code': roomCode,
          'campaignName': 'Dice Room $roomCode',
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
    String roomCode,
    String playerName,
    bool remember, {
    JoinSecret? joinSecret,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (remember) {
        await Future.wait([
          prefs.setBool(_kPersistedRemember, true),
          prefs.setString(_kPersistedRoomCode, roomCode),
          prefs.setString(_kPersistedPlayerName, playerName),
          if (joinSecret != null)
            prefs.setString(
                _kPersistedJoinSecret, joinSecret.revealForInviteLink)
          else
            prefs.remove(_kPersistedJoinSecret),
        ]);
      } else {
        await Future.wait([
          prefs.remove(_kPersistedRemember),
          prefs.remove(_kPersistedRoomCode),
          prefs.remove(_kPersistedPlayerName),
          prefs.remove(_kPersistedJoinSecret),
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
        prefs.remove(_kPersistedJoinSecret),
      ]);
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'Failed to clear persisted dice room session',
      );
    }
  }

  // Unified in-memory room rolls cache & broadcast stream controllers
  final Map<String, List<RoomRoll>> _localRooms = {};
  final Map<String, StreamController<List<RoomRoll>>> _localControllers = {};

  /// Deterministically checks if Firebase Core has been initialized with active apps.
  bool get isFirebaseAvailable => Firebase.apps.isNotEmpty;

  /// Returns a synchronous unmodifiable list of all currently cached rolls for the room (last 24 hours, up to 100, newest first).
  List<RoomRoll> getCachedRolls(String roomCode) {
    final cleanCode = roomCode.trim().toUpperCase();
    final cutoff = _cutoffTime();
    final rolls = _localRooms[cleanCode] ?? [];
    return List.unmodifiable(
      rolls
          .where((r) => r.timestamp.isAfter(cutoff))
          .take(DiceRollLimits.maxRollsKept),
    );
  }

  Future<void> _loadPersistedRolls(String roomCode) async {
    final cleanCode = roomCode.trim().toUpperCase();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_kPersistedRoomRollsPrefix$cleanCode');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        final cutoff = _cutoffTime();
        final loaded = decoded
            .map((item) =>
                RoomRoll.fromMap(Map<String, dynamic>.from(item as Map)))
            .where((r) => r.timestamp.isAfter(cutoff))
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
        _localRooms[cleanCode] =
            merged.take(DiceRollLimits.maxRollsKept).toList();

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

  @override
  List<RoomRoll> recentRolls(String roomCode) => getCachedRolls(roomCode);

  @override
  void ingestRemoteRolls(List<RoomRoll> rolls) {
    if (rolls.isEmpty) return;

    final byRoom = <String, List<RoomRoll>>{};
    for (final roll in rolls) {
      final cleanCode = roll.roomCode.trim().toUpperCase();
      byRoom.putIfAbsent(cleanCode, () => <RoomRoll>[]).add(roll);
    }

    final cutoff = _cutoffTime();
    for (final entry in byRoom.entries) {
      final cleanCode = entry.key;
      final existingList = _localRooms.putIfAbsent(cleanCode, () => []);
      if (!_localControllers.containsKey(cleanCode) ||
          _localControllers[cleanCode]!.isClosed) {
        _localControllers[cleanCode] =
            StreamController<List<RoomRoll>>.broadcast();
      }

      final seenIds = existingList.map((r) => r.id).toSet();
      var addedAny = false;
      for (final roll in entry.value) {
        if (seenIds.add(roll.id)) {
          existingList.add(roll);
          addedAny = true;
        }
      }

      if (!addedAny) {
        continue;
      }

      existingList.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _localRooms[cleanCode] = existingList
          .where((r) => r.timestamp.isAfter(cutoff))
          .take(DiceRollLimits.maxRollsKept)
          .toList();

      if (!_localControllers[cleanCode]!.isClosed) {
        _localControllers[cleanCode]!.add(getCachedRolls(cleanCode));
      }
      _persistRolls(cleanCode);
    }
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
      final cutoff = _cutoffTime();
      _localRooms[cleanCode] = _localRooms[cleanCode]!
          .where((r) => r.timestamp.isAfter(cutoff))
          .take(DiceRollLimits.maxRollsKept)
          .toList();
      if (!_localControllers[cleanCode]!.isClosed) {
        _localControllers[cleanCode]!.add(getCachedRolls(cleanCode));
      }
      _persistRolls(cleanCode);
    }
  }

  /// Broadcasts a roll to the specified room across local cache and P2P/relay transport.
  Future<void> broadcastRoll(RoomRoll roll) async {
    final transport = _requireTransport();
    final nowMs = _requireNowMs()();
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
      final cutoff = DateTime.fromMillisecondsSinceEpoch(
        nowMs - DiceRollLimits.rollHistoryWindow.inMilliseconds,
      );
      _localRooms[cleanCode] = _localRooms[cleanCode]!
          .where((r) => r.timestamp.isAfter(cutoff))
          .take(DiceRollLimits.maxRollsKept)
          .toList();
      if (!_localControllers[cleanCode]!.isClosed) {
        _localControllers[cleanCode]!.add(getCachedRolls(cleanCode));
      }
      _persistRolls(cleanCode);
    }

    // 2. Broadcast via P2P transport mesh (with conditional relay fallback)
    try {
      final p2pPayload = jsonEncode({
        'type': 'dice_roll',
        'roomCode': cleanCode,
        'payload': roll.toJsonMap(),
        'timestamp': nowMs,
      });
      unawaited(transport.broadcastPayload(p2pPayload));
    } catch (e, stackTrace) {
      LoggingService().logNonFatal(
        e,
        stackTrace,
        reason: 'P2P broadcastRoll failed for room $cleanCode',
      );
    }
  }

  void disposeRoomStream(String roomCode) {
    final cleanCode = roomCode.trim().toUpperCase();
    if (_localControllers.containsKey(cleanCode)) {
      _localControllers[cleanCode]?.close();
      _localControllers.remove(cleanCode);
      _localRooms.remove(cleanCode);
    }
  }
}
