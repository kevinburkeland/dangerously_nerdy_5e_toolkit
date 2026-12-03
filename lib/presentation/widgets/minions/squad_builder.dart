import 'package:material_ui/material_ui.dart';
import '../../../domain/models/animated_object.dart';
import '../../../domain/models/monster_codex_data.dart';
import '../../../domain/models/spell_session.dart';
import '../../../domain/models/srd_summons/srd_summons_library.dart';
import '../../visual/minion_stat_block_ui.dart';
import '../../../infrastructure/services/a11y_service.dart';
import '../../theme/app_theme.dart';
import '../dialogs/creature_stat_block_dialog.dart';
import '../glyphs/dnd_glyph.dart';

class SquadBuilderBottomSheet extends StatefulWidget {
  final SpellSession session;
  final VoidCallback onSquadUpdated;

  const SquadBuilderBottomSheet({
    super.key,
    required this.session,
    required this.onSquadUpdated,
  });

  @override
  State<SquadBuilderBottomSheet> createState() =>
      _SquadBuilderBottomSheetState();
}

class _SquadBuilderBottomSheetState extends State<SquadBuilderBottomSheet> {
  late SummonPreset _selectedPreset;

  @override
  void initState() {
    super.initState();
    _selectedPreset = widget.session.activePreset;
  }

  void _showFeedback(String message,
      {bool isError = false, Color? customColor, String? prefixIcon}) {
    A11yService.announce(message);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    final displayContent =
        prefixIcon != null ? '$prefixIcon $message' : message;
    final bgColor =
        customColor ?? (isError ? Colors.redAccent : const Color(0xFF3F2B96));

    messenger.showSnackBar(
      SnackBar(
        content: Text(displayContent),
        backgroundColor: bgColor,
        duration: Duration(seconds: isError ? 4 : 3),
        action: SnackBarAction(
          label: 'Dismiss',
          textColor: Colors.white,
          onPressed: messenger.hideCurrentSnackBar,
        ),
      ),
    );
  }

  void _addPresetObjects(ObjectSize size, int count, {String? customName}) {
    int added = 0;
    for (int i = 0; i < count; i++) {
      if (widget.session.canAddObject(size)) {
        widget.session.addObject(size, customName: customName);
        added++;
      } else {
        _showFeedback(
          'Not enough remaining point capacity for more ${size.displayName} objects!',
          isError: true,
        );
        break;
      }
    }
    if (added > 0) {
      _showFeedback('Added $added ${customName ?? size.displayName} to squad.');
    }
    setState(() {});
    widget.onSquadUpdated();
  }

  void _addMinions(MonsterStatBlock statBlock, int count) {
    int added = 0;
    for (int i = 0; i < count; i++) {
      if (widget.session.canAddMinion(statBlock)) {
        widget.session.addMinionFromStatBlock(statBlock);
        added++;
      } else {
        final maxAllowed = widget.session.getMaxAllowedCount(statBlock.id);
        final msg = maxAllowed <= 0
            ? '${statBlock.name} is not available at spell slot level ${widget.session.spellLevel}!'
            : 'Reached limit ($maxAllowed) for ${statBlock.name} at slot level ${widget.session.spellLevel}!';
        _showFeedback(msg, isError: true);
        break;
      }
    }
    if (added > 0) {
      _showFeedback('Added $added ${statBlock.name} to squad.');
    }
    setState(() {});
    widget.onSquadUpdated();
  }

  void _rollBagOfTricks() {
    final pulled = widget.session.rollBagOfTricks();
    _showFeedback(
      'Pulled a ${pulled.name} from the Bag of Tricks!',
      prefixIcon: '🎲',
      customColor: Colors.purpleAccent,
    );
    setState(() {});
    widget.onSquadUpdated();
  }

  void _rollHornOfValhalla(String variant, String label) {
    final count = widget.session.rollHornOfValhalla(variant);
    _showFeedback(
      'Blew the $label and summoned $count Berserkers!',
      prefixIcon: '📯',
      customColor: Colors.deepOrange,
    );
    setState(() {});
    widget.onSquadUpdated();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final tabletop = theme.extension<TabletopColors>() ??
        (isDark ? TabletopColors.dark : TabletopColors.light);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color:
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Header & Preset Picker
            Text(
              '🔮 SELECT SPELL OR ITEM',
              style: TextStyle(
                  color: primary, fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: tabletop.cardBackground,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: primary.withValues(alpha: 0.5)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<SummonPreset>(
                  value: SrdSummonsLibrary.allPresets.firstWhere(
                    (p) => p.id == _selectedPreset.id,
                    orElse: () => _selectedPreset,
                  ),
                  dropdownColor: tabletop.cardBackground,
                  isExpanded: true,
                  icon: Icon(Icons.arrow_drop_down, color: primary),
                  items: [
                    ...SrdSummonsLibrary.spellPresets.map((preset) {
                      final isHomebrew = preset.id == 'homebrew_minions';
                      return DropdownMenuItem<SummonPreset>(
                        value: preset,
                        child: Text(
                          isHomebrew
                              ? '✨ ${preset.name} (${preset.levelDisplay})'
                              : '🔮 ${preset.name} (${preset.levelDisplay})',
                          style: TextStyle(
                            color: isHomebrew
                                ? (isDark
                                    ? Colors.purpleAccent
                                    : Colors.deepPurple)
                                : theme.colorScheme.onSurface,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      );
                    }),
                    ...SrdSummonsLibrary.magicItemPresets.map((preset) {
                      return DropdownMenuItem<SummonPreset>(
                        value: preset,
                        child: Text(
                          '📯 ${preset.name} (${preset.levelDisplay})',
                          style: TextStyle(
                              color: isDark
                                  ? Colors.purpleAccent
                                  : theme.colorScheme.secondary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                      );
                    }),
                  ],
                  onChanged: (newVal) {
                    if (newVal != null) {
                      setState(() {
                        _selectedPreset = newVal;
                        widget.session.switchPreset(newVal);
                      });
                      widget.onSquadUpdated();
                    }
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Bag of Tricks Special Action
            if (_selectedPreset.isRandomTable) ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: theme.colorScheme.secondary,
                  foregroundColor: theme.colorScheme.onSecondary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.casino),
                label: const Text('🎲 Roll & Pull Random Animal from Bag',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                onPressed: _rollBagOfTricks,
              ),
              const SizedBox(height: 16),
            ],

            // Horn of Valhalla Special Variant Rollers
            if (_selectedPreset.id.startsWith('horn_of_valhalla') ||
                _selectedPreset.id == 'horn_of_valhalla') ...[
              Text(
                'ROLL HORN OF VALHALLA VARIANTS',
                style: TextStyle(
                    color: primary, fontSize: 12, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('Silver (2d4+2)',
                      () => _rollHornOfValhalla('silver', 'Silver Horn')),
                  _buildChip('Brass (3d4+3)',
                      () => _rollHornOfValhalla('brass', 'Brass Horn')),
                  _buildChip('Bronze (4d4+4)',
                      () => _rollHornOfValhalla('bronze', 'Bronze Horn')),
                  _buildChip('Iron (5d4+5)',
                      () => _rollHornOfValhalla('iron', 'Iron Horn')),
                ],
              ),
              const SizedBox(height: 16),
            ],

            // Quick Add Section for Current Preset
            Text(
              '⚡ QUICK ADD MINIONS',
              style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            if (_selectedPreset.id == 'animate_objects') ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip(
                      '10x Tiny (Coins)',
                      () => _addPresetObjects(ObjectSize.tiny, 10,
                          customName: 'Animated Coin')),
                  _buildChip(
                      '5x Small (Daggers)',
                      () => _addPresetObjects(ObjectSize.small, 5,
                          customName: 'Animated Dagger')),
                  _buildChip(
                      '5x Medium (Swords)',
                      () => _addPresetObjects(ObjectSize.medium, 5,
                          customName: 'Animated Sword')),
                  _buildChip(
                      '2x Large (Statues)',
                      () => _addPresetObjects(ObjectSize.large, 2,
                          customName: 'Animated Statue')),
                  _buildChip(
                      '1x Huge (Boulders)',
                      () => _addPresetObjects(ObjectSize.huge, 1,
                          customName: 'Animated Boulder')),
                ],
              ),
            ] else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _selectedPreset.effectiveStatBlocks.map((sb) {
                  return _buildChip('+1 ${sb.name}', () => _addMinions(sb, 1));
                }).toList(),
              ),
            ],

            const SizedBox(height: 20),

            // Stat Block Cards List for active preset
            Text(
              '➕ AVAILABLE ${widget.session.activePreset.name.toUpperCase()} CREATURES',
              style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            Column(
              children: _selectedPreset.effectiveStatBlocks.map((sb) {
                final isHb = MonsterCodexLibrary.homebrewMonsters
                    .any((m) => m.id.slug == sb.id);
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.black26
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: sb.accentColor.withValues(alpha: 0.4)),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      onTap: () => CreatureStatBlockDialog.show(
                        context,
                        statBlock: sb,
                        onAddToSquad: () => _addMinions(sb, 1),
                      ),
                      leading: DndGlyph.monster(
                        creatureType: sb.glyphCreatureType,
                        crTier: sb.glyphCrTier,
                        actionRings: sb.glyphActionRings,
                        size: 38,
                        isDarkMode: isDark,
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              sb.name,
                              style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.bold),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isHb) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Colors.purple.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                    color: Colors.purpleAccent
                                        .withValues(alpha: 0.6)),
                              ),
                              child: const Text('HOMEBREW',
                                  style: TextStyle(
                                      color: Colors.purpleAccent,
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                          if (sb.hasPackTactics) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: primary.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('Pack Tactics',
                                  style: TextStyle(
                                      color: primary,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        '${sb.crDisplay ?? '—'} | HP ${sb.formattedHp} | AC ${sb.formattedAc} | +${sb.attackBonus} to hit | ${sb.fullDamageFormula}',
                        style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 11),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(Icons.info_outline,
                                color: sb.accentColor, size: 20),
                            tooltip: '${sb.name} Full Stat Block',
                            onPressed: () => CreatureStatBlockDialog.show(
                              context,
                              statBlock: sb,
                              onAddToSquad: () => _addMinions(sb, 1),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.add_circle, color: primary),
                            tooltip: 'Add 1 ${sb.name} to squad',
                            onPressed: () => _addMinions(sb, 1),
                          ),
                          if (_selectedPreset.id != 'animate_objects')
                            Semantics(
                              label: 'Add 4 ${sb.name} to squad',
                              button: true,
                              excludeSemantics: true,
                              child: TextButton(
                                onPressed: () => _addMinions(sb, 4),
                                child: Text('+4',
                                    style: TextStyle(
                                        color: primary,
                                        fontWeight: FontWeight.bold)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: theme.colorScheme.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(String label, VoidCallback onTap) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final tabletop = theme.extension<TabletopColors>() ??
        (isDark ? TabletopColors.dark : TabletopColors.light);
    return ActionChip(
      backgroundColor: tabletop.cardBackground,
      side: BorderSide(color: primary.withValues(alpha: 0.6), width: 1),
      label: Text(label,
          style: TextStyle(
              color: primary, fontWeight: FontWeight.bold, fontSize: 12)),
      onPressed: onTap,
    );
  }
}
