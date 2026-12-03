import 'package:material_ui/material_ui.dart';

import '../../domain/models/tables/rollable_table.dart';
import 'visual_ui.dart';

extension TableCategoryVisualUiExtension on TableCategory {
  IconData get icon => iconKey.iconData;
  Color get accentColor => accentArgb.toColor();
}

