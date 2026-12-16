/// Slot of "Other" and "Uncategorised" in the 12-slot chart palette (index 10 = slot 11).
const otherSlot = 10;

// Lowest-unused order that keeps confusable pairs (2/4, 7/10, 3/8) apart (DESIGN_SPEC b4).
const _fallbackOrder = [0, 2, 5, 1, 4, 7, 3, 6, 8, 9];

/// Palette slot (0-11) per visible key, in rank order. A key takes the slot of its category's
/// `color_index` unless that slot is already used in this chart; then the first free slot of
/// [_fallbackOrder]. [otherKeys] always get [otherSlot]. Pure and deterministic.
Map<String, int> chartColors(
  List<String> keys,
  Map<String, int> colorIndex, {
  Set<String> otherKeys = const {},
}) {
  final out = <String, int>{};
  final used = <int>{};
  for (final k in keys) {
    if (otherKeys.contains(k)) {
      out[k] = otherSlot;
      continue;
    }
    var slot = (colorIndex[k] ?? otherSlot) % 12;
    if (slot == otherSlot || used.contains(slot)) {
      slot = _fallbackOrder.firstWhere(
        (s) => !used.contains(s),
        orElse: () => slot,
      );
    }
    used.add(slot);
    out[k] = slot;
  }
  return out;
}
