import 'package:meta/meta.dart';
import 'package:vtt_engine_core/crdt/crdt_or_set.dart';
import 'crdt_lww_register_dto.dart';
import 'hybrid_logical_clock_dto.dart';

/// Data Transfer Object for [CrdtOrSet] serialization.
///
/// Deserialization uses the strict [CrdtOrSet.fromMap] decoder in
/// `vtt_engine_core` so corrupted items or tombstones are rejected rather than
/// silently dropped.
@immutable
class CrdtOrSetDto {
  static Map<String, dynamic> toMap<T>(
    CrdtOrSet<T> orSet,
    dynamic Function(T) valueEncoder,
  ) {
    final itemsMap = <String, dynamic>{};
    orSet.items.forEach((key, reg) {
      itemsMap[key] = CrdtLwwRegisterDto.toMap(reg, valueEncoder);
    });

    final tombstonesMap = <String, dynamic>{};
    orSet.tombstones.forEach((key, ts) {
      tombstonesMap[key] = HybridLogicalClockDto.toMap(ts);
    });

    return {
      'items': itemsMap,
      'tombstones': tombstonesMap,
    };
  }
}
