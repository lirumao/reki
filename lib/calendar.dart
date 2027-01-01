import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'model.dart';
import 'pagination.dart';
import 'store.dart';
import 'sheets.dart';

class Calendar extends StatefulWidget {
  final Store store;
  final DateTime now;
  const Calendar(this.store, this.now, {super.key});
  @override
  State<Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<Calendar> {
  int index(DateTime t) => (t.year - 2000) * 12 + t.month - 1;
  late int page = index(widget.now);
  int part = 0;
  Month month(int i) => Month(2000, i + 1);
  void go(int target, [int section = 0]) => setState(() {
    page = target;
    part = section;
  });

  @override
  Widget build(BuildContext context) {
    final m = month(page).first;
    final compact = MediaQuery.sizeOf(context).height < 550;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.35,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onDoubleTap: () {
                      HapticFeedback.lightImpact();
                      go(index(widget.now));
                    },
                    onTap: () async {
                      HapticFeedback.lightImpact();
                      final target = await choose(context, widget.store, m);
                      if (target != null && mounted) {
                        go(index(target));
                      }
                    },
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        compact ? 0 : 18,
                        16,
                        compact ? 0 : 14,
                      ),
                      child: Text.rich(
                        TextSpan(
                          text: m.month.toString().padLeft(2, '0'),
                          style: TextStyle(
                            fontSize: compact ? 28 : 46,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -1.6,
                          ),
                          children: [
                            TextSpan(
                              text: '  /  ${m.year}',
                              style: TextStyle(
                                fontSize: compact ? 14 : 17,
                                letterSpacing: 0,
                                fontWeight: FontWeight.w400,
                                color: muted(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final w in '日一二三四五六'.split(''))
                      Expanded(
                        child: Center(
                          child: Text(
                            w,
                            style: TextStyle(
                              fontSize: 13,
                              color: muted(context),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: compact ? 3 : 15),
                Expanded(
                  child: ListenableBuilder(
                    listenable: widget.store,
                    builder: (context, _) => LayoutBuilder(
                      builder: (context, constraints) {
                        final header = max(
                          36.0,
                          MediaQuery.textScalerOf(context).scale(32),
                        );
                        List<MonthPage> plan(int i) {
                          List<MonthPage> layout(double reserve) => paginate(
                            context,
                            month(i),
                            widget.store.all,
                            Size(
                              constraints.maxWidth,
                              constraints.maxHeight - reserve,
                            ),
                            header,
                          );
                          final all = layout(0);
                          return all.length == 1 ? all : layout(26);
                        }

                        final current = plan(page);
                        final section = min(part, current.length - 1);
                        final before = section > 0 || page > 0;
                        final after =
                            section + 1 < current.length || page < 1211;
                        final center = before ? 1 : 0;
                        return _Window(
                          key: ValueKey((page, section, center)),
                          center: center,
                          shift: (delta) {
                            HapticFeedback.selectionClick();
                            final n = section + delta;
                            if (n < 0) {
                              go(page - 1, plan(page - 1).length - 1);
                            } else if (n >= current.length) {
                              go(page + 1);
                            } else {
                              go(page, n);
                            }
                          },
                          children: [
                            for (
                              int delta = before ? -1 : 0;
                              delta <= (after ? 1 : 0);
                              delta++
                            )
                              Builder(
                                builder: (context) {
                                  final n = section + delta;
                                  final target =
                                      page +
                                      (n < 0
                                          ? -1
                                          : n >= current.length
                                          ? 1
                                          : 0);
                                  final pages = target == page
                                      ? current
                                      : plan(target);
                                  final k = n < 0
                                      ? pages.length - 1
                                      : n >= current.length
                                      ? 0
                                      : n;
                                  return Column(
                                    children: [
                                      Expanded(
                                        child: Grid(
                                          month(target),
                                          day(widget.now),
                                          widget.store,
                                          pages[k],
                                          header,
                                        ),
                                      ),
                                      if (pages.length > 1)
                                        SizedBox(
                                          height: 26,
                                          child: Center(
                                            child: Text(
                                              '${k + 1} / ${pages.length}',
                                              style: TextStyle(
                                                color: muted(context),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Window extends StatefulWidget {
  final int center;
  final ValueChanged<int> shift;
  final List<Widget> children;
  const _Window({
    super.key,
    required this.center,
    required this.shift,
    required this.children,
  });
  @override
  State<_Window> createState() => _WindowState();
}

class _WindowState extends State<_Window> {
  late final controller = PageController(
    initialPage: widget.center,
    keepPage: false,
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) {
            final delta = controller.page!.round() - widget.center;
            if (delta != 0) widget.shift(delta);
          }
          return false;
        },
        child: PageView(controller: controller, children: widget.children),
      );
}

class Grid extends StatefulWidget {
  final Month month;
  final int today;
  final Store store;
  final MonthPage rows;
  final double header;

  const Grid(
    this.month,
    this.today,
    this.store,
    this.rows,
    this.header, {
    super.key,
  });
  @override
  State<Grid> createState() => _GridState();
}

class _GridState extends State<Grid> {
  int? anchor, focus;
  void clear() => setState(() {
    anchor = null;
    focus = null;
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final m = widget.month, w = box.maxWidth / 7, head = widget.header;
      final rows = widget.rows;
      final extra =
          max(
            0.0,
            box.maxHeight -
                rows.fold<double>(0, (sum, row) => sum + row.height),
          ) /
          rows.length;
      int hit(Offset p) {
        double y = 0;
        for (final row in rows) {
          y += row.height + extra;
          if (p.dy < y || row == rows.last) {
            return row.start + (p.dx / w).floor().clamp(0, 6);
          }
        }
        return rows.last.start;
      }

      void select(Offset p) {
        final d = hit(p);
        if (focus != d) {
          HapticFeedback.selectionClick();
          setState(() {
            anchor ??= d;
            focus = d;
          });
        }
      }

      final lo = min(anchor ?? -100000, focus ?? -100000),
          hi = max(anchor ?? -100000, focus ?? -100000);
      return RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  duration: const Duration(milliseconds: 400),
                ),
                (g) {
                  g.onLongPressStart = (d) => select(d.localPosition);
                  g.onLongPressMoveUpdate = (d) => select(d.localPosition);
                  g.onLongPressCancel = clear;
                  g.onLongPressEnd = (d) {
                    if (anchor == null) return;
                    final a = anchor!, b = focus!;
                    clear();
                    edit(context, widget.store, min(a, b), max(a, b));
                  };
                },
              ),
        },
        child: Column(
          children: [
            for (final row in rows)
              SizedBox(
                height: row.height + extra,
                child: Builder(
                  builder: (context) {
                    final start = row.start;
                    return Stack(
                      children: [
                        if (lo < start + 7 && hi >= start)
                          Positioned(
                            left: max(0, lo - start) * w,
                            right: max(0, start + 6 - hi) * w,
                            top: 0,
                            bottom: 3,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: palette(
                                  context,
                                )[0].withValues(alpha: .55),
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        for (int j = 0; j < 7; j++)
                          Positioned(
                            left: w * j,
                            width: w,
                            top: 0,
                            bottom: 0,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  agenda(context, widget.store, start + j),
                              child: Stack(
                                alignment: Alignment.topCenter,
                                children: [
                                  Container(
                                    width: head * .87,
                                    height: head * .87,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: start + j == widget.today
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.onSurface
                                          : null,
                                    ),
                                    child: FittedBox(
                                      child: Text(
                                        '${date(start + j).day}',
                                        style: TextStyle(
                                          fontSize: 17,
                                          letterSpacing: -.35,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                          fontWeight: FontWeight.w500,
                                          color: start + j == widget.today
                                              ? Theme.of(
                                                  context,
                                                ).scaffoldBackgroundColor
                                              : date(start + j).month !=
                                                    m.first.month
                                              ? (dark(context)
                                                    ? const Color(0xff595d58)
                                                    : const Color(0xff606067))
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        for (final (segment: s, :top, :height, :title)
                            in row.bands)
                          Positioned(
                            left: s.left * w + 1,
                            right: (6 - s.right) * w + 1,
                            top: top,
                            height: height,
                            child: GestureDetector(
                              onTap: () =>
                                  openEvent(context, widget.store, s.event),
                              child: Container(
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: palette(context)[s.event.color],
                                  borderRadius: BorderRadius.horizontal(
                                    left: Radius.circular(
                                      s.event.start < start ? 0 : 5,
                                    ),
                                    right: Radius.circular(
                                      s.event.end > start + 6 ? 0 : 5,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  title,
                                  style: bandStyle.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                    decoration: s.event.done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      );
    },
  );
}
