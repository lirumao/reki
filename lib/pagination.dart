import 'dart:math';
import 'package:flutter/material.dart';
import 'model.dart';

typedef Band = ({Segment segment, String title, double top, double height});

class WeekRow {
  final int start;
  final List<Band> bands = [];
  double height;
  WeekRow(this.start, this.height);
}

typedef MonthPage = List<WeekRow>;

const bandStyle = TextStyle(fontSize: 12, height: 1.25);

List<MonthPage> paginate(
  BuildContext context,
  Month month,
  Iterable<Event> events,
  Size size,
  double header,
) {
  final pages = <MonthPage>[];
  final rows = <WeekRow>[];
  final scaler = MediaQuery.textScalerOf(context);
  final style = DefaultTextStyle.of(context).style.merge(bandStyle);
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    locale: Localizations.localeOf(context),
  );
  final relevant = events
      .where(
        (e) => e.end >= month.start && e.start < month.start + month.weeks * 7,
      )
      .toList();
  for (var i = 0; i < month.weeks; i++) {
    final start = month.start + i * 7;
    final segments = Week(relevant, start).segments
      ..sort((a, b) => a.lane.compareTo(b.lane));
    var row = WeekRow(start, header + 6);
    rows.add(row);
    var lane = -1;
    var top = header;
    for (final s in segments) {
      if (lane != s.lane) {
        top = row.height - 6;
        lane = s.lane;
      }
      final width = max(1.0, (s.right - s.left + 1) * size.width / 7 - 11);
      double measure(String title) {
        painter.text = TextSpan(text: title, style: style);
        painter.layout(maxWidth: width);
        return painter.height.ceilToDouble() + 8;
      }

      var title = s.event.title;
      while (title.isNotEmpty) {
        var part = title;
        var height = measure(part);
        if (top + height + 6 > size.height && top > header) {
          row = WeekRow(start, header + 6);
          rows.add(row);
          top = header;
        }
        // A single title can occupy several screens. Keep graphemes intact.
        if (top + height + 6 > size.height) {
          final chars = title.characters;
          var lo = 1, hi = chars.length;
          while (lo < hi) {
            final mid = (lo + hi + 1) ~/ 2;
            if (top + measure(chars.take(mid).toString()) + 6 <= size.height) {
              lo = mid;
            } else {
              hi = mid - 1;
            }
          }
          part = chars.take(lo).toString();
          height = measure(part);
        }
        row.bands.add((segment: s, title: part, top: top, height: height - 3));
        row.height = max(row.height, top + height + 6);
        title = title.substring(part.length);
        if (title.isNotEmpty) {
          row = WeekRow(start, header + 6);
          rows.add(row);
          top = header;
        }
      }
    }
  }
  painter.dispose();
  var used = 0.0;
  for (final row in rows) {
    if (pages.isEmpty ||
        used + row.height > size.height ||
        pages.last.last.start == row.start) {
      pages.add([]);
      used = 0;
    }
    pages.last.add(row);
    used += row.height;
  }
  return pages;
}
