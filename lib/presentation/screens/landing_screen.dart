import '../widgets/summon_preset_glyph_extension.dart';
import 'package:material_ui/material_ui.dart';
import '../../domain/models/dm_screen_data.dart';
import '../common/landing_tool_item.dart';
import '../../domain/models/party/campaign_membership.dart';
import '../../domain/models/spellbook_data.dart';
import '../providers/settings_provider.dart';
import '../../domain/models/srd_summons/srd_summons_library.dart';
import '../../infrastructure/services/haptic_service.dart';
import '../../infrastructure/party/campaign_registry_service.dart';
import '../../infrastructure/party/party_room_service.dart';
import '../../infrastructure/persistence/campaign_profile_service.dart';
import '../../domain/utils/pwa_helper.dart';
import '../widgets/dialogs/action_economy_dialog.dart';
import '../widgets/dialogs/condition_reference_dialog.dart';
import '../widgets/dm_reference/rules_edition_toggle.dart';
import '../widgets/interactive/pressable_card.dart';
import '../widgets/dialogs/legal_dialogs.dart';
import '../widgets/app_logo.dart';
import '../widgets/glyphs/dnd_glyph.dart';
import '../widgets/party/campaign_dialogs.dart';
import '../widgets/dialogs/join_create_room_dialog.dart';
import '../../application/services/startup_invite_handler.dart';
import '../../domain/invite_link.dart';
import '../widgets/room_banner_widget.dart';
import 'dm_dashboard_screen.dart';
import 'party_room_screen.dart';
import 'settings_screen.dart';
import '../common/site_footer.dart';
import '../../infrastructure/di/injection_container.dart';

class LandingScreen extends StatefulWidget {
  final StartupInviteResult startupInvite;

  const LandingScreen({
    super.key,
    this.startupInvite = const StartupInviteResult.none(),
  });

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _handledStartupInvite = false;

  late final List<LandingToolItem> _tools;

  @override
  void initState() {
    super.initState();
    _tools = LandingToolRegistry.defaultTools;
    sl<PartyRoomService>().syncAllExistingCampaignsToFirestore();
    if (widget.startupInvite.status != StartupInviteStatus.none) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleStartupInviteIfNeeded();
      });
    }
  }

  void _handleStartupInviteIfNeeded() {
    if (!mounted || _handledStartupInvite) return;
    _handledStartupInvite = true;
    final result = widget.startupInvite;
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
          if (!mounted) return;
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query;
    });
  }

  void _clearSearch() {
    HapticService.selectionTick(context);
    _searchController.clear();
    setState(() {
      _searchQuery = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim();
    final isSearching = query.isNotEmpty;
    final searchResults = _tools.where((t) => t.matches(query)).toList();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final activeEdition =
        SettingsScope.maybeOf(context)?.settings.rulesEdition ??
            DmRulesEdition.v2024;

    return Scaffold(
      appBar: AppBar(
        elevation: 2,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 32),
            const SizedBox(width: 10),
            Flexible(
              child: Semantics(
                header: true,
                child: const Text(
                  'DangerouslyNerdy 5e Toolkit',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          RulesEditionToggle(
            currentEdition: activeEdition,
            onEditionChanged: (newEdition) {
              SettingsScope.maybeOf(context)?.setRulesEdition(newEdition);
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Preferences & Theme Settings',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => buildProductionSettingsScreen(resolveAppWipePorts())),
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'Quick References & More',
            onSelected: (val) {
              if (val == 'economy') ActionEconomyDialog.show(context);
              if (val == 'conditions') ConditionReferenceDialog.show(context);
              if (val == 'install') PwaHelper.promptInstall();
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'economy',
                child: Row(
                  children: [
                    Icon(Icons.flash_on_outlined,
                        color: theme.colorScheme.primary, size: 20),
                    const SizedBox(width: 10),
                    const Text('Action Economy Guide'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'conditions',
                child: Row(
                  children: [
                    Icon(Icons.medical_information_outlined,
                        color: theme.colorScheme.secondary, size: 20),
                    const SizedBox(width: 10),
                    const Text('Status Effects & Conditions'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'install',
                child: Row(
                  children: [
                    Icon(Icons.download_for_offline,
                        color: theme.colorScheme.primary, size: 20),
                    const SizedBox(width: 10),
                    const Text('Install PWA App'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCampaignHubSection(context, isDark),
                  const SizedBox(height: 16),
                  RoomBannerWidget(),
                  const SizedBox(height: 16),

                  // HIGH-CONTRAST SEARCH BAR
                  Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSearching
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant
                                .withValues(alpha: 0.4),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isSearching
                              ? theme.colorScheme.primary.withValues(alpha: 0.1)
                              : Colors.black.withValues(alpha: 0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      style: TextStyle(
                          color: theme.colorScheme.onSurface, fontSize: 15),
                      cursorColor: theme.colorScheme.primary,
                      decoration: InputDecoration(
                        hintText:
                            'Search tools, spells, summons (e.g. wolves, dice, undead, bag)...',
                        hintStyle: TextStyle(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.4),
                            fontSize: 14),
                        prefixIcon: Icon(Icons.search,
                            color: theme.colorScheme.primary, size: 22),
                        suffixIcon: isSearching
                            ? IconButton(
                                icon: Icon(Icons.clear_rounded,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.6),
                                    size: 20),
                                tooltip: 'Clear Search',
                                onPressed: _clearSearch,
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  if (isSearching) ...[
                    // SEARCH RESULTS SECTION
                    _buildSectionHeader(
                      'SEARCH RESULTS (${searchResults.length})',
                      theme.colorScheme.primary,
                      glyph: DndGlyph.spell(
                        school: SpellSchool.divination,
                        level: 0,
                        size: 20,
                        isDarkMode: isDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (searchResults.isNotEmpty)
                      _buildToolGrid(
                        context,
                        children: searchResults
                            .map(
                                (tool) => _buildToolCardFromItem(context, tool))
                            .toList(),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.4)),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.search_off,
                                size: 48,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.4)),
                            const SizedBox(height: 12),
                            Text(
                              'No tools found matching "$query"',
                              style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Try searching for spells, monsters, or dice keywords.',
                              style: TextStyle(
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                  fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.colorScheme.primary,
                                foregroundColor: theme.colorScheme.onPrimary,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8)),
                              ),
                              onPressed: _clearSearch,
                              icon: const Icon(Icons.clear, size: 18),
                              label: const Text('Clear Search',
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ),
                  ] else ...[
                    // CATEGORY 1: GENERAL UTILITIES (CORE APP AT TOP)
                    _buildSectionHeader(
                      'CORE UTILITIES',
                      theme.colorScheme.primary,
                      glyph: DndGlyph.spell(
                        school: SpellSchool.divination,
                        level: 1,
                        glyphColor: theme.colorScheme.primary,
                        size: 20,
                        isDarkMode: isDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildToolGrid(
                      context,
                      children: _tools
                          .where((t) => t.category == 'Core Utilities')
                          .map((tool) => _buildToolCardFromItem(context, tool))
                          .toList(),
                    ),

                    const SizedBox(height: 28),

                    // CATEGORY 2: TOOLS FOR NERDS (COMBAT MATH, THEORYCRAFT & DPS)
                    _buildSectionHeader(
                      'TOOLS FOR NERDS',
                      isDark
                          ? const Color(0xFFC084FC)
                          : const Color(0xFF7E22CE),
                      glyph: DndGlyph.item(
                        category: ItemCategory.weapon,
                        rarity: ItemRarity.rare,
                        damageAccent: DamageAccent.force,
                        glyphColor: isDark
                            ? const Color(0xFFC084FC)
                            : const Color(0xFF7E22CE),
                        size: 20,
                        isDarkMode: isDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildToolGrid(
                      context,
                      children: _tools
                          .where((t) => t.category == 'Tools for Nerds')
                          .map((tool) => _buildToolCardFromItem(context, tool))
                          .toList(),
                    ),

                    const SizedBox(height: 28),

                    // CATEGORY 3: SPELL MINION COMPANIONS (ANIMATE OBJECTS & CONJURE SPELLS)
                    _buildSectionHeader(
                      'SPELL MINION COMPANIONS',
                      theme.colorScheme.secondary,
                      glyph: DndGlyph.spell(
                        school: SpellSchool.conjuration,
                        level: 3,
                        glyphColor: theme.colorScheme.secondary,
                        size: 20,
                        isDarkMode: isDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildToolGrid(
                      context,
                      children: _tools
                          .where((t) => t.category == 'Spell Minion Companions')
                          .map((tool) => _buildToolCardFromItem(context, tool))
                          .toList(),
                    ),

                    const SizedBox(height: 28),

                    // CATEGORY 4: MAGIC ITEMS & SUMMONING ARTIFACTS
                    _buildSectionHeader(
                      'MAGIC ITEM ROLLERS & MINIONS',
                      isDark ? Colors.amberAccent : const Color(0xFFB45309),
                      glyph: DndGlyph.item(
                        category: ItemCategory.wondrousItem,
                        rarity: ItemRarity.rare,
                        glyphColor: isDark
                            ? Colors.amberAccent
                            : const Color(0xFFB45309),
                        size: 20,
                        isDarkMode: isDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildToolGrid(
                      context,
                      children: _tools
                          .where((t) =>
                              t.category == 'Magic Item Rollers & Minions')
                          .map((tool) => _buildToolCardFromItem(context, tool))
                          .toList(),
                    ),

                    const SizedBox(height: 28),

                    // CATEGORY 5: ART & DESIGN TOOLS (SUBSECTION AT BOTTOM)
                    _buildSectionHeader(
                      'ART & DESIGN TOOLS',
                      isDark
                          ? const Color(0xFFC084FC)
                          : const Color(0xFF7E22CE),
                      glyph: DndGlyph.spell(
                        school: SpellSchool.divination,
                        level: 9,
                        glyphColor: isDark
                            ? const Color(0xFFC084FC)
                            : const Color(0xFF7E22CE),
                        size: 20,
                        isDarkMode: isDark,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildToolGrid(
                      context,
                      children: _tools
                          .where((t) => t.category == 'Art & Design Tools')
                          .map((tool) => _buildToolCardFromItem(context, tool))
                          .toList(),
                    ),
                  ],

                  const SizedBox(height: 40),

                  // FOOTER
                  Center(
                    child: Column(
                      children: [
                        Text(
                          'DangerouslyNerdy 5e Toolkit • 5E / SRD-Compatible Combat System',
                          style: TextStyle(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.5),
                            fontSize: 12,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          children: [
                            TextButton(
                              onPressed: () =>
                                  LegalDialogs.showPrivacyPolicy(context),
                              child: Text(
                                'Privacy Policy',
                                style: TextStyle(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.8),
                                  fontSize: 12,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  LegalDialogs.showTermsOfService(context),
                              child: Text(
                                'Terms of Service',
                                style: TextStyle(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.8),
                                  fontSize: 12,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  LegalDialogs.showAttribution(context),
                              child: Text(
                                'Legal & SRD 5.1 Attribution',
                                style: TextStyle(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.8),
                                  fontSize: 12,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SiteFooter(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color, {Widget? glyph}) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(left: 4.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (glyph != null) ...[
              glyph,
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolGrid(BuildContext context,
      {required List<Widget> children}) {
    final width = MediaQuery.of(context).size.width;
    final int crossAxisCount = width > 900 ? 3 : (width > 600 ? 2 : 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double itemWidth =
            (constraints.maxWidth - ((crossAxisCount - 1) * 16)) /
                crossAxisCount;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: children
              .map((c) => SizedBox(width: itemWidth, child: c))
              .toList(),
        );
      },
    );
  }

  Widget _buildToolCardFromItem(BuildContext context, LandingToolItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget? glyphWidget;

    const spellGlyphIdsByToolId = <String, String>{
      'animate_objects': 'spell_animate_objects',
      'conjure_animals': 'spell_conjure_animals',
      'animate_dead': 'spell_animate_dead',
      'create_undead': 'spell_create_undead',
      'conjure_elementals': 'spell_conjure_elemental',
      'conjure_elemental': 'spell_conjure_elemental',
      'conjure_minor_elementals': 'spell_conjure_minor_elementals',
      'giant_insect': 'spell_giant_insect',
    };

    final activeEdition =
        SettingsScope.maybeOf(context)?.settings.rulesEdition ??
            DmRulesEdition.v2024;
    final spellId = spellGlyphIdsByToolId[item.id];
    if (spellId != null) {
      final spell = SpellbookLibrary.getSpellById(spellId);
      if (spell != null) {
        glyphWidget = DndGlyph.spell(
          school: spell.getSchool(activeEdition),
          level: spell.level,
          glyphColor: item.accentColor,
          actionRings: spell.getGlyphActionRings(activeEdition),
          damageAccent: spell.getGlyphPrimaryDamageAccent(activeEdition),
          size: 42,
          isDarkMode: isDark,
        );
      }
    }

    // Check for Magic Item or Spell Summon presets
    if (glyphWidget == null) {
      final summonPreset =
          SrdSummonsLibrary.allPresets.cast<SummonPreset?>().firstWhere(
                (p) => p?.id == item.id,
                orElse: () => null,
              );
      if (summonPreset != null) {
        glyphWidget = summonPreset.buildGlyph(
          size: 42,
          isDarkMode: isDark,
          glyphColor: item.accentColor,
        );
      }
    }

    if (glyphWidget == null) {
      switch (item.id) {
        case 'dice_roller':
          glyphWidget = DndGlyph.genericUi(
            uiType: GenericUiGlyphType.d20,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
        case 'character_builder':
          glyphWidget = DndGlyph.classFeature(
            classType: DndClassType.fighter,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.hitDie, label: 'd10 Hit Die'),
              ActionTraitRing(
                  ringType: ActionRingType.resource, label: 'Second Wind'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'dpr_calculator':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.weapon,
            rarity: ItemRarity.veryRare,
            damageAccent: DamageAccent.force,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.recharge,
                  damageType: DamageAccent.force,
                  label: 'DPS & Graph'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'dm_dashboard':
          glyphWidget = DndGlyph.genericUi(
            uiType: GenericUiGlyphType.d20,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.legendary, label: 'Tactical DM HUD'),
              ActionTraitRing(
                  ringType: ActionRingType.resource,
                  label: 'Initiative & Notes'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'party_room':
        case 'party_room_vault':
          glyphWidget = DndGlyph.species(
            speciesType: SpeciesType.human,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.passive, label: 'Party Sync'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'homebrew_studio':
          glyphWidget = DndGlyph.genericUi(
            uiType: GenericUiGlyphType.d100,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
        case 'rules_compendium':
        case 'dm_screen':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.armor,
            rarity: ItemRarity.rare,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.legendary,
                  label: '2014 & 2024 Rules'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'srd_spellbook':
          glyphWidget = DndGlyph.spell(
            school: SpellSchool.evocation,
            level: 3,
            glyphColor: item.accentColor,
            damageAccent: DamageAccent.fire,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.recharge,
                  damageType: DamageAccent.fire,
                  label: 'Fireball & 2024 Diffs'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'monster_codex':
          glyphWidget = DndGlyph.monster(
            creatureType: CreatureType.dragon,
            crTier: 3,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.recharge,
                  damageType: DamageAccent.fire,
                  label: 'SRD Bestiary'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'monster_arena':
          glyphWidget = DndGlyph.monster(
            creatureType: CreatureType.monstrosity,
            crTier: 4,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.legendary,
                  damageType: DamageAccent.slashing,
                  label: 'Pit Fight Simulator'),
              ActionTraitRing(
                  ringType: ActionRingType.recharge,
                  label: 'Monte Carlo Win Odds'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'item_compendium':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.wondrousItem,
            rarity: ItemRarity.legendary,
            requiresAttunement: true,
            glyphColor: item.accentColor,
            damageAccent: DamageAccent.radiant,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.attunement,
                  label: 'Attunement & Crafting'),
              ActionTraitRing(
                  ringType: ActionRingType.recharge,
                  damageType: DamageAccent.radiant,
                  label: 'Reliquary'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'glyph_studio':
          glyphWidget = DndGlyph.spell(
            school: SpellSchool.divination,
            level: 9,
            glyphColor: item.accentColor,
            actionRings: const [
              ActionTraitRing(
                  ringType: ActionRingType.legendary,
                  label: 'Techno-Rune Studio'),
            ],
            size: 42,
            isDarkMode: isDark,
          );
        case 'gray_bag':
        case 'rust_bag':
        case 'tan_bag':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.wondrousItem,
            rarity: ItemRarity.uncommon,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
        case 'horn_of_valhalla_silver':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.wondrousItem,
            rarity: ItemRarity.rare,
            damageAccent: DamageAccent.slashing,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
        case 'horn_of_valhalla_brass':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.wondrousItem,
            rarity: ItemRarity.rare,
            damageAccent: DamageAccent.slashing,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
        case 'horn_of_valhalla_bronze':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.wondrousItem,
            rarity: ItemRarity.veryRare,
            damageAccent: DamageAccent.slashing,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
        case 'horn_of_valhalla_iron':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.wondrousItem,
            rarity: ItemRarity.legendary,
            damageAccent: DamageAccent.slashing,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
        case 'figurines_of_wondrous_power':
          glyphWidget = DndGlyph.item(
            category: ItemCategory.wondrousItem,
            rarity: ItemRarity.rare,
            glyphColor: item.accentColor,
            size: 42,
            isDarkMode: isDark,
          );
      }
    }

    return _buildToolCard(
      context,
      title: item.title,
      badgeText: item.badgeText,
      badgeColor: item.getLegibleBadge(isDark),
      icon: item.icon,
      accentColor: item.getLegibleAccent(isDark),
      description: item.description,
      glyphWidget: glyphWidget,
      onTap: () {
        HapticService.selectionTick(context);
        item.onLaunch(context);
      },
    );
  }

  Widget _buildToolCard(
    BuildContext context, {
    required String title,
    required String badgeText,
    required Color badgeColor,
    required IconData icon,
    required Color accentColor,
    required String description,
    Widget? glyphWidget,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);

    return PressableCard(
      onTap: onTap,
      semanticLabel: '$title, $badgeText. $description. Tap to launch tool.',
      excludeChildSemantics: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side:
            BorderSide(color: accentColor.withValues(alpha: 0.35), width: 1.5),
      ),
      padding: const EdgeInsets.all(18.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (glyphWidget != null)
                RepaintBoundary(child: glyphWidget)
              else
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: accentColor, size: 26),
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: badgeColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    badgeText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: badgeColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              fontSize: 13,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'Launch Tool',
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.arrow_forward_ios, color: accentColor, size: 14),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCampaignHubSection(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final registry = CampaignRegistryService();

    return ValueListenableBuilder<List<CampaignMembership>>(
      valueListenable: registry.membershipsNotifier,
      builder: (context, memberships, _) {
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF191D2B) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color:
                  colorScheme.primary.withValues(alpha: isDark ? 0.35 : 0.25),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_moon_outlined,
                      color: colorScheme.primary, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ACTIVE CAMPAIGNS & PARTY ROOMS',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        letterSpacing: 1.1,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Create New Campaign',
                        style: TextStyle(fontSize: 12)),
                    onPressed: () => CreateCampaignDialog.show(
                      context,
                      onCreated: (code) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => PartyRoomScreen(roomCode: code)),
                        );
                      },
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      minimumSize: Size.zero,
                    ),
                    icon: const Icon(Icons.login, size: 16),
                    label: const Text('Join Campaign',
                        style: TextStyle(fontSize: 12)),
                    onPressed: () => JoinCampaignDialog.show(
                      context,
                      onJoined: (code) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => PartyRoomScreen(roomCode: code)),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (memberships.isEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color:
                            colorScheme.outlineVariant.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.hub_outlined,
                          color: colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.5),
                          size: 28),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'No Active Campaigns Connected',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Create a campaign room to track party loot, coins, and dice rolls, or join with a room code from your DM.',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else
                SizedBox(
                  height: 110,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: memberships.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final m = memberships[index];
                      return _buildCampaignCard(context, m, isDark);
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCampaignCard(
      BuildContext context, CampaignMembership m, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    Color badgeColor = Colors.blue;
    String badgeText = 'Player';
    if (m.role == CampaignRole.host) {
      badgeColor = Colors.amber.shade700;
      badgeText = 'DM';
    } else if (m.role == CampaignRole.coDm) {
      badgeColor = Colors.orange;
      badgeText = 'Co-DM';
    }

    final isDm = m.isDmOrCoDm;

    return Card(
      elevation: 2,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.3)),
      ),
      color: isDark ? const Color(0xFF222738) : Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          HapticService.selectionTick(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PartyRoomScreen(roomCode: m.roomCode),
            ),
          );
        },
        onLongPress: () {
          HapticService.selectionTick(context);
          if (m.role == CampaignRole.player) {
            ClaimDmPasskeyDialog.show(
              context,
              initialRoomCode: m.roomCode,
              initialPlayerName: m.characterId,
            );
          } else if (m.hasHostKey) {
            ShareDmPasskeyDialog.show(context, m);
          }
        },
        child: Container(
          width: 250,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      m.roomCode,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: colorScheme.primary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 2),
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      icon: Icon(Icons.more_vert,
                          color: colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.8)),
                      constraints:
                          const BoxConstraints(minWidth: 220, maxWidth: 320),
                      tooltip: 'Campaign Options',
                      onSelected: (val) =>
                          _handleCampaignOption(context, m, val),
                      itemBuilder: (ctx) => [
                        const PopupMenuItem(
                          value: 'open',
                          child: Row(
                            children: [
                              Icon(Icons.meeting_room_outlined, size: 18),
                              SizedBox(width: 8),
                              Expanded(child: Text('Open Campaign Room')),
                            ],
                          ),
                        ),
                        if (isDm) ...[
                          const PopupMenuItem(
                            value: 'dmScreen',
                            child: Row(
                              children: [
                                Icon(Icons.dashboard_customize_outlined,
                                    size: 18, color: Colors.purpleAccent),
                                SizedBox(width: 8),
                                Expanded(child: Text('Open DM Screen')),
                              ],
                            ),
                          ),
                          if (m.hasHostKey)
                            const PopupMenuItem(
                              value: 'shareKey',
                              child: Row(
                                children: [
                                  Icon(Icons.key,
                                      size: 18, color: Colors.amber),
                                  SizedBox(width: 8),
                                  Expanded(child: Text('Share DM Passkey')),
                                ],
                              ),
                            ),
                          const PopupMenuDivider(),
                          if (!m.hasHostKey)
                            const PopupMenuItem(
                              value: 'removeLocal',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline,
                                      size: 18, color: Colors.orangeAccent),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Remove from this device',
                                      style:
                                          TextStyle(color: Colors.orangeAccent),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete_forever,
                                    size: 18, color: Colors.redAccent),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text('Delete Campaign',
                                      style: TextStyle(color: Colors.redAccent)),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          const PopupMenuItem(
                            value: 'claimKey',
                            child: Row(
                              children: [
                                Icon(Icons.vpn_key_outlined,
                                    size: 18, color: Colors.amber),
                                SizedBox(width: 8),
                                Expanded(
                                    child: Text('Claim DM / Enter Passkey')),
                              ],
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'leave',
                            child: Row(
                              children: [
                                Icon(Icons.exit_to_app,
                                    size: 18, color: Colors.orangeAccent),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text('Leave Campaign',
                                      style:
                                          TextStyle(color: Colors.orangeAccent)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              Text(
                m.campaignName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              Row(
                children: [
                  Icon(Icons.schedule,
                      size: 12, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _formatLastPlayed(m.lastPlayed),
                      style: TextStyle(
                          fontSize: 11, color: colorScheme.onSurfaceVariant),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Spacer(),
                  if (isDm) ...[
                    InkWell(
                      onTap: () {
                        HapticService.selectionTick(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DmDashboardScreen(
                                initialCampaignId: 'campaign_${m.roomCode}'),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color: Colors.amber.withValues(alpha: 0.4)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.dashboard_customize_outlined,
                                size: 12, color: Colors.amber),
                            SizedBox(width: 3),
                            Text(
                              'DM Screen',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  const Icon(Icons.arrow_forward_ios,
                      size: 12, color: Colors.grey),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handleCampaignOption(
      BuildContext context, CampaignMembership m, String option) async {
    HapticService.selectionTick(context);
    switch (option) {
      case 'open':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PartyRoomScreen(roomCode: m.roomCode),
          ),
        );
      case 'dmScreen':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                DmDashboardScreen(initialCampaignId: 'campaign_${m.roomCode}'),
          ),
        );
      case 'shareKey':
        ShareDmPasskeyDialog.show(context, m);
      case 'claimKey':
        ClaimDmPasskeyDialog.show(
          context,
          initialRoomCode: m.roomCode,
          initialPlayerName: m.characterId,
        );
      case 'leave':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.exit_to_app, color: Colors.orangeAccent),
                SizedBox(width: 8),
                Text('Leave Campaign'),
              ],
            ),
            content: Text(
              'Are you sure you want to leave "${m.campaignName}" (${m.roomCode})?\n\n'
              'Your active character status and local membership will be removed.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.orange.shade800),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Leave Campaign'),
              ),
            ],
          ),
        );
        if (confirmed == true && context.mounted) {
          try {
            await PartyRoomService().leaveCampaign(
              roomCode: m.roomCode,
              playerName: m.characterId ?? 'Player',
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Left campaign "${m.campaignName}"')),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text('Error leaving campaign: $e'),
                    backgroundColor: Colors.red),
              );
            }
          }
        }
      case 'removeLocal':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
                'Remove "${m.campaignName}" (${m.roomCode}) from this device?'),
            content: const Text(
              'This removes the campaign, its DM notes and party ledger from this device only. The online room and other devices are not changed. Without the DM passkey, this device cannot delete the online room.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade800),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Remove from this device'),
              ),
            ],
          ),
        );
        if (confirmed == true && context.mounted) {
          try {
            await PartyRoomService().removeCampaignFromThisDevice(
              roomCode: m.roomCode,
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text(
                        'Removed "${m.campaignName}" from this device')),
              );
            }
          } on MapFilesNotRemovedException catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                      "Removed. Map files on this device couldn't be deleted: ${e.cause}"),
                ),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text('Error removing campaign: $e'),
                    backgroundColor: Colors.red),
              );
            }
          }
        }
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.delete_forever, color: Colors.redAccent),
                SizedBox(width: 8),
                Text('Delete Campaign'),
              ],
            ),
            content: Text(
              'Are you sure you want to permanently delete "${m.campaignName}" (${m.roomCode})?\n\n'
              'This will delete the room, party loot, and all cloud records for all participants. This action cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade800),
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Delete Permanently'),
              ),
            ],
          ),
        );
        if (confirmed == true && context.mounted) {
          try {
            await PartyRoomService().deleteCampaign(
              roomCode: m.roomCode,
              hostKey: m.hostKey,
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text(
                        'Campaign "${m.campaignName}" permanently deleted')),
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
    }
  }

  String _formatLastPlayed(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
