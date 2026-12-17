/// Shared Firestore transport limits mirrored in `firestore.rules` and verified
/// by `test/infrastructure/compliance/firestore_transport_limits_bar_test.dart`.
library;

/// Maximum allowed future skew for `timestamp` on relay and signaling writes
/// (10 minutes).
const int kMaxFutureTimestampSkewMs = 600000;

/// Maximum allowed `expireAt` window for `relay_messages` creates (2 hours).
const int kMaxRelayExpireAtWindowMs = 7200000;

/// Maximum allowed `expireAt` window for `signals` creates (15 minutes).
const int kMaxSignalExpireAtWindowMs = 900000;

/// Default client-written `expireAt` lifetime for relay messages (1 hour).
const Duration kRelayExpireAtDuration = Duration(hours: 1);

/// Default client-written `expireAt` lifetime for signaling messages (10 minutes).
const Duration kSignalExpireAtDuration = Duration(minutes: 10);

/// Maximum number of documents fetched by each relay or signal mailbox listener.
const int kFirestoreListenerLimit = 100;
