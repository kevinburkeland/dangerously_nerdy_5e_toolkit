import 'package:meta/meta.dart';

import '../../domain/invite_link.dart';
import 'invite_url_port.dart';

/// Outcome of inspecting the startup URL fragment for an invite link.
enum StartupInviteStatus { none, valid, invalid }

/// Immutable result of [takeInviteFromUrl].
@immutable
final class StartupInviteResult {
  const StartupInviteResult.none()
      : status = StartupInviteStatus.none,
        invite = null;

  const StartupInviteResult.valid(InviteLink this.invite)
      : status = StartupInviteStatus.valid;

  const StartupInviteResult.invalid()
      : status = StartupInviteStatus.invalid,
        invite = null;

  final StartupInviteStatus status;
  final InviteLink? invite;

  static const String invalidMessage =
      "That invite link isn't valid. Ask for a new one.";
}

/// Reads the startup URL fragment once from [port].
///
/// Whenever the fragment contains `join=`, [InviteUrlPort.replaceFragmentWithNothing]
/// is called immediately (whether the invite parses or not) before anything
/// else uses the value.
StartupInviteResult takeInviteFromUrl(InviteUrlPort port) {
  final fragment = port.currentFragment();
  if (!fragment.contains('join=')) {
    return const StartupInviteResult.none();
  }

  port.replaceFragmentWithNothing();

  final parsed = InviteLink.tryParse(fragment);
  if (parsed == null) {
    return const StartupInviteResult.invalid();
  }
  return StartupInviteResult.valid(parsed);
}
