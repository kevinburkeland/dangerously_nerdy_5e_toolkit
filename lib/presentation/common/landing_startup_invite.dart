import 'package:material_ui/material_ui.dart';

import '../../application/services/startup_invite_handler.dart';
import '../../domain/invite_link.dart';
import '../../domain/models/party/campaign_membership.dart';
import '../../infrastructure/party/campaign_registry_service.dart';
import '../../infrastructure/party/party_room_service.dart';
import '../screens/party_room_screen.dart';
import '../widgets/dialogs/join_create_room_dialog.dart';
import '../widgets/party/campaign_dialogs.dart';

/// Handles a startup invite result on [LandingScreen]: shows the invalid-link
/// snack bar, or opens the campaign / dice join dialog pre-filled with the
/// invite secret.
void handleLandingStartupInvite(
  BuildContext context,
  StartupInviteResult result,
) {
  if (result.status == StartupInviteStatus.invalid) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(StartupInviteResult.invalidMessage),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }
  final invite = result.invite;
  if (invite == null) return;
  if (invite.kind == InviteKind.dice) {
    JoinCreateRoomDialog.show(
      context,
      campaigns: CampaignRegistryService().memberships,
      initialInvite: invite,
    );
  } else {
    JoinCampaignDialog.show(
      context,
      initialInvite: invite,
      onJoined: (roomCode) {
        if (!context.mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => PartyRoomScreen(roomCode: roomCode),
          ),
        );
      },
    );
  }
}

/// Formats how long ago a campaign was last played.
String formatLastPlayedAge(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}

/// Executes a confirmed permanent campaign delete from [LandingScreen].
Future<void> executeLandingCampaignDelete(
  BuildContext context,
  CampaignMembership m,
) async {
  try {
    await PartyRoomService().deleteCampaign(
      roomCode: m.roomCode,
      hostKey: m.hostKey,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Campaign "${m.campaignName}" permanently deleted')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Error deleting campaign: $e'),
            backgroundColor: Colors.red),
      );
    }
  }
}
