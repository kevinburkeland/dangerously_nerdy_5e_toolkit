import 'package:material_ui/material_ui.dart';

import '../../domain/models/magic_items/magic_item_data.dart';
import 'visual_ui.dart';

extension EquipmentItemVisualUiExtension on EquipmentItem {
  Color? get glyphColor => glyphArgb?.toColor();
  Color? get effectiveGlyphColor => effectiveGlyphArgb?.toColor();
}

extension CurrencyCoinTypeVisualUiExtension on CurrencyCoinType {
  Color get darkColor => darkArgb.toColor();
  Color get lightColor => lightArgb.toColor();
  Color getLegibleColor(bool isDarkMode) =>
      getLegibleArgb(isDarkMode).toColor();
}

Color getCurrencyColor(String priceText, bool isDarkMode) {
  return CurrencyCoinType.resolve(priceText).getLegibleColor(isDarkMode);
}

