import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rasid/platform/share_intake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('rasid/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('initialImages returns the paths the native side copied', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getInitialShared');
      return ['/cache/share/1.jpg', '/cache/share/2.png'];
    });
    expect(await ShareIntake(channel).initialImages(), [
      '/cache/share/1.jpg',
      '/cache/share/2.png',
    ]);
  });

  test('reportUsed and launchAction call the native side', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return call.method == 'getLaunchAction' ? 'add' : null;
    });
    final intake = ShareIntake(channel);
    expect(await intake.launchAction(), 'add');
    await intake.reportUsed();
    expect(calls, ['getLaunchAction', 'reportUsed']);
  });

  test(
    'reportUsed never throws when the native side is missing or fails',
    () async {
      await ShareIntake(channel)
          .reportUsed(); // no handler: MissingPluginException
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'x'),
      );
      await ShareIntake(channel).reportUsed();
    },
  );

  test(
    'openAdd from the native side is delivered on the openAdd stream',
    () async {
      final intake = ShareIntake(channel);
      var n = 0;
      final sub = intake.openAdd.listen((_) => n++);
      await messenger.handlePlatformMessage(
        'rasid/share',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('openAdd'),
        ),
        (_) {},
      );
      await sub.cancel();
      expect(n, 1);
    },
  );

  test('nothing shared at start is an empty list', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await ShareIntake(channel).initialImages(), isEmpty);
  });

  test(
    'a share that arrives while the app is open is delivered on the stream',
    () async {
      final intake = ShareIntake(channel);
      final got = <List<String>>[];
      final sub = intake.stream.listen(got.add);
      await messenger.handlePlatformMessage(
        'rasid/share',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('shared', ['/cache/share/3.jpg']),
        ),
        (_) {},
      );
      await sub.cancel();
      expect(got, [
        ['/cache/share/3.jpg'],
      ]);
    },
  );
}
