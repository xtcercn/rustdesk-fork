import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/main.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _Binding extends Fake implements RustdeskImpl {
  @override
  bool isIncomingOnly({dynamic hint}) => false;

  @override
  bool isOutgoingOnly({dynamic hint}) => false;

  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name;

  @override
  int getDoubleClickTime({dynamic hint}) => 500;
}

DesktopTabController _controllerWithTabs(List<String> keys) {
  final controller = DesktopTabController(tabType: DesktopTabType.remoteScreen);
  for (final key in keys) {
    controller.state.value.tabs.add(TabInfo(
        key: key,
        label: key,
        closable: true,
        page: SizedBox(key: ValueKey(key))));
  }
  controller.state.value.scrollController.itemCount =
      controller.state.value.tabs.length;
  return controller;
}

void main() {
  setUp(() {
    platformFFI.setBindingForTesting(_Binding());
  });

  test('reorder keeps the selected session and updates tab order', () {
    final controller = _controllerWithTabs(['A', 'B', 'C']);
    controller.state.value.selected = 1;

    controller.reorder(0, 3);

    expect(controller.state.value.tabs.map((tab) => tab.key).toList(),
        ['B', 'C', 'A']);
    expect(controller.state.value.selected, 0);
    expect(controller.state.value.selectedTabInfo.key, 'B');
  });

  test('close after reorder removes the tab at the new index', () {
    final controller = _controllerWithTabs(['A', 'B', 'C']);
    controller.state.value.selected = 1;
    controller.onRemoved = (_, __) {};

    controller.reorder(2, 0);
    expect(controller.state.value.tabs.map((tab) => tab.key).toList(),
        ['C', 'A', 'B']);

    controller.remove(0);

    expect(
        controller.state.value.tabs.map((tab) => tab.key).toList(), ['A', 'B']);
    expect(controller.state.value.selectedTabInfo.key, 'B');
  });

  testWidgets('dragging a tab reorders it and click still selects',
      (tester) async {
    const multiWindow = MethodChannel('mixin.one/flutter_multi_window');
    const window = MethodChannel('org.rustdesk.rustdesk/window');
    const windowManager = MethodChannel('window_manager');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(multiWindow, (_) async => null);
    messenger.setMockMethodCallHandler(window, (call) async {
      if (call.method.startsWith('is')) return false;
      return null;
    });
    messenger.setMockMethodCallHandler(windowManager, (call) async {
      if (call.method.startsWith('is')) return false;
      return null;
    });
    kWindowId = 1;
    addTearDown(() {
      messenger.setMockMethodCallHandler(multiWindow, null);
      messenger.setMockMethodCallHandler(window, null);
      messenger.setMockMethodCallHandler(windowManager, null);
      kWindowId = null;
    });

    final controller = _controllerWithTabs(['A', 'B', 'C']);
    controller.state.value.selected = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [TabbarTheme.light]),
      home: Scaffold(
        body: DesktopTab(
          controller: controller,
          showLogo: false,
          showMinimize: false,
          showMaximize: false,
          showClose: false,
        ),
      ),
    ));
    await tester.pump();

    await tester.tap(find.text('B'));
    await tester.pump();
    expect(controller.state.value.selectedTabInfo.key, 'B');

    final gesture = await tester.startGesture(tester.getCenter(find.text('A')));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveTo(tester.getCenter(find.text('C')));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(controller.state.value.tabs.map((tab) => tab.key).toList(),
        ['B', 'A', 'C']);
    expect(controller.state.value.selectedTabInfo.key, 'B');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 600));
  });
}
