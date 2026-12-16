import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/app.dart';
import 'package:rasid/domain/enums.dart';
import 'package:rasid/services/import_service.dart';

import '../support/harness.dart';
import '../support/ui_rig.dart';

void main() {
  testWidgets(
    'opens on the report, counts the bills to check on the Check tab, and has Bills, Add and Settings',
    (tester) async {
      final rig = await UiRig.create(tester);
      await rig.addBills(tester, [
        fixture('wallet_payment/w14_someone_elses_payment'),
      ]);
      await tester.pumpWidget(RasidApp(services: rig.services));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Report'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('1 bill to check · Rs 1,500 not counted yet'),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('1')),
        findsOneWidget,
      );

      await tester.tap(find.text('Bills'));
      await settle(tester);
      expect(find.text('Search a shop, person or amount'), findsOneWidget);

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(
        find.text('Add a bill'),
        findsWidgets,
        reason: 'the large and the collapsed app-bar title',
      );

      await tester.tap(find.text('Check'));
      await settle(tester);
      expect(find.text('Check bills'), findsWidgets);
      expect(find.text('Rs 1,500'), findsWidgets);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Save a backup'), findsOneWidget);
    },
  );

  testWidgets(
    'a share that arrives on another tab brings the import progress forward',
    (tester) async {
      final gate = Completer<void>();
      final rig = await UiRig.create(
        tester,
        importRun: (paths, source) async* {
          yield Queued(paths.length);
          await gate.future;
          yield const Done(1, Status.needsReview);
        },
      );
      await tester.pumpWidget(RasidApp(services: rig.services));
      await settle(tester);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Add a bill'), findsNothing);

      rig.services.importer.enqueue(['shared.jpg'], ImageSource.share);
      await tester.pump();
      await tester.pump();
      expect(find.text('Reading bill 1 of 1'), findsOneWidget);

      gate.complete();
      await settle(tester);
      expect(find.text('1 bill added.'), findsOneWidget);
      expect(find.text('Check it'), findsOneWidget);
    },
  );
}
