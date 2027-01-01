import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'model.dart';
import 'store.dart';

bool dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color muted(BuildContext c) => Color(dark(c) ? 0xffaaafa7 : 0xff92948e);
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
                0xffd0e0f4,
                0xffd2e6d9,
                0xffe3dbef,
                0xfff1e2c8,
                0xffefcfca,
                0xffe9e8e4,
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
                    await HapticFeedback.lightImpact();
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
            DropdownButton<int>(
              value: year,
              underline: const SizedBox(),
              menuMaxHeight: 300,
              items: [
                for (int i = 2000; i <= 2100; i++)
                  DropdownMenuItem(value: i, child: Text('$i 年')),
              ],
              onChanged: (y) => set(() => year = y!),
            ),
            for (int i = 0; i < 12; i += 4)
              Row(
                children: [
                  for (int j = 1; j <= 4; j++)
                    Expanded(
                      child: TextButton(
                        onPressed: () =>
                            Navigator.pop(c, DateTime.utc(year, i + j)),
                        child: Text('${i + j}月'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 16),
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
            Text(status),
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
              final d = await showDatePicker(
                context: c,
                initialDate: date(start ? a : b),
                firstDate: DateTime(1999),
                lastDate: DateTime(2101, 12, 31),
              );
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
                final d = await showTimePicker(
                  context: c,
                  initialTime: t == null
                      ? TimeOfDay.now()
                      : TimeOfDay(
                          hour: int.parse(t.substring(0, 2)),
                          minute: int.parse(t.substring(3)),
                        ),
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
