import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/invite_link.dart';
import '../../../domain/models/party/campaign_membership.dart';
import '../../../domain/utils/join_secret.dart';
import '../../../infrastructure/services/haptic_service.dart';

const String _kDefaultInviteOrigin = 'https://5e.dangerouslynerdy.com';

/// Resolves the origin to use when building an invite link.
///
/// Uses [origin] (or [Uri.base]) when it has an `http` or `https` scheme with
/// a non-empty host; falls back to the canonical production origin in non-HTTP
/// environments (such as unit/widget tests running under `file://`).
Uri resolveInviteOrigin([Uri? origin]) {
  final candidate = origin ?? Uri.base;
  if ((candidate.scheme == 'http' || candidate.scheme == 'https') &&
      candidate.host.isNotEmpty) {
    return candidate;
  }
  return Uri.parse(_kDefaultInviteOrigin);
}

/// Returns the user-facing button label / tooltip for copying a room invite or
/// legacy room code.
String copyRoomInviteLabel({required bool hasSecret}) =>
    hasSecret ? 'Copy invite link' : 'Copy room code';

/// Builds the clipboard payload for sharing a DM passkey.
///
/// Rooms with a [JoinSecret] copy `Invite: <link>\nHostKey: <key>`;
/// legacy rooms keep `Room: <roomCode>\nHostKey: <key>`.
String buildPasskeyCopyPayload({
  required CampaignMembership membership,
  Uri? origin,
}) {
  final hostKey = membership.hostKey ?? '';
  final secret = membership.joinSecret;
  if (secret != null) {
    final link = InviteLink.build(
      resolveInviteOrigin(origin),
      InviteKind.campaign,
      secret,
    );
    return 'Invite: $link\nHostKey: $hostKey';
  }
  return 'Room: ${membership.roomCode}\nHostKey: $hostKey';
}

/// The single presentation helper for copying a room invite link (for rooms
/// with a [JoinSecret]) or a legacy room code (for old rooms).
Future<void> copyRoomInvite(
  BuildContext context, {
  required String roomCode,
  required InviteKind kind,
  required JoinSecret? joinSecret,
  Uri? origin,
}) async {
  final String clipboardText;
  final String snackBarText;

  if (joinSecret != null) {
    clipboardText = InviteLink.build(
      resolveInviteOrigin(origin),
      kind,
      joinSecret,
    );
    snackBarText = 'Invite link copied. Paste it into your group chat.';
  } else {
    clipboardText = roomCode;
    snackBarText = 'Room code copied.';
  }

  await Clipboard.setData(ClipboardData(text: clipboardText));
  if (!context.mounted) return;
  HapticService.lightImpact(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(snackBarText),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ),
  );
}
