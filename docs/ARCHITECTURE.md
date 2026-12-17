# System Architecture

This repository strictly follows **Domain-Driven Design (DDD)** combined with **Hexagonal Architecture (Ports and Adapters)**. Following the extraction of the system-agnostic engine `vtt_engine_core` and the standalone D&D 5e ruleset module `vtt_ruleset_dnd5e`, this codebase serves as an application orchestration, infrastructure adapter, and tabletop presentation layer.

```
┌────────────────────────────────────────────────────────┐
│                   Presentation Layer                   │
│       lib/presentation/, lib/presentation/screens/, lib/presentation/widgets/    │
└───────────────────────────┬────────────────────────────┘
                            │ uses
┌───────────────────────────▼────────────────────────────┐
│                    Application Layer                   │
│    lib/application/ (services/, storage/, blob/, map/) │
└──────────────┬───────────────────────────┬─────────────┘
               │ uses                      │ orchestrates
┌──────────────▼─────────────┐ ┌───────────▼─────────────┐
│        Domain Layer        │ │  Infrastructure Layer   │
│ lib/domain/ & lib/domain/models/  │ │  lib/infrastructure/    │
│  - domain/ingestion/ ASTs  │ │   - adapters/ (p2p/etc) │
│  - lib/domain/models/ (5e domain) │ │   - dtos/ & dtos/crdt/  │
│  - package:vtt_engine_core │ │   - repositories/       │
│  - package:vtt_ruleset...  │ │   - modules/dnd5e/      │
└────────────────────────────┘ └─────────────────────────┘
```

The codebase follows the four-layer hexagonal architecture (`lib/domain/`, `lib/application/`, `lib/infrastructure/`, `lib/presentation/`), with all legacy flat folders (`models`, `utils`, `providers`, `screens`, `theme`, `widgets`, `services`) migrated into those four layers.

Decision records are indexed in [docs/decisions/README.md](decisions/README.md).
The complete component index is maintained in [.agents/rules/codebase_map.md](../.agents/rules/codebase_map.md).

Pure Dart folders (checked by test/domain/domain_purity_test.dart): lib/domain/ lib/application/ lib/infrastructure/dtos/
Files in pure Dart folders MUST NOT import Flutter-bound packages (decided from the package graph by `test/support/flutter_free_packages.dart`) or `dart:ui`/`dart:ui_web`. Verified by `test/domain/domain_purity_test.dart`, `test/infrastructure/dtos/dto_purity_test.dart`, and `test/infrastructure/compliance/layer_import_table_test.dart`.

## Directory Structure & Layer Responsibilities

| Folder | Responsibilities |
|---|---|
| `lib/application` | Top-level application workflows and use-case coordination. |
| `lib/application/blob` | Large asset transfer protocol, chunking, verification, and data channel messaging. |
| `lib/application/map` | Battle map intake, grid manipulation, token rules, candidate resolution, and view states. |
| `lib/application/ports` | Pure Dart application ports (`LogSink`, `IRemoteRollIngestor`, `MeshTransportPort`) decoupling pure layers from platform sinks and services. |
| `lib/application/repository` | Layered priority repository and reference resolver. |
| `lib/application/rules` | Pure Dart rules orchestration engines (arena, DPR, AoE, validation, treasure, inventory transactions). |
| `lib/application/rules/arena` | Arena combat simulation resolvers, context, and AI. |
| `lib/application/rules/dice` | Remote dice roll raw field validation and named limits. |
| `lib/application/services` | Replicated room state reconciliation, encounter lifecycles, and clock synchronization. |
| `lib/application/storage` | Durability coordination, atomic physical snapshot import/export, and checksum verification. |
| `lib/domain` | Pure Dart tabletop domain logic with zero platform dependencies. |
| `lib/domain/ingestion` | Structural document parsing, candidate identification, and field extraction ASTs. |
| `lib/domain/ingestion/capability` | Ingestion capability descriptors and structural pattern evaluators. |
| `lib/domain/ingestion/descriptors` | Structural document descriptors and entity metadata definitions. |
| `lib/domain/ingestion/engine` | Ingestion parser engines, section dividers, and structural token matchers. |
| `lib/domain/ingestion/models` | Document AST nodes, extraction results, and structural candidate models. |
| `lib/domain/ingestion/services` | Ingestion workbench orchestration and document candidate detection services. |
| `lib/domain/models` | D&D 5e domain models and backward-compatible re-export barrels. Colours and icons are held as Argb and AppIcon and turned into Flutter types only in `lib/presentation/visual`. |
| `lib/domain/models/arena` | Arena simulation combatants and clash models. |
| `lib/domain/models/characters` | Character sheet, class, subclass, species, background, and feat models. |
| `lib/domain/models/domain` | Compatibility re-export barrels bridging legacy model imports. |
| `lib/domain/models/dpr` | Damage-per-round build profiles and weapon preset models. |
| `lib/domain/models/magic_items` | Equipment and magic item domain models. |
| `lib/domain/models/monster_codex` | Monster codex stat block, action, and trait models. |
| `lib/domain/models/party` | Party room session and shared character models. |
| `lib/domain/models/spells` | Spell, spell school, component, and slot models. |
| `lib/domain/models/srd_summons` | SRD summon template models. |
| `lib/domain/models/tables` | Rollable table and row models. |
| `lib/domain/models/visual` | Domain-safe color (`Argb`) and icon (`AppIcon`) value objects. |
| `lib/domain/utils` | Cryptographic utilities, secure random generation, and pure formatting helpers. |
| `lib/infrastructure` | Concrete infrastructure implementations of domain and engine ports. |
| `lib/infrastructure/acl` | Anti-corruption layer compendium parsers and tag transformers. |
| `lib/infrastructure/adapters` | Platform and network adapters for peer-to-peer transport, storage, and remote ingestion. |
| `lib/infrastructure/adapters/p2p` | WebRTC mesh networking, Firestore fallback relay, and signaling adapters. |
| `lib/infrastructure/adapters/remote` | HTTP fetching and remote GitHub compendium ingestion clients. |
| `lib/infrastructure/adapters/storage` | Campaign snapshot file serialization adapters. |
| `lib/infrastructure/di` | Service locator registry and dependency injection container (`sl`). |
| `lib/infrastructure/dtos` | Wire and disk serialization DTOs enforcing bounds clamping. |
| `lib/infrastructure/dtos/crdt` | Serialization DTOs for CvRDT primitives and hybrid logical clocks. |
| `lib/infrastructure/fluff` | Entity fluff persistence and lookup service. |
| `lib/infrastructure/importers` | Community compendium adapters and importer service. |
| `lib/infrastructure/ingestion` | Compendium JSON ingestion pipeline and stat block ACL parser. |
| `lib/infrastructure/io` | Platform file loader, saver, and picker services. |
| `lib/infrastructure/logging` | Production browser-console log sink (`ConsoleLogSink`). |
| `lib/infrastructure/map` | Battle map image intake, encoding, and storage adapters. |
| `lib/infrastructure/map/stub` | Fallback platform stub for map intake and image decoding. |
| `lib/infrastructure/map/web` | Web canvas map image re-encoding and dimension scaling adapter. |
| `lib/infrastructure/mappers` | Anti-corruption layer mappers for external homebrew and room sync payloads. |
| `lib/infrastructure/migration` | Data store migration scripts and schema evolution utilities. |
| `lib/infrastructure/modules` | Modular game system adapters for the engine SPI. |
| `lib/infrastructure/modules/dnd5e` | Concrete D&D 5e engine plug-ins bridging the toolkit to `vtt_ruleset_dnd5e`. |
| `lib/infrastructure/party` | Campaign registry, party room service, and room code relink infrastructure. |
| `lib/infrastructure/persistence` | Hive/SharedPreferences persistence, backup, and migration services. |
| `lib/infrastructure/persistence/homebrew` | Homebrew bundle I/O, category store, and library sync persistence. |
| `lib/infrastructure/repositories` | Local campaign and character persistence repositories implementing engine ports. |
| `lib/infrastructure/resolvers` | Runtime telemetry resolvers and character state evaluators. |
| `lib/infrastructure/rules` | Isolate-offloaded `compute()` wrappers for arena and DPR engines. |
| `lib/infrastructure/services` | App services locator, logging, a11y, haptics, dice room, and presets. |
| `lib/infrastructure/storage` | Storage durability and snapshot platform adapters. |
| `lib/infrastructure/storage/stub` | Unsupported platform stub for storage durability snapshotting. |
| `lib/infrastructure/storage/web` | Web IndexedDB blob store and snapshot download/upload adapters. |
| `lib/presentation` | Tabletop user interface presentation components and feature shells. |
| `lib/presentation/character_sheet` | Character sheet action dispatching and runner presentation logic. |
| `lib/presentation/codex` | Reusable codex shells, search bars, mode selectors, and filter strips. |
| `lib/presentation/common` | Common presentation widgets, status indicators, and responsive containers. |
| `lib/presentation/providers` | State controllers and change notifiers (`CharacterSheetController`, `SettingsProvider`). |
| `lib/presentation/screens` | Dedicated presentation screen layouts (Character Sheet, Builder, DM Dashboard, Compendiums). |
| `lib/presentation/screens/character_sheet` | Character sheet screen tabs and subviews. |
| `lib/presentation/screens/homebrew` | Homebrew studio views, expert options, and creator workspaces. |
| `lib/presentation/screens/map` | Dedicated full-screen tabletop battle map view (`MapScreen`). |
| `lib/presentation/theme` | Fantasy accent color palettes, OLED black theme, and typography styles. |
| `lib/presentation/visual` | Presentation extensions and adapters mapping Argb and AppIcon to Flutter Color and IconData. |
| `lib/presentation/widgets` | Modular presentation UI components, dialogs, and compendium cards. |
| `lib/presentation/widgets/arena` | Arena simulation widgets and combatant cards. |
| `lib/presentation/widgets/batch_attack` | Batch attack roller widgets. |
| `lib/presentation/widgets/character_builder` | Character creation wizard step widgets. |
| `lib/presentation/widgets/character_sheet` | Character sheet section and modifier widgets. |
| `lib/presentation/widgets/classes` | Class progression and feature picker widgets. |
| `lib/presentation/widgets/common` | Shared presentation widgets and markdown/badge controls. |
| `lib/presentation/widgets/dialogs` | Modal dialogs including legal/privacy and confirmation dialogs. |
| `lib/presentation/widgets/dice_roller` | Dice roller tray and roll result widgets. |
| `lib/presentation/widgets/dm_dashboard` | DM dashboard encounter, initiative, and note widgets. |
| `lib/presentation/widgets/dm_reference` | DM quick-reference rules and condition widgets. |
| `lib/presentation/widgets/dpr` | DPR calculator chart and comparison widgets. |
| `lib/presentation/widgets/feats` | Feat selection and detail widgets. |
| `lib/presentation/widgets/fx` | Visual effect and animation widgets. |
| `lib/presentation/widgets/glyphs` | Custom glyph and iconography widgets. |
| `lib/presentation/widgets/homebrew` | Homebrew editor and importer widgets. |
| `lib/presentation/widgets/interactive` | Interactive dice and tabletop controls. |
| `lib/presentation/widgets/item_compendium` | Equipment and magic item compendium widgets. |
| `lib/presentation/widgets/map` | Battle map rendering canvas, grid overlay, token layer, and control panels. |
| `lib/presentation/widgets/meters` | HP, hit dice, and resource meter widgets. |
| `lib/presentation/widgets/minions` | Minion and summon tracker widgets. |
| `lib/presentation/widgets/monster_codex` | Monster codex stat block and filter widgets. |
| `lib/presentation/widgets/party` | Party roster and summary widgets. |
| `lib/presentation/widgets/party_room` | Party room sync, lobby, and shared roll widgets. |
| `lib/presentation/widgets/races` | Species and trait selection widgets. |
| `lib/presentation/widgets/spellbook` | Spellbook slot, filter, and preparation widgets. |
| `lib/presentation/widgets/tables` | Rollable table display and roll widgets. |

## Layer import table

<!-- layer-table:start -->
| Folder | May import these app folders | Flutter allowed? |
|---|---|---|
| `domain` | `domain` | no |
| `application` | `domain`, `application` | no |
| `infrastructure` | `domain`, `application`, `infrastructure` | yes |
| `presentation` | everything above, and `presentation` | yes |
<!-- layer-table:end -->

### Pure Folder Package Allowlist
Files in `domain` and `application` are strictly bounded to pure Dart dependencies. They may import or export only these packages:
- `meta`
- `uuid`
- `collection`
- `fast_immutable_collections`
- `vtt_engine_core`
- `vtt_ruleset_dnd5e`
- `crypto`
- `mutex`
- `dangerously_nerdy_5e_toolkit` (the app's own package)

All other third-party packages, plugins, and Flutter-bound libraries are forbidden in these folders (enforced by `test/infrastructure/compliance/layer_import_table_test.dart`).

## The Battle Map

The battle map subsystem provides tactical grid maps and token movement for shared multiplayer sessions.

```
DM Image Pick ──> MapIntakeService ──> WebBlobStoreAdapter (IndexedDB)
                         │                          │
                         ▼                          ▼
                   CampaignProfile          BlobTransferService (WebRTC)
                 (BlobRef SHA-256)                  │
                         │                          ▼
                         └─────────────> ActiveMapController ──> MapView
```

### State & Storage Separation
- **References in Replicated State:** The campaign state stores only metadata references, never raw image bytes. `CampaignProfile` in `vtt-engine-core/lib/domain/models/campaign_profile.dart` holds `activeMapRegister` (`CrdtLwwRegister<BlobRef?>`), `mapGridRegister` (`CrdtLwwRegister<MapGrid?>`), `mapTokens` (`CrdtOrSet<MapToken>`, token identity), and `mapTokenCells` (`CrdtOrSet<MapTokenCell>`, token position). `BlobRef`, `MapGrid`, and `MapToken` reside in `vtt-engine-core/lib/domain/models/value_objects/`.
- **Local Content-Addressed Store:** Blobs are stored locally on each device via `BlobStorePort`. `BlobStoreAdapter` (`lib/infrastructure/storage/web/web_blob_store_adapter.dart`) stores whole blobs in IndexedDB keyed by their SHA-256 hash. If IndexedDB fails to open, the store fails closed, transitioning the controller to `MapStoreUnavailable`.

### Intake Pipeline
- **Validation & Transcoding:** When a DM selects an image, `MapIntakeService` (`lib/application/map/map_intake_service.dart`) validates header limits before decoding via `lib/application/map/map_image_header.dart`.
- **Intake Limits:** Constants enforce safety: `kMapInputMaxBytes = 209715200` (200 MiB file size limit), `kMapInputMaxLongestSidePx = 8192` (maximum input dimension), `kMapHeaderScanMaxBytes = 16777216` (16 MiB header scan window), and `kMapOutputMaxLongestSidePx = 4096` (maximum output dimension).
- **Web Intake Adapter:** On web (`lib/infrastructure/map/web/web_map_image_intake_adapter.dart`), every image is drawn to an HTML canvas element and re-encoded, dropping all file metadata (EXIF, GPS location). Images larger than 4,096 px on their longest side are scaled down during decode. The re-encoding is performed via:
  ```dart
  final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement;
  canvas.width = targetWidth;
  canvas.height = targetHeight;
  final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;
  ctx.fillStyle = '#FFFFFF'.toJS;
  ctx.fillRect(0, 0, targetWidth, targetHeight);
  ctx.drawImage(bitmap, 0, 0, targetWidth, targetHeight);
  ```
  The image's content ID is the SHA-256 hash of the resulting bytes from `canvas.toBlob`.

### Peer-to-Peer Transfer
- **Dedicated Data Channel:** `BlobTransferService` (`lib/application/blob/blob_transfer_service.dart`) coordinates file distribution over a dedicated WebRTC data channel (`kBlobChannelLabel = 'dn5e_blob'`) defined in `lib/application/blob/blob_transfer_protocol.dart`.
- **Swarm Pull Model:** Peers pull missing chunks from any connected peer that holds the complete blob.
- **Integrity Verification:** `verifyBlob` (`lib/application/blob/blob_verifier.dart`) checks both byte length, format signature, and SHA-256 checksum (returning `BlobVerdict`) before committing received bytes to the local store.
- **Relay Fallback Behavior:** Only `WebRtcMeshAdapter` implements `BlobChannelPort`. Devices connected exclusively through the Firestore fallback relay cannot transfer or receive large binary assets. When an un-cached map is active over relay, `ActiveMapController` transitions to `MapRelayOnly`, and `MapView` informs the player: "This map can't reach you over the relay connection. Ask the DM to connect you directly.".

### Controller & View State
- **State Machine:** `ActiveMapController` (`lib/application/map/active_map_controller.dart`) manages lifecycle transitions across `MapNone`, `MapLoading`, `MapDownloading`, `MapWaitingForPeer`, `MapConnecting`, `MapRelayOnly`, `MapStoreUnavailable`, `MapReady`, and `MapFailed`.
- **Grid Geometry:** `MapGridService`, `MapGridEditor` (`lib/application/map/map_grid_editor.dart`), and `lib/application/map/grid_geometry.dart` handle grid cell dimensions, pixel offsets, and Chebyshev 5e distance calculations ("every square counts once").
- **Token Rules & Placement:** `MapTokenService`, `MapTokenMover` (`lib/application/map/map_token_mover.dart`), `lib/application/map/map_token_rules.dart`, and `lib/application/map/map_token_candidates.dart` govern token authorization: DMs can move any token, while players are restricted to tokens linked to their assigned characters or owned minions.
- **UI Components:** The map is accessed via `MapScreen` in `lib/presentation/screens/map/map_screen.dart`, launched directly from buttons in `lib/presentation/screens/party_room_screen.dart` and `lib/presentation/screens/dm_dashboard_screen.dart`. Canvas rendering, token interaction layers, and control toolbars reside in `lib/presentation/widgets/map/` (`MapView`, `MapTokenLayer`, `MapGridOverlay`, `MapGridControls`, `MapTokenPanel`).

## Synchronization & Transport Topology

Party synchronization operates without central authority using a WebRTC-primary transport architecture managed by `CascadingTransportRouter` (`lib/application/services/cascading_transport_router.dart`) with timing constants in `TransportTimings.production` (`lib/application/services/transport_timings.dart`):

1. **WebRTC Mesh (`WebRtcMeshAdapter` implementing `MeshTransportPort`):**
   - Primary transport kept running for the entire lifetime of the room; the router never disconnects WebRTC when relay writing turns on.
   - Being alone in a room is not a network failure: a device with no known peers stays in `TransportState.webRtc` with zero relay writes.
   - Direct peer-to-peer data channels (`dn5e_mesh` and `dn5e_blob`) established via polite peer glare handling. Incoming signaling messages are serialized per peer on a Future chain while different peers run concurrently, early ICE candidates are queued per peer (up to `maxPendingIceCandidatesPerPeer = 50`) until `setRemoteDescription` completes, repeated `initializeRoom` calls cancel any prior signaling subscription and send one join after subscribing, `broadcastPayload` sends only on open channels without throwing when empty, and `peerLastHeard` is retained across `prunePeer` so the router can retry lost peers.
   - Carries bidirectional CvRDT state deltas, dice rolls (with raw field validation and room/time-window checks on arrival, plus `dice_roll_history` catch-up messages from peers for late joiners), and high-throughput blob transfer.
2. **Cloud Firestore Fallback Relay (`FirebaseFallbackAdapter`):**
   - Subscribed for the entire room lifetime on every device so direct-only and relay-writing devices never split a mixed room.
   - Writes to the relay only when at least one known peer (heard within the 45-second `knownPeerWindow`) has no open WebRTC channel past `unreachableGrace` (20 seconds), and stops writing as soon as every known peer has an open WebRTC channel again.
   - While relay writing is active, emits relay heartbeats every 15 seconds (`relayHeartbeatInterval`); writes zero heartbeats when not writing to the relay.
   - While a known peer lacks an open channel, the peer whose node ID sorts lower requests reconnection via `MeshTransportPort.connectToPeer` on a `[2s, 4s, 8s, 16s, 32s]` backoff schedule (`reconnectBackoffSchedule`), then every 60 seconds (`reconnectSteadyInterval`), evaluated every 1 second (`evaluationInterval`).
   - Relays JSON state payloads with an upper bound limit (`maxRelayPayloadLength = 999999` characters); inbound frames undergo SHA-256 LRU deduplication and sliding lookback filtering to prevent reflection loops.
3. **Offline Persistence & Anti-Entropy:**
   - When disconnected from all network transports, changes persist locally in IndexedDB / Hive.
   - Upon reconnecting, convergence executes via anti-entropy mechanisms (sync on start, transport activation, new peer connection, reply when behind, and periodic 30-second sweeps).
4. **Local Wi-Fi Stub (`LocalWifiAdapter`):**
   - `LocalWifiAdapter.initializeRoom` throws `UnsupportedError`. LAN discovery is currently a non-functional stub.

### Firestore Security & Data Paths
The Firestore database structure declared in `firestore.rules` enforces capability isolation:
- `rooms/{roomCode}`: Public lobby document containing only `roomCode`, `code`, `campaignId`, `rulesetId`, `campaignName`, `hostKeyHash`, `version`, `createdAt`, `lastUpdated`, `expiresAt`, and `isStateless`. Older room documents may still hold legacy keys (`activePlayers`, `partyTelemetry`, `sharedCharacters`, `partyPurse`, `memberPurses`, `characterRoster`) until the DM's device removes them with host proof.
- `rooms/{roomCode}/hostProof/current`: Write-only administrative proof. Rules verify `effectiveHash(hostProof.key) == room.hostKeyHash` before allowing room deletion, legacy key cleanup, legacy copy deletion, or modification of core identity fields (`campaignId`, `rulesetId`).
- `rooms/{roomCode}/nodes/{toNodeId}/signals/{signalId}`: Live ephemeral signaling exchange of WebRTC session descriptions and ICE candidates. The legacy `rooms/{roomCode}/signaling/{signalId}` rule is gone (everything there is denied).
- `rooms/{roomCode}/relay_messages/{messageId}`: Relayed sync messages for devices unable to negotiate direct P2P connections.
- `rooms/{roomCode}/loot/{lootId}`: Legacy path; each device reads it at most once to import old items into the synced campaign, and the DM's device deletes it with host proof. The rules allow nothing else there.
- `rooms/{roomCode}/events/{eventId}`: Legacy path; each device reads it at most once to import old events into the synced campaign, and the DM's device deletes it with host proof. The rules allow nothing else there.
- `rooms/{roomCode}/rolls/{rollId}`: Legacy path; its rule is gone (everything there is denied). Dice rolls travel through the transport, using the relay only as a fallback, and reach late joiners as a history message from peers.

## Trust model as built

- **No User Accounts:** There is no authentication system, sign-in screen, or Firebase Auth integration. The project avoids collecting personal identifying information.
- **Room Code as Capability:** The 6-character room code represents the capability to discover, read, and join a multiplayer session. Anyone holding the code can view shared characters and exchange state deltas.
- **Host Key & DM Passkey:** The DM device generates a cryptographically secure random UUID v4 (`CryptoUtils.generateHostKey()`). The Firestore room document stores only its SHA-256 hash (`hostKeyHash`). The raw UUID acts as the DM passkey. `PartyRoomService.claimDmRole()` verifies this passkey against `hostKeyHash` to grant co-DM capabilities.
- **Open Player Writing:** Any client holding the room code can write WebRTC signaling and fallback relay documents and refresh the room lease, but signals and relay messages must belong to an existing room, may only hold known fields, and must expire within 15 minutes (signals) or 2 hours (relay) with timestamps at most 10 minutes ahead. Anyone with the room code can still delete a signal (on purpose, until Network slice 8). On a hosted room, changing the campaign name or other core lobby fields requires the host proof.
- **Non-Authoritative P2P Messaging:** State deltas exchanged peer-to-peer or over relay are not authorised per writer; any connected device can emit CRDT joins. DM-specific controls (such as moving any token or modifying foreign characters) are enforced solely in the client UI.
- **App Check:** reCAPTCHA-based App Check is enforced in the Firebase console (external infrastructure configuration not represented in the repository) to mitigate automated abuse.
- **DM Notes Stay Local:** DM notes are never sent to other devices; they live only in the browser where they were typed and in the DM backup.

## State-Based Distributed Synchronization (CvRDT)

- **Join-Semilattice Convergence:** Replicated state converges deterministically via commutative, associative, and idempotent join functions (`CampaignProfile.join`, `RoomNodeState.join`).
- **Logical Time:** Causality is ordered using Hybrid Logical Clocks (`HybridLogicalClock`) with lexicographical `nodeId` tie-breaking.
- **Granular Fault Isolation:** Replicated state merges isolate errors per subresource (`entityInstances`, `containers`, `characters`). A malformed or unresolvable entity is preserved without aborting the join of other valid entities.
- **Currency Counters:** Party currency balances replicate using Positive-Negative Counters (`PnCounter`), decrementing via signed differential adjustments rather than absolute scalars.
- **Party Character Status:** Character status is a synced field of the campaign (`partyStatus`, a `CrdtOrSet<String>` with one entry per character, last writer wins, removed with a tombstone when a character leaves the roster, and checked on every device via `checkCharacterStatus` before it is shown). Status travels like every other campaign change (over WebRTC, using the relay only while a peer is unreachable).
- **Party Vault and Event Log:** The shared vault is a synced field of the campaign (`partyLoot`, a `CrdtOrSet<String>` with one entry per loot item, last writer wins, checked on every device via `checkLootItem` before it is shown, capped at 200 items by purging the oldest archived item or refusing adds when no archived items remain). The party event log (`changeLog`) keeps the newest 200 events in `(timestamp, id)` order. New event times are stamped in UTC, and an event dated more than five minutes ahead is refused on arrival. Both travel like every other campaign change (over WebRTC, using the relay only while a peer is unreachable).

## Legacy Data

Pre-CRDT campaign records stored coins in scalar fields, which map to an initial PN-counter slot (`init`). When two replicas that both hold legacy balances merge, identical balances converge to that balance, while differing balances resolve to the per-denomination maximum rather than their sum. This prevents doubling coins across normal two-device baselines of the same campaign; subsequent credits and debits via CRDT operations mutate independent replica slots and add normally.
