import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../../application/services/room_document_port.dart';
import '../../../domain/invite_link.dart';
import '../../../domain/models/party/campaign_membership.dart';
import '../../../domain/utils/join_secret.dart';
import '../../../infrastructure/di/injection_container.dart';
import '../../../infrastructure/services/dice_room_service.dart';
import '../party/copy_room_invite.dart';

class JoinCreateRoomDialog extends StatefulWidget {
  final List<CampaignMembership> campaigns;
  final String? initialPlayerName;
  final String? initialRoomCode;
  final InviteLink? initialInvite;
  final Function(String roomCode, String playerName)? onJoinRoom;

  const JoinCreateRoomDialog({
    super.key,
    required this.campaigns,
    this.initialPlayerName,
    this.initialRoomCode,
    this.initialInvite,
    this.onJoinRoom,
  });

  static Future<void> show(
    BuildContext context, {
    required List<CampaignMembership> campaigns,
    String? initialPlayerName,
    String? initialRoomCode,
    InviteLink? initialInvite,
    Function(String roomCode, String playerName)? onJoinRoom,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => JoinCreateRoomDialog(
        campaigns: campaigns,
        initialPlayerName: initialPlayerName,
        initialRoomCode: initialRoomCode,
        initialInvite: initialInvite,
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
  bool _isChecking = false;
  JoinSecret? _pendingSecret;
  String? _selectedCampaignRoomCode;

  @override
  void initState() {
    super.initState();
    final defaultName =
        widget.initialPlayerName ?? _roomService.playerName ?? '';
    _pendingSecret = widget.initialInvite?.secret ?? _roomService.activeJoinSecret;
    final defaultRoom = _pendingSecret != null
        ? ''
        : (widget.initialRoomCode ?? _roomService.activeRoomCode ?? '');
    _nameController = TextEditingController(text: defaultName);
    _roomController = TextEditingController(text: defaultRoom);
    _roomController.addListener(_onRoomInputChanged);
    _rememberRoom =
        _roomService.isSessionRemembered || _roomService.activeRoomCode == null;
  }

  void _onRoomInputChanged() {
    final raw = _roomController.text.trim();
    if (_pendingSecret == null && raw.isNotEmpty) {
      final parsed = InviteLink.tryParse(raw);
      if (parsed != null) {
        setState(() {
          _pendingSecret = parsed.secret;
          _selectedCampaignRoomCode = null;
          _roomController.clear();
        });
      }
    }
  }

  @override
  void dispose() {
    _roomController.removeListener(_onRoomInputChanged);
    _nameController.dispose();
    _roomController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final rawRoom = _roomController.text.trim();
    final parsedInvite =
        _pendingSecret == null ? InviteLink.tryParse(rawRoom) : null;
    final parsedSecret = _pendingSecret ?? parsedInvite?.secret;

    if (name.isEmpty || (parsedSecret == null && rawRoom.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter both your name and a room code.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (parsedSecret != null) {
      _roomService.joinRoomBySecret(
        secret: parsedSecret,
        playerName: name,
        remember: _rememberRoom,
      );
      widget.onJoinRoom?.call(parsedSecret.roomId, name);
      Navigator.pop(context);
      return;
    }

    final room = rawRoom.toUpperCase();
    final isPickedCampaign = _selectedCampaignRoomCode == room ||
        widget.campaigns.any((c) => c.roomCode.toUpperCase() == room);
    final isRememberedActive =
        _roomService.activeRoomCode?.toUpperCase() == room;

    if (!isPickedCampaign && !isRememberedActive) {
      setState(() => _isChecking = true);
      Map<String, Object?>? doc;
      try {
        doc = await sl<IRoomDocumentPort>().getRoomDocument(roomCode: room);
      } catch (_) {
        doc = null;
      }
      if (!mounted) return;
      setState(() => _isChecking = false);
      if (doc == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "That old room code isn't open. Paste an invite link, or press New to start a room.",
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
    }

    _roomService.joinRoom(room, name, remember: _rememberRoom);
    widget.onJoinRoom?.call(room, name);
    Navigator.pop(context);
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
                    final match = sortedCampaigns.where(
                      (c) => c.roomCode == selectedCode,
                    );
                    final campaignSecret =
                        match.isNotEmpty ? match.first.joinSecret : null;
                    setState(() {
                      _selectedCampaignRoomCode =
                          selectedCode.trim().toUpperCase();
                      if (campaignSecret != null) {
                        _pendingSecret = campaignSecret;
                        _roomController.clear();
                      } else {
                        _pendingSecret = null;
                        _roomController.text =
                            selectedCode.trim().toUpperCase();
                      }
                    });
                  }
                },
              ),
              const SizedBox(height: 14),
            ],

            // Room Code / Invite Link Input with Generator
            Row(
              children: [
                Expanded(
                  child: _pendingSecret != null
                      ? InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Invite link or room code',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.link,
                                  size: 18, color: colorScheme.primary),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Invite link received',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _pendingSecret = null;
                                    _selectedCampaignRoomCode = null;
                                    _roomController.clear();
                                  });
                                },
                                child: const Text('Clear'),
                              ),
                            ],
                          ),
                        )
                      : TextField(
                          controller: _roomController,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          style: TextStyle(
                              color: colorScheme.onSurface,
                              fontWeight: FontWeight.bold),
                          decoration: InputDecoration(
                            labelText: 'Invite link or room code',
                            hintText: 'Paste an invite link, or press New',
                            hintStyle: TextStyle(
                                color: colorScheme.onSurface
                                    .withValues(alpha: 0.38)),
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
                  onPressed: _isChecking
                      ? null
                      : () {
                          final secret = JoinSecret.generate();
                          setState(() {
                            _pendingSecret = secret;
                            _selectedCampaignRoomCode = null;
                            _roomController.clear();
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
            if (_pendingSecret != null ||
                _roomService.activeRoomCode != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    final secret =
                        _pendingSecret ?? _roomService.activeJoinSecret;
                    final code =
                        secret?.roomId ?? _roomService.activeRoomCode ?? '';
                    if (code.isEmpty) return;
                    copyRoomInvite(
                      context,
                      roomCode: code,
                      kind: InviteKind.dice,
                      joinSecret: secret,
                    );
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: Text(
                    copyRoomInviteLabel(
                      hasSecret: (_pendingSecret ??
                              _roomService.activeJoinSecret) !=
                          null,
                    ),
                  ),
                ),
              ),
            ],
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
