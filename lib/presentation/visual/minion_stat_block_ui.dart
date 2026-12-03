import 'package:material_ui/material_ui.dart';

import '../../domain/models/srd_summons/minion_stat_block.dart';
import 'visual_ui.dart';

extension MonsterStatBlockVisualUiExtension on MonsterStatBlock {
  Color get accentColor => accentArgb.toColor();
}
