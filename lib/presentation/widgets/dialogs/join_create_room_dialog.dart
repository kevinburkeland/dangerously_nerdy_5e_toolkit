import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../domain/models/party/campaign_membership.dart';
import '../../../domain/utils/join_secret.dart';
import '../../../infrastructure/services/dice_room_service.dart';

class JoinCreateRoomDialog extends StatefulWidget {
  final List<CampaignMembership> campaigns;
  final String? initialPlayerName;
  final String? initialRoomCode;
  final Function(String roomCode, String playerName)? onJoinRoom;

  const JoinCreateRoomDialog({
    super.key,
    required this.campaigns,
    this.initialPlayerName,
    this.initialRoomCode,
    this.onJoinRoom,
  });

  static Future<void> show(
    BuildContext context, {
    required List<CampaignMembership> campaigns,
    String? initialPlayerName,
    String? initialRoomCode,
    Function(String roomCode, String playerName)? onJoinRoom,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => JoinCreateRoomDialog(
        campaigns: campaigns,
        initialPlayerName: initialPlayerName,
        initialRoomCode: initialRoomCode,
        onJoinRoom: onJoinRoom,
      ),
    );
  }

  @override
  State<JoinCreateRoomDialog> createState() => _JoinCreateRoomDialogState();
}

class _JoinCreateRoomDialogState extends State<JoinCreateRoomDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _roomController;
  final DiceRoomService _roomService = DiceRoomService();
  bool _rememberRoom = true;
  JoinSecret? _pendingSecret;

  @override
  void initState() {
    super.initState();
    final defaultName =
        widget.initialPlayerName ?? _roomService.playerName ?? '';
    final defaultRoom =
        widget.initialRoomCode ?? _roomService.activeRoomCode ?? '';
    _nameController = TextEditingController(text: defaultName);
    _roomController = TextEditingController(text: defaultRoom);
    _rememberRoom =
        _roomService.isSessionRemembered || _roomService.activeRoomCode == null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _roomController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final room = _roomController.text.trim().toUpperCase();
    final parsedSecret = _pendingSecret ?? JoinSecret.tryParse(room);
    if (name.isNotEmpty && parsedSecret != null) {
      _roomService.joinRoomBySecret(
        secret: parsedSecret,
        playerName: name,
        remember: _rememberRoom,
      );
      widget.onJoinRoom?.call(parsedSecret.roomId, name);
      Navigator.pop(context);
    } else if (name.isNotEmpty && room.isNotEmpty) {
      _roomService.joinRoom(room, name, remember: _rememberRoom);
      widget.onJoinRoom?.call(room, name);
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter both your name and a room code.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final sortedCampaigns = List<CampaignMembership>.from(widget.campaigns)
      ..sort((a, b) => b.lastPlayed.compareTo(a.lastPlayed));

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          Icon(Icons.hub, color: colorScheme.primary),
          const SizedBox(width: 10),
          Text(
            'Shared Dice Room',
            style: TextStyle(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Join or create a live shared dice room to see everyone\'s rolls and broadcast your quick rolls in real time.',
              style:
                  TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 16),

            // Player Name Input
            TextField(
              controller: _nameController,
              autofocus: widget.initialPlayerName == null ||
                  widget.initialPlayerName!.isEmpty,
              maxLength: 50,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _submit(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                    RegExp(r"[a-zA-Z0-9 _\-\'\.]")),
              ],
              style: TextStyle(color: colorScheme.onSurface),
              decoration: InputDecoration(
                counterText: '',
                labelText: 'Your Display Name',
                hintText: 'e.g. Alden, DM Kevin',
                hintStyle: TextStyle(
                    color: colorScheme.onSurface.withValues(alpha: 0.38)),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 14),

            // Your campaigns Dropdown (when non-empty)
            if (sortedCampaigns.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Your campaigns',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                items: [
                  for (final campaign in sortedCampaigns)
                    DropdownMenuItem<String>(
                      value: campaign.roomCode,
                      child: Text(
                        '${campaign.campaignName} (${campaign.roomCode})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (selectedCode) {
                  if (selectedCode != null) {
                    setState(() {
                      _roomController.text = selectedCode.trim().toUpperCase();
                    });
                  }
                },
              ),
              const SizedBox(height: 14),
            ],

            // Room Code Input with Generator
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _roomController,
                    maxLength: 30,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'[a-zA-Z0-9\-]')),
                      TextInputFormatter.withFunction(
                        (oldVal, newVal) =>
                            newVal.copyWith(text: newVal.text.toUpperCase()),
                      ),
                    ],
                    style: TextStyle(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.bold),
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      counterText: '',
                      labelText: 'Room Code',
                      hintText: 'e.g. ROOM-A82F',
                      hintStyle: TextStyle(
                          color: colorScheme.onSurface.withValues(alpha: 0.38)),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme.primaryContainer,
                    foregroundColor: colorScheme.onPrimaryContainer,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 16),
                  ),
                  onPressed: () {
                    final secret = JoinSecret.generate();
                    setState(() {
                      _pendingSecret = secret;
                      _roomController.text = 'New invite-only room';
                    });
                  },
                  child: const Column(
                    children: [
                      Icon(Icons.autorenew, size: 18),
                      Text('New',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Remember Room Switch / Checkbox
            Material(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.2)),
              ),
              child: CheckboxListTile(
                value: _rememberRoom,
                onChanged: (val) => setState(() => _rememberRoom = val ?? true),
                title: const Text(
                  'Remember room on this device',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Automatically reconnect on future visits until you choose to leave',
                  style: TextStyle(fontSize: 11),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                dense: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel',
              style: TextStyle(color: colorScheme.onSurfaceVariant)),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: colorScheme.primary,
            foregroundColor: colorScheme.onPrimary,
          ),
          onPressed: _submit,
          icon: const Icon(Icons.meeting_room, size: 18),
          label: const Text('Enter Room',
              style: TextStyle(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}
