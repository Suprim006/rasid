// Screenshots of every redesigned screen without a device: the real widgets over a seeded
// in-memory database, the bundled fonts, 2x, written to docs/screens/redesign/r3/.
//
//   flutter test tool/screens_shots_test.dart --dart-define=ROUND=r1
//
// Not part of the test suite (it lives in tool/).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/domain/dates.dart';
import 'package:rasid/ui/add/add_screen.dart';
import 'package:rasid/ui/app_scope.dart';
import 'package:rasid/app.dart' show AppHome;
import 'package:rasid/ui/bills/bills_screen.dart';
import 'package:rasid/ui/bills/category_screen.dart';
import 'package:rasid/ui/bills/counterparty_screen.dart';
import 'package:rasid/ui/review/review_card.dart';
import 'package:rasid/ui/review/review_screen.dart';
import 'package:rasid/ui/settings/privacy_screen.dart';
import 'package:rasid/ui/settings/settings_screen.dart';
import 'package:rasid/ui/share/share_tutorial.dart';
import 'package:rasid/ui/theme.dart';

import '../test/support/harness.dart';
import '../test/support/seed.dart';
import '../test/support/ui_rig.dart';

const _round = String.fromEnvironment('ROUND', defaultValue: 'r1');
const _out = 'docs/screens/redesign/r3';

Future<void> _loadFonts() async {
  for (final (family, file) in [
    ('Manrope', 'assets/fonts/Manrope.ttf'),
    ('NotoSansDevanagari', 'assets/fonts/NotoSansDevanagari.ttf'),
  ]) {
    final bytes = await File(file).readAsBytes();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync()))))
      .load();
}

/// A receipt-looking picture, so a bill with a photo shows something photo-shaped.
Future<Uint8List> _photo() async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(
    const Rect.fromLTWH(0, 0, 360, 520),
    Paint()..color = const Color(0xFFE9E5DA),
  );
  c.drawRect(
    const Rect.fromLTWH(40, 20, 280, 480),
    Paint()..color = Colors.white,
  );
  final ink = Paint()..color = const Color(0xFF444444);
  for (var i = 0; i < 18; i++) {
    c.drawRect(
      Rect.fromLTWH(60, 50.0 + i * 24, i % 3 == 0 ? 200 : 140, 6),
      ink,
    );
  }
  final image = await rec.endRecording().toImage(360, 520);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
      .asUint8List();
}

final _notMine = fixture('wallet_payment/w14_someone_elses_payment');
final _counts = fixture('retail_receipt/r10_no_total_keyword');
final _shop = fixture('wallet_payment/w01_esewa_fonepay_merchant');
final _shopAgain = fixture('wallet_payment/w16_same_shop_five_minutes_later');

class _Case {
  _Case(
    this.name,
    this.screen, {
    this.width = 411,
    this.height = 900,
    this.scale = 1.0,
    this.onboarded = true,
    this.empty = false,
    this.act,
    this.lock = false,
  });

  final String name;
  final Widget Function(UiRig rig) screen;
  final double width, height, scale;
  final bool onboarded, empty, lock;

  /// Taps and waits after the first settle.
  final Future<void> Function(WidgetTester t, UiRig rig)? act;
}

Future<void> _shot(WidgetTester tester, _Case c, Brightness mode) async {
  final rig = await UiRig.create(tester, onboarded: c.onboarded);
  tester.view.physicalSize = Size(c.width * 2, c.height * 2);
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = c.scale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  if (!c.empty) {
    await tester.runAsync(() => seedBills(rig.h.store, richYear()));
    await rig.addBills(tester, [_notMine, _counts, _shop, _shopAgain]);
    final png = (await tester.runAsync(_photo))!;
    for (final f in rig.h.importer.imagesDir.listSync().whereType<File>()) {
      f.writeAsBytesSync(png);
    }
  }
  await tester.runAsync(rig.report.load);
  if (c.lock) {
    await tester.runAsync(() async {
      await rig.h.store.atomic(
        (r) async => r.settings.save(
          (await r.settings.get()).copyWith(lockEnabled: true),
        ),
      );
      await rig.settings.load();
    });
    rig.lock.passes = false;
  }
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        services: rig.services,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: rasidTheme(mode),
          home: c.lock ? const AppHome() : c.screen(rig),
        ),
      ),
    ),
  );
  await settle(tester);
  await c.act?.call(tester, rig);
  await tester.pump(const Duration(seconds: 2));
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final tag = mode == Brightness.dark ? 'dark' : 'light';
    File('$_out/${c.name}_${tag}_$_round.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.tap(find.text(text).first);
  await settle(t);
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  setUpAll(_loadFonts);
  Directory(_out).createSync(recursive: true);

  final cases = <_Case>[
    _Case('bills', (_) => BillsScreen(onAdd: () {}), height: 1500),
    _Case(
      'bills_360_scale13',
      (_) => BillsScreen(onAdd: () {}),
      width: 360,
      height: 1400,
      scale: 1.3,
    ),
    _Case('bills_empty', (_) => BillsScreen(onAdd: () {}), empty: true),
    _Case(
      'bills_filtered_empty',
      (_) => BillsScreen(onAdd: () {}),
      act: (t, r) async {
        await t.enterText(find.byType(TextField), 'zzzz');
        await settle(t);
      },
    ),
    _Case('bills_loading', (_) => BillsScreen(onAdd: () {}), act: null),
    _Case(
      'bill_detail',
      (rig) => ReviewCard(
        txnId: rig.review.queue
            .firstWhere((i) => i.txn.duplicateOf == null)
            .txn
            .id,
      ),
      height: 1300,
    ),
    _Case(
      'bill_duplicate',
      (rig) => ReviewCard(
        txnId: rig.review.queue
            .firstWhere((i) => i.txn.duplicateOf != null)
            .txn
            .id,
      ),
      height: 1300,
    ),
    _Case(
      'bill_detail_360_scale13',
      (rig) => ReviewCard(
        txnId: rig.review.queue
            .firstWhere((i) => i.txn.duplicateOf == null)
            .txn
            .id,
      ),
      width: 360,
      height: 2300,
      scale: 1.3,
    ),
    _Case('bill_counted', (_) => const ReviewCard(txnId: 3), height: 1200),
    _Case('check', (_) => ReviewScreen(onOpenProfile: () {}), height: 900),
    _Case(
      'check_360_scale13',
      (_) => ReviewScreen(onOpenProfile: () {}),
      width: 360,
      height: 1500,
      scale: 1.3,
    ),
    _Case(
      'check_empty',
      (_) => ReviewScreen(onOpenProfile: () {}),
      empty: true,
    ),
    _Case('add', (_) => AddScreen(onCheck: () {}), height: 900),
    _Case(
      'add_360_scale13',
      (_) => AddScreen(onCheck: () {}),
      width: 360,
      height: 1300,
      scale: 1.3,
    ),
    _Case(
      'onboarding_1',
      (_) => const AppHome(),
      onboarded: false,
      empty: true,
    ),
    _Case(
      'onboarding_2',
      (_) => const AppHome(),
      onboarded: false,
      empty: true,
      act: (t, r) => _tap(t, 'Next'),
    ),
    _Case(
      'onboarding_3',
      (_) => const AppHome(),
      onboarded: false,
      empty: true,
      act: (t, r) async {
        await _tap(t, 'Next');
        await _tap(t, 'Next');
      },
    ),
    _Case(
      'onboarding_2_360_scale13',
      (_) => const AppHome(),
      width: 360,
      height: 740,
      scale: 1.3,
      onboarded: false,
      empty: true,
      act: (t, r) => _tap(t, 'Next'),
    ),
    _Case('share_tutorial', (_) => const ShareTutorialScreen(), height: 900),
    _Case('settings', (_) => const SettingsScreen(), height: 1900),
    _Case(
      'settings_360_scale13',
      (_) => const SettingsScreen(),
      width: 360,
      height: 2600,
      scale: 1.3,
    ),
    _Case('privacy', (_) => const PrivacyScreen(), height: 1100),
    _Case(
      'lock',
      (_) => const SizedBox(),
      lock: true,
      empty: true,
      height: 860,
    ),
    _Case('shop', (_) => const CounterpartyScreen(id: 1), height: 1900),
    _Case(
      'shop_360_scale13',
      (_) => const CounterpartyScreen(id: 1),
      width: 360,
      height: 2700,
      scale: 1.3,
    ),
    _Case('shops', (_) => const CounterpartyListScreen(), height: 900),
    _Case(
      'category',
      (rig) => CategoryScreen(
        category: rig.report.categories['groceries']!,
        period: Period.containing(PeriodKind.month, '2026-12-13'),
      ),
      height: 1700,
    ),
    _Case('shell', (_) => const AppHome(), height: 900),
  ];

  for (final c in cases) {
    testWidgets('${c.name} light', (t) => _shot(t, c, Brightness.light));
  }
  for (final name in const [
    'bills',
    'bill_detail',
    'check',
    'add',
    'onboarding_1',
    'onboarding_3',
    'share_tutorial',
    'settings',
    'privacy',
    'lock',
    'shop',
    'category',
    'check_empty',
    'bills_empty',
    'shell',
  ]) {
    testWidgets(
      '$name dark',
      (t) => _shot(t, cases.firstWhere((c) => c.name == name), Brightness.dark),
    );
  }
}
