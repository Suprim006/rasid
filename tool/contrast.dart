// ignore_for_file: avoid_print
import 'dart:math';

double _lin(int c) {
  final s = c / 255.0;
  return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4).toDouble();
}

double lum(String hex) {
  final v = int.parse(hex.replaceAll('#', ''), radix: 16);
  return 0.2126 * _lin((v >> 16) & 255) +
      0.7152 * _lin((v >> 8) & 255) +
      0.0722 * _lin(v & 255);
}

double ratio(String a, String b) {
  final la = lum(a), lb = lum(b);
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  final pairs = <List<String>>[
    // LIGHT: fg, bg, label, min
    ['#16201C', '#F6F4EE', 'L ink on page', '4.5'],
    ['#16201C', '#FFFFFF', 'L ink on card', '4.5'],
    ['#56625C', '#F6F4EE', 'L muted on page', '4.5'],
    ['#56625C', '#FFFFFF', 'L muted on card', '4.5'],
    ['#56625C', '#EEEBE3', 'L muted on sunken', '4.5'],
    ['#0B5F52', '#F6F4EE', 'L primary on page', '4.5'],
    ['#0B5F52', '#FFFFFF', 'L primary on card', '4.5'],
    ['#FFFFFF', '#0B5F52', 'L white on primary (hero)', '4.5'],
    ['#CFEDE4', '#0B5F52', 'L hero secondary text on primary', '4.5'],
    ['#0B5F52', '#D3EEE6', 'L onPrimaryContainer on primaryContainer', '4.5'],
    ['#12744A', '#FFFFFF', 'L income on card', '4.5'],
    ['#B3261E', '#FFFFFF', 'L danger on card', '4.5'],
    ['#8A5A00', '#FFFFFF', 'L warning text on card', '4.5'],
    ['#8A5A00', '#FDF1D8', 'L warning text on warning container', '4.5'],
    ['#1F5FA8', '#FFFFFF', 'L info on card', '4.5'],
    ['#16201C', '#F2B84B', 'L ink on marigold', '4.5'],
    ['#C9C4B8', '#FFFFFF', 'L outline on card (non-text, decorative)', '1.0'],
    ['#8C948F', '#FFFFFF', 'L outlineStrong (input borders) on card', '3.0'],
    // DARK
    ['#E6ECE8', '#0F1412', 'D ink on page', '4.5'],
    ['#E6ECE8', '#1A201D', 'D ink on card', '4.5'],
    ['#9DAAA3', '#0F1412', 'D muted on page', '4.5'],
    ['#9DAAA3', '#1A201D', 'D muted on card', '4.5'],
    ['#9DAAA3', '#242B28', 'D muted on raised', '4.5'],
    ['#5FD1B8', '#0F1412', 'D primary on page', '4.5'],
    ['#5FD1B8', '#1A201D', 'D primary on card', '4.5'],
    ['#E6F7F2', '#0E4A41', 'D hero text on hero (primaryContainer)', '4.5'],
    ['#9FE3D2', '#0E4A41', 'D hero secondary on hero', '4.5'],
    ['#00382F', '#5FD1B8', 'D onPrimary on primary (filled button)', '4.5'],
    ['#5FD08F', '#1A201D', 'D income on card', '4.5'],
    ['#FF8A80', '#1A201D', 'D danger on card', '4.5'],
    ['#F2B84B', '#1A201D', 'D warning on card', '4.5'],
    ['#7DB1F2', '#1A201D', 'D info on card', '4.5'],
    ['#6B7671', '#1A201D', 'D outlineStrong on card', '3.0'],
  ];
  final chartL = [
    '#1F5FA8',
    '#D2561A',
    '#0E8A66',
    '#9C7400',
    '#B8407F',
    '#5A57C9',
    '#7A5A3C',
    '#00859B',
    '#6C8F1F',
    '#8F2D2D',
    '#5E6B78',
    '#2B2F36',
  ];
  final chartD = [
    '#7DB1F2',
    '#F28B5A',
    '#4FD1A5',
    '#E3B341',
    '#F08BBE',
    '#A5A3FF',
    '#C9A27E',
    '#4DD0E1',
    '#B9CC4A',
    '#F27C86',
    '#A9B6C3',
    '#D7DCE0',
  ];
  var fails = 0;
  for (final p in pairs) {
    final r = ratio(p[0], p[1]);
    final ok = r >= double.parse(p[3]);
    if (!ok) fails++;
    print(
      '${ok ? 'PASS' : 'FAIL'} ${r.toStringAsFixed(2).padLeft(5)}:1 (min ${p[3]})  ${p[2]}  ${p[0]} on ${p[1]}',
    );
  }
  for (var i = 0; i < 12; i++) {
    final rl = ratio(chartL[i], '#FFFFFF'), rd = ratio(chartD[i], '#1A201D');
    final ok = rl >= 3 && rd >= 3;
    if (!ok) fails++;
    print(
      '${ok ? 'PASS' : 'FAIL'} chart ${i + 1}: light ${chartL[i]} ${rl.toStringAsFixed(2)}:1 on #FFFFFF | dark ${chartD[i]} ${rd.toStringAsFixed(2)}:1 on #1A201D',
    );
  }
  print('fails=$fails');
}
