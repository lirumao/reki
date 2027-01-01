import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'model.dart';
import 'pagination.dart';
import 'store.dart';
import 'sheets.dart';

const _logicalCenter = 1 << 20;
const _logicalCount = _logicalCenter * 2 + 1;

typedef _PageDesc = ({int month, int section});

class _PageIndex {
  final int Function(int month) sectionCount;
  final Map<int, _PageDesc> _cache = {};
  int _lo = 0;
  int _hi = 0;
  int? _first;
  int? _last;

  _PageIndex(this.sectionCount, int anchorLogical, _PageDesc anchor) {
    reset(anchorLogical, anchor);
  }

  void reset(int anchorLogical, _PageDesc anchor) {
    _cache
      ..clear()
      ..[anchorLogical] = anchor;
    _lo = anchorLogical;
    _hi = anchorLogical;
    _first = null;
    _last = null;
  }

  _PageDesc? at(int i) {
    if (i < 0) return null;
    if (_first != null && i < _first!) return null;
    if (_last != null && i > _last!) return null;
    final cached = _cache[i];
    if (cached != null) return cached;
    if (i > _hi) {
      var d = _cache[_hi]!;
      for (var k = _hi + 1; k <= i; k++) {
        final next = _next(d);
        if (next == null) {
          _last = k - 1;
          return null;
        }
        _cache[k] = next;
        d = next;
        _hi = k;
      }
      return d;
    }
    if (i < _lo) {
      var d = _cache[_lo]!;
      for (var k = _lo - 1; k >= i; k--) {
        final prev = _prev(d);
        if (prev == null) {
          _first = k + 1;
          return null;
        }
        _cache[k] = prev;
        d = prev;
        _lo = k;
      }
      return d;
    }
    return null;
  }

  _PageDesc? _next(_PageDesc d) {
    if (d.section + 1 < sectionCount(d.month)) {
      return (month: d.month, section: d.section + 1);
    }
    if (d.month >= 1211) return null;
    return (month: d.month + 1, section: 0);
  }

  _PageDesc? _prev(_PageDesc d) {
    if (d.section > 0) return (month: d.month, section: d.section - 1);
    if (d.month <= 0) return null;
    final m = d.month - 1;
    return (month: m, section: max(0, sectionCount(m) - 1));
  }
}

class _PagerPhysics extends PageScrollPhysics {
  final _PageIndex index;
  const _PagerPhysics(this.index, {super.parent});

  @override
  _PagerPhysics applyTo(ScrollPhysics? ancestor) =>
      _PagerPhysics(index, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final vp = position.viewportDimension;
    if (vp > 0) {
      final current = position.pixels / vp;
      final target = value / vp;
      if (target < current) {
        final edge = target.floor();
        if (index.at(edge) == null) {
          var n = edge + 1;
          while (index.at(n) == null && n <= current.ceil()) {
            n++;
          }
          return value - n * vp;
        }
      } else if (target > current) {
        final edge = target.ceil();
        if (index.at(edge) == null) {
          var n = edge - 1;
          while (index.at(n) == null && n >= current.floor()) {
            n--;
          }
          return value - n * vp;
        }
      }
    }
    return super.applyBoundaryConditions(position, value);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final vp = position.viewportDimension;
    if (vp <= 0) return null;
    final tol = toleranceFor(position);
    var page = position.pixels / vp;
    if (velocity < -tol.velocity) {
      page -= .5;
    } else if (velocity > tol.velocity) {
      page += .5;
    }
    var target = page.round();
    if (index.at(target) == null) {
      final current = (position.pixels / vp).round();
      target = index.at(current) != null ? current : target;
      var step = current > target ? -1 : 1;
      var guard = 0;
      while (index.at(target) == null && guard++ < 4) {
        target += step;
      }
      if (index.at(target) == null) return null;
    }
    final pixels = target * vp;
    if (pixels != position.pixels) {
      return ScrollSpringSimulation(
        spring,
        position.pixels,
        pixels,
        velocity,
        tolerance: tol,
      );
    }
    return null;
  }
}

class Calendar extends StatefulWidget {
  final Store store;
  final DateTime now;
  const Calendar(this.store, this.now, {super.key});
  @override
  State<Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<Calendar> {
  int index(DateTime t) => (t.year - 2000) * 12 + t.month - 1;
  Month month(int i) => Month(2000, i + 1);
  late _PageDesc _liveDesc = (month: index(widget.now), section: 0);
  late final ValueNotifier<_PageDesc> _visible = ValueNotifier(_liveDesc);
  final _plans = <int, List<MonthPage>>{};
  final _controller = PageController(
    initialPage: _logicalCenter,
    keepPage: false,
  );
  late final _PageIndex _index;
  int _livePage = _logicalCenter;
  String _layoutKey = '';
  Size _pageSize = Size.zero;
  double _header = 0;
  BuildContext? _layoutContext;
  bool _pendingReset = false;
  bool _hapticFired = false;

  @override
  void initState() {
    super.initState();
    _index = _PageIndex(_sectionCount, _logicalCenter, _liveDesc);
    _controller.addListener(_onScroll);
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
    _controller.removeListener(_onScroll);
    _controller.dispose();
    _visible.dispose();
    super.dispose();
  }

  void _storeChanged() {
    _pendingReset = true;
    if (mounted) setState(() {});
  }

  List<MonthPage> _plan(int i) => _plans.putIfAbsent(i, () {
    List<MonthPage> layout(double reserve) => paginate(
      _layoutContext!,
      month(i),
      widget.store.all,
      Size(_pageSize.width, _pageSize.height - reserve),
      _header,
    );
    final all = layout(0);
    return all.length == 1 ? all : layout(26);
  });

  int _sectionCount(int m) => _plan(m).length;

  void _setLive(_PageDesc desc, {required bool haptic}) {
    _liveDesc = desc;
    if (_visible.value != desc) _visible.value = desc;
    if (haptic && !_hapticFired) {
      _hapticFired = true;
      HapticFeedback.selectionClick();
    }
    if (_plans.length > 24) {
      _plans.removeWhere((m, _) => (m - desc.month).abs() > 4);
    }
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (!position.hasPixels || !position.hasViewportDimension) return;
    final page = _controller.page;
    if (page == null) return;
    final current = page.round();
    final desc = _index.at(current);
    if (desc == null) return;
    if (current != _livePage) {
      _livePage = current;
      _setLive(desc, haptic: true);
    }
  }

  void _resetPagination() {
    final keep = _liveDesc;
    _plans.clear();
    final desc = (
      month: keep.month,
      section: min(keep.section, _sectionCount(keep.month) - 1),
    );
    final base = _controller.hasClients ? _livePage : _logicalCenter;
    _index.reset(base, desc);
    _livePage = base;
    _liveDesc = desc;
    _hapticFired = false;
    if (_visible.value != desc) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _liveDesc == desc && _visible.value != desc) {
          _visible.value = desc;
        }
      });
    }
  }

  void go(int target, [int section = 0]) => setState(() {
    final desc = (month: target, section: section);
    _index.reset(_livePage, desc);
    _liveDesc = desc;
    _visible.value = desc;
    _hapticFired = false;
  });

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _hapticFired = false;
    } else if (notification is ScrollEndNotification) {
      final page = _controller.hasClients ? _controller.page : null;
      if (page != null) {
        final current = page.round();
        final desc = _index.at(current);
        if (desc != null && current != _livePage) {
          _livePage = current;
          _setLive(desc, haptic: false);
        }
      }
      _hapticFired = false;
    }
    return false;
  }

  Widget _buildPage(BuildContext context, int logical) {
    final desc = _index.at(logical);
    if (desc == null) return const SizedBox.shrink();
    final pages = _plan(desc.month);
    final k = min(desc.section, pages.length - 1);
    return Column(
      key: ValueKey('$logical:${desc.month}:${desc.section}'),
      children: [
        Expanded(
          child: Grid(
            month(desc.month),
            day(widget.now),
            widget.store,
            pages[k],
            _header,
          ),
        ),
        if (pages.length > 1)
          SizedBox(
            height: 26,
            child: Center(
              child: Text(
                '${k + 1} / ${pages.length}',
                style: TextStyle(color: muted(context), fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
                  child: ValueListenableBuilder<_PageDesc>(
                    valueListenable: _visible,
                    builder: (context, desc, _) {
                      final m = month(desc.month).first;
                      return GestureDetector(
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
                      );
                    },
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
                      final layoutChanged = layoutKey != _layoutKey;
                      _layoutKey = layoutKey;
                      _header = header;
                      _pageSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      _layoutContext = context;
                      if (layoutChanged || _pendingReset) {
                        _pendingReset = false;
                        _resetPagination();
                      }
                      return NotificationListener<ScrollNotification>(
                        onNotification: _onScrollNotification,
                        child: PageView.builder(
                          controller: _controller,
                          physics: _PagerPhysics(_index),
                          itemCount: _logicalCount,
                          itemBuilder: _buildPage,
                        ),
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
