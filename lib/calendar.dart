import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'model.dart';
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
  late final controller = PageController(initialPage: page);
  Month month(int i) => Month(2000, i + 1);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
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
                      controller.jumpToPage(index(widget.now));
                    },
                    onTap: () async {
                      HapticFeedback.lightImpact();
                      final target = await choose(context, widget.store, m);
                      if (target != null && mounted) {
                        controller.jumpToPage(index(target));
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
                    builder: (context, _) => PageView.builder(
                      controller: controller,
                      itemCount: 1212,
                      onPageChanged: (i) {
                        if (i != page) {
                          HapticFeedback.selectionClick();
                          setState(() => page = i);
                        }
                      },
                      itemBuilder: (_, i) => Grid(
                        month(i),
                        day(widget.now),
                        widget.store,
                        key: ValueKey(i),
                      ),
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

class Grid extends StatefulWidget {
  final Month month;
  final int today;
  final Store store;
  const Grid(this.month, this.today, this.store, {super.key});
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
      final m = widget.month, w = box.maxWidth / 7, h = box.maxHeight / m.weeks;
      int hit(Offset p) =>
          m.start +
          (p.dy / h).floor().clamp(0, m.weeks - 1) * 7 +
          (p.dx / w).floor().clamp(0, 6);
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
      final head = min(36.0, h * .48), step = (h * .18).clamp(15.0, 24.0);
      final capacity = max(0, ((h - head - 15) / step).floor());
      final events = widget.store.all
          .where((e) => e.end >= m.start && e.start < m.start + 7 * m.weeks)
          .toList();
      final motion = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 210);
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
            for (int i = 0; i < m.weeks; i++)
              SizedBox(
                height: h,
                child: Builder(
                  builder: (context) {
                    final start = m.start + i * 7,
                        week = Week(events, m.start + i * 7, capacity);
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
                                                    : const Color(0xffcecec9))
                                              : null,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (week.hidden[j] > 0)
                                    Positioned(
                                      top: head + capacity * step,
                                      height: min(
                                        15,
                                        h - head - capacity * step,
                                      ),
                                      child: FittedBox(
                                        child: Text(
                                          '+${week.hidden[j]}',
                                          style: TextStyle(
                                            color: muted(context),
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        for (final s in week.segments)
                          AnimatedPositioned(
                            key: ValueKey((s.event is Holiday, s.event.id)),
                            duration: motion,
                            curve: Curves.easeOut,
                            left: s.left * w + 1,
                            right: (6 - s.right) * w + 1,
                            top: head + s.lane * step,
                            height: step - 2,
                            child: GestureDetector(
                              onTap: () =>
                                  openEvent(context, widget.store, s.event),
                              child: TweenAnimationBuilder<double>(
                                duration: motion,
                                tween: Tween(
                                  begin: 0,
                                  end: s.event.done ? 0.48 : 1,
                                ),
                                builder: (context, value, child) =>
                                    Opacity(opacity: value, child: child),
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
                                    s.event.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      height: 1.05,
                                      fontSize: min(12, step * .61),
                                      decoration: s.event.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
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
