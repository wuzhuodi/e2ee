import 'dart:typed_data';

import 'package:e2ee_app/account_storage.dart';
import 'package:e2ee_app/pages/welcome_wizard.dart';
import 'package:e2ee_app/update_checker.dart';
import 'package:e2ee_app/vault.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libsignal/libsignal.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemKvStore implements VaultKvStore {
  final Map<String, String> data = {};

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

class _FakeBio implements BiometricAdapter {
  bool available = true;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<Map<String, dynamic>> wrapDek({
    required String alias,
    required Uint8List dek,
    required String reason,
  }) async {
    return {'wrapped': true};
  }

  @override
  Future<Uint8List> unwrapDek({
    required String alias,
    required Map<String, dynamic> wrappedMeta,
    required String reason,
  }) async {
    return Uint8List(32);
  }

  @override
  Future<void> deleteKey(String alias) async {}
}

void main() {
  const fastKdf = KdfParams(memoryKib: 1024, iterations: 1, parallelism: 1);

  setUpAll(() async {
    await LibSignal.init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
      'onboarding completion is isolated per (server, username) and resets on wipeVault',
      () async {
    final store = _MemKvStore();
    final vm = VaultManager(
      store: store,
      biometrics: _FakeBio(),
      defaultKdfParams: fastKdf,
    );

    final wuServerA = accountStorageId('https://a.example.com', 'wu');
    final wuServerB = accountStorageId('https://b.example.com', 'wu');
    final shaoServerA = accountStorageId('https://a.example.com', 'shao');

    expect(await vm.isOnboardingCompleted(wuServerA), isFalse);
    expect(await vm.isOnboardingCompleted(wuServerB), isFalse);
    expect(await vm.isOnboardingCompleted(shaoServerA), isFalse);

    await vm.markOnboardingCompleted(wuServerA);
    expect(await vm.isOnboardingCompleted(wuServerA), isTrue);
    // 同名不同服务器、同服务器不同用户仍需走首次登录欢迎向导
    expect(await vm.isOnboardingCompleted(wuServerB), isFalse);
    expect(await vm.isOnboardingCompleted(shaoServerA), isFalse);

    // 清除本地数据后重新登录也需再次引导
    await vm.wipeVault(wuServerA);
    expect(await vm.isOnboardingCompleted(wuServerA), isFalse);
  });

  testWidgets(
      'WelcomeSetupWizard completes 3-step setup and persists vault, PIN, and preferences',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = _MemKvStore();
    final vm = VaultManager(
      store: store,
      biometrics: _FakeBio(),
      defaultKdfParams: fastKdf,
    );
    final sid = accountStorageId('https://chat.example.com', 'wu');
    VaultSession? completedSession;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.teal,
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: WelcomeSetupWizard(
              username: 'wu',
              serverBase: 'https://chat.example.com',
              storageId: sid,
              needsVaultCreation: true,
              isLegacyMigration: false,
              bioAvailable: true,
              hasExistingPin: false,
              hasExistingBiometric: false,
              initialPrefs: const VaultPrefs(),
              vaultManager: vm,
              debugShowWindowsCloseOption: true,
              onCompleted: (s) async {
                completedSession = s;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 第 1 步：展示欢迎语与当前登录账号，校验本地主密码
    expect(find.text('欢迎使用 E2EE App'), findsOneWidget);
    expect(
      find.text('已登录账号：wu（https://chat.example.com）'),
      findsOneWidget,
    );

    final step1Fields = find.byType(TextField);
    expect(step1Fields, findsNWidgets(2));
    await tester.enterText(step1Fields.at(0), 'StrongMaster123!');
    await tester.enterText(step1Fields.at(1), 'StrongMaster123!');
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    // 第 2 步：选择 PIN 码快捷解锁并开启热启动免验证（15 分钟）
    expect(find.text('日常解锁方式'), findsOneWidget);
    await tester.tap(find.text('PIN 码快捷解锁'));
    await tester.pumpAndSettle();

    final pinFields = find.byType(TextField);
    expect(pinFields, findsNWidgets(2));
    await tester.enterText(pinFields.at(0), '654321');
    await tester.enterText(pinFields.at(1), '654321');

    await tester.tap(find.text('热启动免验证'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 分钟'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();

    // 第 3 步：检查 Windows 关闭窗口提示并开启自动检查更新
    expect(find.text('关闭窗口时（Windows）'), findsOneWidget);
    await tester.tap(find.text('直接退出应用'));
    await tester.pumpAndSettle();
    expect(find.textContaining('退出期间无法收到任何新消息通知'), findsOneWidget);

    await tester.tap(find.text('每次启动应用自动检查更新'));
    await tester.pumpAndSettle();

    // 提交并在真实异步线程中执行 Argon2id 派生
    await tester.runAsync(() async {
      await tester.tap(find.text('完成设置并进入聊天'));
      await tester.pump();
      // 等待后台 Isolate Argon2id 完成
      for (var i = 0; i < 60 && completedSession == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(completedSession, isNotNull);
    completedSession?.lock();

    // 校验保险库、PIN 快捷槽、VaultPrefs、自动检查更新与首次完成标记全部落盘
    expect(await vm.hasVault(sid), isTrue);
    expect(await vm.hasPinUnlock(sid), isTrue);
    expect(await vm.isOnboardingCompleted(sid), isTrue);
    expect(await UpdateChecker.readAutoCheckEnabled(), isTrue);

    final savedPrefs = await vm.loadPrefs(sid);
    expect(savedPrefs.unlockMethod, UnlockMethod.pin);
    expect(savedPrefs.skipUnlockOnWarmStart, isTrue);
    expect(savedPrefs.autoLockSeconds, 900);
    expect(savedPrefs.notificationsEnabled, isTrue);

    final pinUnlocked = await tester.runAsync(
      () => vm.unlockWithPin(sid, '654321'),
    );
    expect(pinUnlocked, isNotNull);
    pinUnlocked?.lock();
  });
}
