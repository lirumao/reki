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
  final Map<int, List<MonthPage>> _plans = {};
  String _layoutKey = '';
  Month month(int i) => Month(2000, i + 1);
  void go(int target, [int section = 0]) => setState(() {
    page = target;
    part = section;
  });

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_storeChanged);
  }

  @override
  void didUpdateWidget(covariant Calendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) {
      oldWidget.store.removeListener(_storeChanged);
      widget.store.addListener(_storeChanged);
      _storeChanged();
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_storeChanged);
    super.dispose();
  }

  void _storeChanged() {
    _plans.clear();
    if (mounted) setState(() {});
  }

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
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final scaler = MediaQuery.textScalerOf(context);
                      final header = max(36.0, scaler.scale(32));
                      final layoutKey =
                          '${constraints.maxWidth}/${constraints.maxHeight}/$header/${scaler.scale(16)}';
                      if (layoutKey != _layoutKey) {
                        _layoutKey = layoutKey;
                        _plans.clear();
                      }
                      List<MonthPage> plan(int i) => _plans.putIfAbsent(i, () {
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
                      });

                      final current = plan(page);
                      final section = min(part, current.length - 1);
                      final before = section > 0 || page > 0;
                      final after = section + 1 < current.length || page < 1211;
                      final center = before ? 1 : 0;
                      final children = <Widget>[];
                      for (
                        int delta = before ? -1 : 0;
                        delta <= (after ? 1 : 0);
                        delta++
                      ) {
                        final n = section + delta;
                        final target =
                            page +
                            (n < 0
                                ? -1
                                : n >= current.length
                                ? 1
                                : 0);
                        final pages = target == page ? current : plan(target);
                        final k = n < 0
                            ? pages.length - 1
                            : n >= current.length
                            ? 0
                            : n;
                        children.add(
                          Column(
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
                          ),
                        );
                      }
                      if (_plans.length > 16) {
                        _plans.removeWhere((i, _) => (i - page).abs() > 3);
                      }
                      return _Window(
                        identity: (page, section),
                        center: center,
                        shift: (delta) {
                          final n = section + delta;
                          if (n < 0) {
                            go(page - 1, plan(page - 1).length - 1);
                          } else if (n >= current.length) {
                            go(page + 1);
                          } else {
                            go(page, n);
                          }
                        },
                        children: children,
                      );
                    },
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
  final Object identity;
  final int center;
  final ValueChanged<int> shift;
  final List<Widget> children;
  const _Window({
    required this.identity,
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
  void didUpdateWidget(covariant _Window oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.identity != oldWidget.identity && controller.hasClients) {
      controller.jumpToPage(widget.center);
    }
  }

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
            final page = controller.page;
            if (page != null) {
              final delta = page.round() - widget.center;
              if (delta != 0) widget.shift(delta);
            }
          }
          return false;
        },
        child: PageView(
          controller: controller,
          onPageChanged: (index) {
            if (index != widget.center) {
              HapticFeedback.selectionClick();
            }
          },
          children: widget.children,
        ),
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
  void didUpdateWidget(covariant Grid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month.first != widget.month.first) {
      anchor = null;
      focus = null;
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final theme = Theme.of(context);
      final colors = palette(context);
      final ink = theme.colorScheme.onSurface;
      final paper = theme.scaffoldBackgroundColor;
      final outside = dark(context)
          ? const Color(0xff595d58)
          : const Color(0xff606067);
      final m = widget.month, w = box.maxWidth / 7, head = widget.header;
      final rows = widget.rows;
      final today = widget.today;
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

      Widget dayCell(int start, int j) {
        final cell = start + j;
        final dateCell = date(cell);
        final isToday = cell == today;
        return Positioned(
          left: w * j,
          width: w,
          top: 0,
          bottom: 0,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => agenda(context, widget.store, cell),
            child: Align(
              alignment: Alignment.topCenter,
              child: Container(
                width: head * .87,
                height: head * .87,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isToday ? ink : null,
                ),
                child: FittedBox(
                  child: Text(
                    '${dateCell.day}',
                    style: TextStyle(
                      fontSize: 17,
                      letterSpacing: -.35,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontWeight: FontWeight.w500,
                      color: isToday
                          ? paper
                          : dateCell.month != m.first.month
                          ? outside
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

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
                                color: colors[0].withValues(alpha: .55),
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        for (int j = 0; j < 7; j++) dayCell(start, j),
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
                                  color: colors[s.event.color],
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
                                    color: ink,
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
