import 'package:reki/sheets.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reki/main.dart';
import 'package:reki/model.dart';
import 'package:reki/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('四至六周、闰年和跨年', () {
    expect(
      [Month(2026, 2).weeks, Month(2024, 2).weeks, Month(2025, 3).weeks],
      [4, 5, 6],
    );
    expect(iso(parse('2024-02-28') + 1), '2024-02-29');
    expect(iso(parse('2026-12-31') + 1), '2027-01-01');
  });
  test('跨月跨周与密集重叠', () {
    final d = parse('2027-01-31');
    final rows = [
      Event('a', '跨月', d - 2, d + 9),
      Holiday('节', d, d + 1, ''),
      for (int i = 0; i < 100; i++) Event('$i', '单日', d, d),
    ];
    final week = Week(rows, d);
    expect(week.segments.length, 102);
    expect(Week(rows, d + 7).segments.single.right, 2);
    expect(Week(rows, d - 7).segments.single.left, 5);
  });
  late Directory dir;
  late Store store;
  setUpAll(() async {
    final loader = FontLoader('CalendarTest')
      ..addFont(
        File(
          'test/fonts/calendar.otf',
        ).readAsBytes().then((v) => ByteData.sublistView(v)),
      );
    await loader.load();
  });
  setUp(() async {
    dir = Directory.systemTemp.createTempSync();
    store = Store.memory();
    await store.init();
  });
  tearDown(() async {
    await store.db.close();
    dir.deleteSync(recursive: true);
  });
  test('写入、修改、完成、删除和撤销后重开数据库', () async {
    await store.db.close();
    store = Store(File('${dir.path}/db'));
    await store.init();
    final e = Event('x', '读书', 3, 5);
    await store.save(e);
    await store.save(Event.read({...e.toJson(), 'title': '读书会'}).toggle());
    final saved = store.items.single;
    await store.remove(saved);
    expect(store.items, isEmpty);
    await store.save(saved);
    await store.db.close();
    store = Store(File('${dir.path}/db'));
    await store.init();
    expect(store.items.single.done, true);
    expect(store.items.single.title, '读书会');
  });
  test('调休文案与上班标记', () async {
    final work = store.official.where((e) => e.notes.contains('调休'));
    expect(work, isNotEmpty);
    for (final e in work) {
      expect(e.title, '调休');
      expect(e.notes.contains('调休上班'), isFalse);
    }
  });
  test('传统节日、公历节日与浮动节日', () {
    String titleOn(String day) =>
        store.official.singleWhere((e) => e.has(parse(day))).title;
    expect(titleOn('2000-01-14'), '腊八节');
    expect(titleOn('2014-02-14'), '元宵节、情人节');
    expect(titleOn('2022-09-10'), '中秋节、教师节');
    expect(titleOn('2028-01-25'), '除夕');
    expect(titleOn('2028-01-26'), '春节');
    expect(titleOn('2028-02-14'), '情人节');
    expect(titleOn('2028-05-14'), '母亲节');
    expect(titleOn('2028-06-18'), '父亲节');
    expect(titleOn('2028-08-26'), '七夕节');
    expect(titleOn('2028-10-03'), '中秋节');
    expect(titleOn('2028-11-23'), '感恩节');
    expect(titleOn('2028-12-25'), '圣诞节');
    expect(titleOn('2100-12-25'), '圣诞节');
    final valentine = store.official.where((e) => e.has(parse('2026-02-14')));
    expect(valentine.map((e) => e.title), containsAll(['情人节', '调休']));
  });
  test('节日缓存按版本取新并回退到安装包数据', () async {
    Future<void> initWithCache(String? raw) async {
      await store.db.close();
      store = Store.memory();
      if (raw != null) {
        await store.db.customStatement(
          'INSERT OR REPLACE INTO calendar_cache VALUES (1,?)',
          [raw],
        );
      }
      await store.init();
    }

    String only(String version) => jsonEncode({
      'dataDate': version,
      'festivals': {
        '2000-01-01': ['测试节'],
      },
      'breaks': [],
      'work': [],
      'sources': [],
    });

    await initWithCache(only('2000-01-01'));
    expect(store.official.any((e) => e.title == '情人节'), isTrue);
    final updated = await store.db
        .customSelect('SELECT data FROM calendar_cache WHERE id=1')
        .getSingle();
    expect(
      dataDate(updated.read<String>('data')),
      dataDate(await rootBundle.loadString('assets/holidays/cn.json')),
    );

    await initWithCache(only('2099-01-01'));
    expect(store.official.single.title, '测试节');

    await initWithCache('{bad');
    expect(store.official.any((e) => e.title == '情人节'), isTrue);
  });
  testWidgets('月历渲染与手势', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    final haptics = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
    final d = parse('2027-04-01');
    expect(store.official.singleWhere((e) => e.has(d + 4)).title, '清明节');
    await store.merge([
      Event('1', '设计评审', d + 11, d + 15),
      Event('2', '读书会', d + 4, d + 4, color: 2),
      Event('3', '山野徒步', d + 22, d + 24, color: 1),
      Event('4', '体检', d + 8, d + 8, color: 3),
      Event('5', '摄影展', d + 17, d + 19, color: 2),
    ]);
    await t.pumpWidget(
      Reki(store, fontFamily: 'CalendarTest', now: date(d + 7)),
    );
    await t.pumpAndSettle();
    await expectLater(find.byType(Scaffold), matchesGoldenFile('month.png'));
    final first = t.getCenter(find.text('12'));
    final last = t.getCenter(find.text('21'));
    final g = await t.startGesture(last);
    await t.pump(const Duration(milliseconds: 450));
    await g.moveTo(first);
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('2027-04-12'), findsOneWidget);
    expect(find.text('2027-04-21'), findsOneWidget);
    t.view.viewInsets = FakeViewPadding(bottom: 320);
    await t.enterText(find.byType(TextFormField), '取花');
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(store.items.last.end, d + 20);
    t.view.resetViewInsets();
    final pager = t.state(find.byType(PageView));
    await t.flingFrom(first, const Offset(-300, 0), 800);
    await t.pumpAndSettle();
    expect(t.state(find.byType(PageView)), same(pager));
    expect(find.textContaining('05', findRichText: true), findsWidgets);
    expect(haptics, contains('HapticFeedbackType.mediumImpact'));
    expect(haptics.last, 'HapticFeedbackType.selectionClick');
    await t.tap(find.textContaining('2027', findRichText: true).first);
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.byType(DropdownButton<int>), findsNothing);
    await t.tap(find.text('2028'));
    await t.pumpAndSettle();
    await t.tap(find.text('8月'));
    await t.pumpAndSettle();
    expect(find.textContaining('2028', findRichText: true), findsWidgets);
    await t.tap(find.text('16'));
    await t.pumpAndSettle();
    expect(haptics.last, 'HapticFeedbackType.lightImpact');
    await t.tapAt(const Offset(20, 90));
    await t.pumpAndSettle();
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    t.platformDispatcher.textScaleFactorTestValue = 1.8;
    for (final size in [
      const Size(320, 568),
      const Size(412, 960),
      const Size(640, 320),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(
        Theme.of(t.element(find.byType(Scaffold))).scaffoldBackgroundColor,
        Colors.white,
      );
    }
  });
  testWidgets('单日长按、编辑、点按完成、左滑撤销和完整展示', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    final d = parse('2027-04-12');
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    await t.longPress(find.text('12'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '取花');
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(store.items.single.end, d);
    await t.tap(find.text('取花'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '读书');
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    await t.tap(find.text('12'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.circle_outlined));
    await t.pumpAndSettle();
    expect(store.items.single.done, true);
    await t.timedDrag(
      find.byType(Dismissible),
      const Offset(-300, 0),
      const Duration(milliseconds: 400),
    );
    await t.pumpAndSettle();
    expect(store.items, isEmpty);
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    expect(store.items.single.title, '读书');
    await store.merge([for (int i = 0; i < 7; i++) Event('t$i', '任务$i', d, d)]);
    await t.pumpAndSettle();
    expect(find.textContaining("+"), findsNothing);
    expect(find.textContaining("任务"), findsNWidgets(7));
    await t.tap(find.text("12"));
    await t.pumpAndSettle();
    expect(find.byType(Dismissible), findsNWidgets(8));
  });
  testWidgets('翻页越过中线时立即震动且不重复', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    final haptics = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
    final d = parse('2027-04-12');
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    int selections() =>
        haptics.where((h) => h == 'HapticFeedbackType.selectionClick').length;
    final before = selections();
    final g = await t.startGesture(const Offset(330, 400));
    await t.pump();
    await g.moveBy(const Offset(-40, 0));
    await t.pump();
    await g.moveTo(const Offset(60, 400));
    await t.pump();
    expect(selections(), before + 1);
    await g.up();
    await t.pumpAndSettle();
    expect(selections(), before + 1);
  });
  testWidgets('越过中线未松手时标题同步更新，回弹恢复且不重复震动', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    final haptics = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
    final d = parse('2027-04-12');
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    int selections() =>
        haptics.where((h) => h == 'HapticFeedbackType.selectionClick').length;
    final before = selections();
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    final g = await t.startGesture(const Offset(330, 400));
    await t.pump();
    await g.moveBy(const Offset(-40, 0));
    await t.pump();
    expect(selections(), before);
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    await g.moveTo(const Offset(60, 400));
    await t.pump();
    expect(selections(), before + 1);
    expect(find.textContaining('05  /  2027'), findsOneWidget);
    await g.moveTo(const Offset(330, 400));
    await t.pump();
    expect(selections(), before + 1);
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    await g.up();
    await t.pumpAndSettle();
    expect(selections(), before + 1);
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    await t.flingFrom(const Offset(330, 400), const Offset(-300, 0), 800);
    await t.pumpAndSettle();
    expect(selections(), before + 2);
    expect(find.textContaining('05  /  2027'), findsOneWidget);
  });
  testWidgets('连续翻页保持控制器与页面状态且不重新居中', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    final haptics = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String);
          }
          return null;
        });
    final d = parse('2027-04-12');
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    final pager = t.state(find.byType(PageView));
    final controller = t.widget<PageView>(find.byType(PageView)).controller!;
    final start = controller.page!;
    int selections() =>
        haptics.where((h) => h == 'HapticFeedbackType.selectionClick').length;
    var expectedHaptics = selections();
    final months = ['04', '05', '06', '07', '08'];
    for (var i = 1; i < months.length; i++) {
      await t.flingFrom(const Offset(330, 400), const Offset(-300, 0), 800);
      await t.pumpAndSettle();
      expectedHaptics++;
      expect(selections(), expectedHaptics);
      expect(t.state(find.byType(PageView)), same(pager));
      expect(
        t.widget<PageView>(find.byType(PageView)).controller,
        same(controller),
      );
      expect(controller.page, closeTo(start + i, 1e-6));
      expect(find.textContaining('${months[i]}  /  2027'), findsOneWidget);
    }
    for (var i = months.length - 2; i >= 0; i--) {
      await t.flingFrom(const Offset(60, 400), const Offset(300, 0), 800);
      await t.pumpAndSettle();
      expectedHaptics++;
      expect(selections(), expectedHaptics);
      expect(t.state(find.byType(PageView)), same(pager));
      expect(controller.page, closeTo(start + i, 1e-6));
      expect(find.textContaining('${months[i]}  /  2027'), findsOneWidget);
    }
  });
  testWidgets('日程与尺寸变化重新分页时保持当前页和偏移', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    final d = parse('2027-04-12');
    await store.merge([
      for (int i = 0; i < 48; i++) Event('t$i', '任务$i', d, d),
    ]);
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    await t.flingFrom(const Offset(180, 320), const Offset(-290, 0), 850);
    await t.pumpAndSettle();
    final pager = t.state(find.byType(PageView));
    final controller = t.widget<PageView>(find.byType(PageView)).controller!;
    final page = controller.page!;
    final counter = find.textContaining(RegExp(r'^2 / \d+$'));
    expect(counter, findsOneWidget);
    final label = t.widget<Text>(counter).data!;
    await store.merge([
      Event('other', '六月事项', parse('2027-06-01'), parse('2027-06-01')),
    ]);
    await t.pumpAndSettle();
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    expect(find.text(label), findsOneWidget);
    expect(t.state(find.byType(PageView)), same(pager));
    expect(controller.page, closeTo(page, 1e-6));
    t.view.physicalSize = const Size(412, 900);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    expect(t.state(find.byType(PageView)), same(pager));
    expect(controller.page, closeTo(page, 1e-6));
  });
  testWidgets('年月选择器跳转与 2000/2100 边界', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    final d = parse('2027-04-12');
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    Future<void> jump(int yearIndex, String year, String month) async {
      await t.tap(find.textContaining('  /  ', findRichText: true).first);
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      final strip = find.descendant(
        of: find.byType(YearStrip),
        matching: find.byType(PageView),
      );
      t.widget<PageView>(strip).controller!.jumpToPage(yearIndex);
      await t.pumpAndSettle();
      expect(find.text(year), findsOneWidget);
      await t.tap(find.text(month));
      await t.pumpAndSettle();
    }

    await jump(0, '2000', '1月');
    expect(find.textContaining('01  /  2000'), findsOneWidget);
    await t.flingFrom(const Offset(60, 400), const Offset(300, 0), 800);
    await t.pumpAndSettle();
    expect(find.textContaining('01  /  2000'), findsOneWidget);
    await t.flingFrom(const Offset(330, 400), const Offset(-300, 0), 800);
    await t.pumpAndSettle();
    expect(find.textContaining('02  /  2000'), findsOneWidget);
    await jump(100, '2100', '12月');
    expect(find.textContaining('12  /  2100'), findsOneWidget);
    await t.flingFrom(const Offset(330, 400), const Offset(-300, 0), 800);
    await t.pumpAndSettle();
    expect(find.textContaining('12  /  2100'), findsOneWidget);
    await t.flingFrom(const Offset(60, 400), const Offset(300, 0), 800);
    await t.pumpAndSettle();
    expect(find.textContaining('11  /  2100'), findsOneWidget);
  });
  testWidgets('编辑已有日程时可确认删除', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    final d = parse('2027-04-12');
    await store.merge([Event('meet', '见面', d, d)]);
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    await t.tap(find.text('见面'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextButton, '删除'), findsOneWidget);
    await t.tap(find.widgetWithText(TextButton, '删除'));
    await t.pumpAndSettle();
    expect(find.text('删除这条日程？'), findsOneWidget);
    final dialog = find.byType(AlertDialog);
    await t.tap(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(TextButton, '取消'),
      ),
    );
    await t.pumpAndSettle();
    expect(store.items, hasLength(1));
    await t.tap(find.widgetWithText(TextButton, '删除'));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(TextButton, '删除'),
      ),
    );
    await t.pumpAndSettle();
    expect(store.items, isEmpty);
    expect(find.text('见面'), findsNothing);
  });
  testWidgets('单周续页、完整标题、跨月往返和文字对比度', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 640);
    final d = parse('2027-04-12');
    final title = '读书会' * 110;
    await store.merge([
      for (int i = 0; i < 48; i++) Event('t$i', '任务$i', d, d),
      Event('long', title, d, d),
    ]);
    await t.pumpWidget(Reki(store, fontFamily: 'CalendarTest', now: date(d)));
    await t.pumpAndSettle();
    final context = t.element(find.byType(Scaffold));
    final ink = Theme.of(context).colorScheme.onSurface;
    double ratio(Color text, Color bg) =>
        (bg.computeLuminance() + .05) / (text.computeLuminance() + .05);
    for (final color in [...palette(context), Colors.white]) {
      expect(ratio(ink, color), greaterThanOrEqualTo(4.5));
    }
    expect(ratio(muted(context), Colors.white), greaterThanOrEqualTo(4.5));
    final seen = <String>[];
    Future<void> swipe(double dx) async {
      await t.flingFrom(const Offset(180, 320), Offset(dx, 0), 850);
      await t.pumpAndSettle();
    }

    final counter = find.textContaining(RegExp(r'^\d+ / \d+$'));
    final total = int.parse(t.widget<Text>(counter).data!.split('/').last);
    expect(total, greaterThan(2));
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    for (int i = 1; i <= total; i++) {
      expect(find.textContaining('04  /  2027'), findsOneWidget);
      expect(find.text('$i / $total'), findsOneWidget);
      seen.addAll(
        t.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? ''),
      );
      await swipe(-290);
    }
    expect(find.textContaining('05  /  2027'), findsOneWidget);
    expect(
      seen.where((s) => s.startsWith('任务')),
      unorderedEquals([for (int i = 0; i < 48; i++) '任务$i']),
    );
    expect(
      seen
          .where(
            (s) => s.startsWith('读') || s.startsWith('书') || s.startsWith('会'),
          )
          .join(),
      title,
    );
    expect(find.textContaining('05  /  2027'), findsOneWidget);
    await swipe(290);
    expect(find.textContaining('04  /  2027'), findsOneWidget);
    expect(find.text('$total / $total'), findsOneWidget);
  });
}
