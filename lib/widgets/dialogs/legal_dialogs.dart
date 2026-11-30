import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

class LegalDialogs {
  static void _show(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required Widget content,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveColor = isDark ? iconColor : theme.colorScheme.primary;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(icon, color: effectiveColor, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                    color: theme.colorScheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(child: content),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Close',
                style: TextStyle(
                    color: effectiveColor, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  static void showPrivacyPolicy(BuildContext context) => _show(
        context,
        icon: Icons.privacy_tip_outlined,
        iconColor: Colors.cyanAccent,
        title: 'Privacy Policy',
        content: const _PrivacyPolicyContent(),
      );

  static void showTermsOfService(BuildContext context) => _show(
        context,
        icon: Icons.gavel,
        iconColor: Colors.amber,
        title: 'Terms of Service',
        content: const _TermsOfServiceContent(),
      );

  static void showAttribution(BuildContext context) => _show(
        context,
        icon: Icons.menu_book,
        iconColor: Colors.purpleAccent,
        title: 'Legal & SRD 5.1 / 5.2.1 Attribution',
        content: const _AttributionContent(),
      );
}

class _PrivacyPolicyContent extends StatelessWidget {
  const _PrivacyPolicyContent();

  static const String _privacyPolicyUrl =
      'https://5e.dangerouslynerdy.com/legal/PRIVACY_POLICY.md';

  Future<void> _launchPrivacyPolicy() async {
    final uri = Uri.parse(_privacyPolicyUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headingColor = isDark ? Colors.cyanAccent : theme.colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Privacy Policy',
          style: TextStyle(
              color: headingColor, fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Text(
          'DangerouslyNerdy 5e Toolkit operates on a strict data minimization principle. '
          'We do not collect personal identifying information (PII), require account registration, or use tracking cookies.',
          style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              fontSize: 13,
              height: 1.4),
        ),
        const SizedBox(height: 12),
        Text(
          'Data Storage & Shared Rooms',
          style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.bold,
              fontSize: 14),
        ),
        const SizedBox(height: 4),
        Text(
          '• Local storage: your characters, campaigns and homebrew are saved in this browser on your device. Clearing this site\'s browser data deletes them.\n'
          '• Shared rooms: when you create or join a room, the room record, the loot list and the event log are kept in Google Cloud Firestore and are not deleted automatically today. Anyone with a room\'s code can read them, so share codes only with your group.\n'
          '• Security: data sent to and from the room database is encryp'
          'ted in transit.',
          style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              fontSize: 13,
              height: 1.4),
        ),
        const SizedBox(height: 8),
        Semantics(
          label: 'External Link: Read the full Privacy Policy',
          link: true,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
            ),
            onPressed: _launchPrivacyPolicy,
            child: Text(
              'Read the full Privacy Policy',
              style: TextStyle(
                color: headingColor,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Contact: kevin@burke.land',
          style: TextStyle(
              color: headingColor, fontSize: 12, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

class _TermsOfServiceContent extends StatelessWidget {
  const _TermsOfServiceContent();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headingColor = isDark ? Colors.amber : theme.colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Terms of Service & EULA',
          style: TextStyle(
              color: headingColor, fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        Text(
          '1. Permitted Use: Granted personal, non-commercial license for TTRPG sessions.\n'
          '2. AS-IS Disclaimer: Provided "AS-IS" without warranties of uninterrupted service or stream sync latency protection.\n'
          '3. Limitation of Liability: Developers are not liable for loss of local preset data or game session disruption.\n'
          '4. DMCA & Contact: Contact kevin@burke.land for intellectual property notices.',
          style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              fontSize: 13,
              height: 1.4),
        ),
      ],
    );
  }
}

class _AttributionContent extends StatelessWidget {
  const _AttributionContent();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final purpleHeader =
        isDark ? Colors.purpleAccent : theme.colorScheme.secondary;
    final cyanHeader = isDark ? Colors.cyanAccent : theme.colorScheme.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Compatibility & Legal Disclaimer',
          style: TextStyle(
              color: purpleHeader, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 6),
        Text(
          'DangerouslyNerdy 5e Toolkit is an independent software companion compatible with the 5th Edition (5e) tabletop roleplaying game rules. '
          'This application is not affiliated with, endorsed, sponsored, or specifically approved by Wizards of the Coast LLC.',
          style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              fontSize: 12,
              height: 1.4),
        ),
        const SizedBox(height: 14),
        Text(
          'Software License & Dual-Licensing Scope',
          style: TextStyle(
              color: purpleHeader, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 6),
        Text(
          '• Software Codebase: The application software, simulation engines, calculators, and user interface are open source licensed under the GNU Affero General Public License v3.0 (AGPL-3.0).\n\n'
          '• Tabletop Game Mechanics: Rules text, spell statistics, creature stat blocks, and mechanics derived from Wizards of the Coast SRD 5.1 & SRD 5.2.1 are licensed under the Creative Commons Attribution 4.0 International License (CC-BY-4.0).',
          style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              fontSize: 12,
              height: 1.4),
        ),
        const SizedBox(height: 14),
        Text(
          'System Reference Document 5.1 & 5.2.1 (SRD 5.1 & SRD 5.2.1) Attribution',
          style: TextStyle(
              color: cyanHeader, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 6),
        Text(
          'This work includes material taken from the System Reference Document 5.1 ("SRD 5.1") by Wizards of the Coast LLC and available at https://dnd.wizards.com/resources/systems-reference-document. The SRD 5.1 is licensed under the Creative Commons Attribution 4.0 International License available at https://creativecommons.org/licenses/by/4.0/legalcode.\n\n'
          'This work includes material taken from the System Reference Document 5.2.1 ("SRD 5.2.1") by Wizards of the Coast LLC and available at https://www.dndbeyond.com/srd. The SRD 5.2.1 is licensed under the Creative Commons Attribution 4.0 International License available at https://creativecommons.org/licenses/by/4.0/legalcode.',
          style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              fontSize: 12,
              height: 1.4),
        ),
      ],
    );
  }
}
