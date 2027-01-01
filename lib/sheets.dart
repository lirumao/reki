import 'package:flutter/cupertino.dart'
    show CupertinoDatePicker, CupertinoDatePickerMode;
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'model.dart';
import 'store.dart';

bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color muted(BuildContext c) => Color(dark(c) ? 0xffaaafa7 : 0xff636369);
List<Color> palette(BuildContext c) =>
    (dark(c)
            ? [
                0xff354b63,
                0xff324f42,
                0xff504362,
                0xff5d4d34,
                0xff643f3e,
                0xff404342,
              ]
            : [
                0xffbad3ef,
                0xffbcdcca,
                0xffd8cbea,
                0xffedd6b1,
                0xffecc2bb,
                0xffdcdcd7,
              ])
        .map(Color.new)
        .toList();

Future<T?> sheet<T>(BuildContext c, Widget child) => showModalBottomSheet<T>(
  context: c,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (c) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: child,
      ),
    ),
  ),
);
void openEvent(BuildContext c, Store store, Event e) {
  if (e is Holiday) {
    sheet(c, ListTile(title: Text(e.title), subtitle: Text(e.notes)));
    return;
  }
  edit(c, store, e.start, e.end, e);
}

Future<void> agenda(BuildContext context, Store store, int d) async {
  HapticFeedback.lightImpact();
  final messenger = ScaffoldMessenger.of(context);
  await sheet(
    context,
    ListenableBuilder(
      listenable: store,
      builder: (c, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(iso(d), style: const TextStyle(fontSize: 21)),
              trailing: TextButton(
                onPressed: () => edit(c, store, d, d),
                child: const Text('新建'),
              ),
            ),
            for (final e in store.all.where((e) => e.has(d)))
              if (e is Holiday)
                ListTile(
                  title: Text(e.title),
                  subtitle: Text(e.notes),
                  leading: CircleAvatar(
                    radius: 7,
                    backgroundColor: palette(c)[e.color],
                  ),
                )
              else
                Dismissible(
                  key: ValueKey(e.id),
                  direction: DismissDirection.endToStart,
                  background: const Align(
                    alignment: Alignment.centerRight,
                    child: Text('移除'),
                  ),
                  confirmDismiss: (_) async {
                    HapticFeedback.lightImpact();
                    await store.remove(e);
                    if (c.mounted) Navigator.pop(c);
                    messenger
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: const Text('已移除 ·'),
                          action: SnackBarAction(
                            label: '撤销',
                            onPressed: () => store.save(e),
                          ),
                        ),
                      );
                    return false;
                  },
                  child: ListTile(
                    onTap: () => openEvent(c, store, e),
                    leading: IconButton(
                      onPressed: () => store.save(e.toggle()),
                      icon: Icon(
                        e.done
                            ? Icons.check_circle_outline
                            : Icons.circle_outlined,
                      ),
                    ),
                    title: Text(
                      e.title,
                      style: TextStyle(
                        decoration: e.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: e.from == null && e.notes.isEmpty && e.to == null
                        ? null
                        : Text(
                            [
                              e.from,
                              e.to,
                              if (e.notes.isNotEmpty) e.notes,
                            ].whereType<String>().join('  '),
                          ),
                  ),
                ),
          ],
        );
      },
    ),
  );
}

Future<DateTime?> choose(BuildContext context, Store store, DateTime initial) {
  int year = initial.year;
  String status = '';
  return sheet<DateTime>(
    context,
    StatefulBuilder(
      builder: (c, set) {
        Future<void> run(String name, Future<bool> Function() task) async {
          try {
            if (await task() && c.mounted) set(() => status = '$name成功');
          } catch (_) {
            if (c.mounted) set(() => status = '$name失败，请检查文件或网络');
          }
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            YearStrip(initial.year, (y) => set(() => year = y)),
            const SizedBox(height: 14),
            for (int row = 0; row < 3; row++)
              Row(
                children: [
                  for (int col = 1; col <= 4; col++)
                    Expanded(
                      child: Builder(
                        builder: (c) {
                          final m = row * 4 + col;
                          final active =
                              year == initial.year && m == initial.month;
                          return Semantics(
                            button: true,
                            selected: active,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.pop(c, DateTime.utc(year, m));
                              },
                              child: Container(
                                alignment: Alignment.center,
                                margin: const EdgeInsets.all(5),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? Theme.of(c).colorScheme.onSurface
                                      : null,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  '$m月',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: active ? Colors.white : null,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 18),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => run(
                    '导出',
                    () async =>
                        await FilePicker.platform.saveFile(
                          fileName: 'reki.json',
                          bytes: Uint8List.fromList(
                            utf8.encode(jsonEncode(store.items)),
                          ),
                        ) !=
                        null,
                  ),
                  child: const Text('导出备份'),
                ),
                TextButton(
                  onPressed: () => run('导入', () async {
                    final f = await FilePicker.platform.pickFiles(
                      withData: true,
                    );
                    if (f == null) return false;
                    final rows =
                        (jsonDecode(utf8.decode(f.files.single.bytes!)) as List)
                            .map((m) => Event.read(m))
                            .toList();
                    if (!c.mounted ||
                        await showDialog<bool>(
                              context: c,
                              builder: (ctx) => AlertDialog(
                                title: Text('合并 ${rows.length} 条日程？'),
                                content: const Text('相同 ID 的日程会被覆盖。'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('取消'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('导入'),
                                  ),
                                ],
                              ),
                            ) !=
                            true) {
                      return false;
                    }
                    await store.merge(rows);
                    return true;
                  }),
                  child: const Text('导入备份'),
                ),
                TextButton(
                  onPressed: () => run('更新', () async {
                    await store.refresh();
                    return true;
                  }),
                  child: const Text('更新节假日'),
                ),
              ],
            ),
            if (status.isNotEmpty) Text(status),
          ],
        );
      },
    ),
  );
}

Future<void> edit(
  BuildContext context,
  Store store,
  int a,
  int b, [
  Event? old,
]) async {
  String title = old?.title ?? '', notes = old?.notes ?? '', error = '';
  String? from = old?.from, to = old?.to;
  int color = old?.color ?? 0;
  bool dirty = false,
      advanced = from != null || to != null || notes.isNotEmpty,
      saving = false;
  while (true) {
    if (!context.mounted) return;
    final saved = await sheet<bool>(
      context,
      StatefulBuilder(
        builder: (c, set) {
          void change(VoidCallback action) => set(() {
            action();
            dirty = true;
          });
          Widget dateButton(bool start) => TextButton(
            onPressed: () async {
              final d = await pickValue(c, date(start ? a : b), false);
              if (d == null || !c.mounted) return;
              change(() {
                if (start) {
                  a = day(d);
                  if (b < a) b = a;
                } else {
                  b = day(d);
                  if (a > b) a = b;
                }
              });
            },
            child: FittedBox(child: Text(iso(start ? a : b))),
          );
          Widget timeButton(bool start) {
            final t = start ? from : to;
            return TextButton(
              onPressed: () async {
                final d = await pickValue(
                  c,
                  t == null
                      ? DateTime.now()
                      : DateTime(
                          2020,
                          1,
                          1,
                          int.parse(t.substring(0, 2)),
                          int.parse(t.substring(3)),
                        ),
                  true,
                );
                if (d == null || !c.mounted) return;
                final v =
                    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
                change(() {
                  if (start) {
                    from = v;
                  } else {
                    to = v;
                  }
                });
              },
              child: Text(t ?? (start ? '开始时间' : '结束时间')),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: title,
                autofocus: old == null,
                style: const TextStyle(fontSize: 24),
                decoration: const InputDecoration(
                  hintText: '想做什么？',
                  border: InputBorder.none,
                ),
                onChanged: (v) {
                  title = v;
                  dirty = true;
                },
              ),
              Row(
                children: [
                  Expanded(child: dateButton(true)),
                  const Text('—'),
                  Expanded(child: dateButton(false)),
                ],
              ),
              Row(
                children: [
                  for (int i = 0; i < 5; i++)
                    Expanded(
                      child: IconButton(
                        tooltip: '颜色 ${i + 1}',
                        onPressed: () => change(() => color = i),
                        icon: CircleAvatar(
                          radius: 14,
                          backgroundColor: palette(c)[i],
                          child: i == color
                              ? Icon(
                                  Icons.check,
                                  size: 16,
                                  color: Theme.of(c).colorScheme.onSurface,
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              if (!advanced)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => set(() => advanced = true),
                    child: const Text('时间与备注'),
                  ),
                )
              else ...[
                Wrap(
                  children: [
                    timeButton(true),
                    timeButton(false),
                    if (from != null || to != null)
                      TextButton(
                        onPressed: () => change(() => from = to = null),
                        child: const Text('清除时间'),
                      ),
                  ],
                ),
                TextFormField(
                  initialValue: notes,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(
                    hintText: '备注',
                    border: InputBorder.none,
                  ),
                  onChanged: (v) {
                    notes = v;
                    dirty = true;
                  },
                ),
              ],
              if (error.isNotEmpty) Text(error),
              if (old != null) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          final confirmed = await showDialog<bool>(
                            context: c,
                            builder: (ctx) => AlertDialog(
                              title: const Text('删除这条日程？'),
                              content: Text(old.title),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('取消'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('删除'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed != true || !c.mounted) return;
                          set(() => saving = true);
                          try {
                            await store.remove(old);
                            HapticFeedback.mediumImpact();
                            if (c.mounted) Navigator.pop(c, true);
                          } catch (_) {
                            if (c.mounted) {
                              set(() => error = '删除失败，请重试');
                            }
                          } finally {
                            saving = false;
                          }
                        },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('删除'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(c).colorScheme.error,
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ],
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (title.trim().isEmpty) {
                          set(() => error = '请输入日程名称');
                          return;
                        }
                        if (a == b &&
                            from != null &&
                            to != null &&
                            from!.compareTo(to!) > 0) {
                          set(() => error = '结束时间早于开始时间');
                          return;
                        }
                        set(() => saving = true);
                        try {
                          await store.save(
                            Event(
                              old?.id ??
                                  DateTime.now().microsecondsSinceEpoch
                                      .toString(),
                              title.trim(),
                              a,
                              b,
                              color: color,
                              notes: notes,
                              from: from,
                              to: to,
                              created: old?.created,
                              done: old?.done ?? false,
                            ),
                          );
                          dirty = false;
                          HapticFeedback.mediumImpact();
                          if (c.mounted) Navigator.pop(c, true);
                        } catch (_) {
                          if (c.mounted) set(() => error = '保存失败，请重试');
                        } finally {
                          saving = false;
                        }
                      },
                child: const Text('完成'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true || !dirty || !context.mounted) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('放弃未保存的改动？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('放弃'),
          ),
        ],
      ),
    );
    if (discard == true) return;
  }
}

Future<DateTime?> pickValue(BuildContext context, DateTime initial, bool time) {
  FocusScope.of(context).unfocus();
  HapticFeedback.lightImpact();
  var value = initial;
  return sheet<DateTime>(
    context,
    Builder(
      builder: (c) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 196,
            child: CupertinoDatePicker(
              backgroundColor: Colors.white,
              initialDateTime: initial,
              mode: time
                  ? CupertinoDatePickerMode.time
                  : CupertinoDatePickerMode.date,
              minimumYear: 1999,
              maximumYear: 2101,
              use24hFormat: true,
              onDateTimeChanged: (v) {
                value = v;
                HapticFeedback.selectionClick();
              },
            ),
          ),
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(c, value);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    ),
  );
}

class YearStrip extends StatefulWidget {
  final int initial;
  final ValueChanged<int> onChanged;
  const YearStrip(this.initial, this.onChanged, {super.key});
  @override
  State<YearStrip> createState() => _YearStripState();
}

class _YearStripState extends State<YearStrip> {
  late int selected = widget.initial - 2000;
  late final pages = PageController(
    initialPage: selected,
    viewportFraction: 1 / 3,
  );
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 64,
    child: PageView.builder(
      controller: pages,
      itemCount: 101,
      onPageChanged: (i) {
        if (i == selected) return;
        HapticFeedback.selectionClick();
        setState(() => selected = i);
        widget.onChanged(2000 + i);
      },
      itemBuilder: (c, i) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (MediaQuery.disableAnimationsOf(c)) {
            pages.jumpToPage(i);
          } else {
            pages.animateToPage(
              i,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
            );
          }
        },
        child: Center(
          child: FittedBox(
            child: Text(
              '${2000 + i}',
              style: TextStyle(
                fontSize: i == selected ? 30 : 18,
                letterSpacing: -.7,
                fontWeight: i == selected ? FontWeight.w600 : FontWeight.w400,
                color: i == selected ? null : muted(context),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
