import 'package:e2ee_app/chat_client.dart';
import 'package:e2ee_app/notifications.dart';
import 'package:e2ee_app/pages/chat_page.dart';
import 'package:e2ee_app/pages/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HomePage uses two-column layout on wide window (>= 840px)',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = ChatClient('https://chat.example.com', 'alice');
    client.addContact('bob');
    client.addContact('charlie');
    addTearDown(client.dispose);

    await tester.pumpWidget(MaterialApp(home: HomePage(client: client)));
    await tester.pump();

    // 宽屏显示双列与空态占位
    expect(find.byType(VerticalDivider), findsOneWidget);
    expect(find.text('选择会话或发起聊天'), findsOneWidget);
    expect(find.text('https://chat.example.com'), findsOneWidget);
    expect(find.byType(ChatPage), findsNothing);

    // 搜索框实时过滤
    await tester.enterText(find.byType(TextField), 'bob');
    await tester.pump();
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('bob')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('charlie'),
      ),
      findsNothing,
    );

    // 清空搜索恢复全部联系人
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pump();
    expect(
      find.descendant(of: find.byType(ListTile), matching: find.text('bob')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('charlie'),
      ),
      findsOneWidget,
    );

    // 点击会话在右侧内联展开 ChatPage，并显示关闭会话按钮
    await tester.tap(
      find.descendant(of: find.byType(ListTile), matching: find.text('bob')),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(ChatPage), findsOneWidget);
    expect(find.text('选择会话或发起聊天'), findsNothing);
    expect(find.byTooltip('关闭会话'), findsOneWidget);

    // 关闭右侧会话恢复空态占位
    await tester.tap(find.byTooltip('关闭会话'));
    await tester.pump();

    expect(find.byType(ChatPage), findsNothing);
    expect(find.text('选择会话或发起聊天'), findsOneWidget);
  });

  testWidgets('HomePage falls back to single-column navigation on narrow window',
      (tester) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = ChatClient('https://chat.example.com', 'alice');
    client.addContact('bob');
    addTearDown(client.dispose);

    await tester.pumpWidget(MaterialApp(home: HomePage(client: client)));
    await tester.pump();

    // 窄屏单列，不展示双列分割线与占位文案
    expect(find.byType(VerticalDivider), findsNothing);
    expect(find.text('选择会话或发起聊天'), findsNothing);

    // 点击会话后 push 独立页面，无双列关闭按钮
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatPage), findsOneWidget);
    expect(find.byTooltip('关闭会话'), findsNothing);
    expect(NotificationService.instance.activeConversationId, 'bob');

    // 拉宽窗口（>= 840px）后，应自动退回宽屏两列布局并保持 bob 会话打开
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();

    expect(find.byType(VerticalDivider), findsOneWidget);
    expect(find.byType(ChatPage), findsOneWidget);
    expect(find.byTooltip('关闭会话'), findsOneWidget);
    expect(find.text('选择会话或发起聊天'), findsNothing);
    expect(NotificationService.instance.activeConversationId, 'bob');

    // 关闭会话后恢复空态并清理 activeConversationId
    await tester.tap(find.byTooltip('关闭会话'));
    await tester.pump();
    expect(find.byType(ChatPage), findsNothing);
    expect(find.text('选择会话或发起聊天'), findsOneWidget);
    expect(NotificationService.instance.activeConversationId, isNull);
  });

  testWidgets(
      'Returning from narrow chat before widening keeps right pane empty',
      (tester) async {
    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final client = ChatClient('https://chat.example.com', 'alice');
    client.addContact('bob');
    addTearDown(client.dispose);

    await tester.pumpWidget(MaterialApp(home: HomePage(client: client)));
    await tester.pump();

    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsOneWidget);

    // 手动返回会话列表
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ChatPage), findsNothing);

    // 再拉宽窗口时，不应重新打开已退出的会话
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();

    expect(find.byType(VerticalDivider), findsOneWidget);
    expect(find.byType(ChatPage), findsNothing);
    expect(find.text('选择会话或发起聊天'), findsOneWidget);
  });
}
