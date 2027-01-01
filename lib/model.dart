import 'dart:math';

int day(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
DateTime date(int d) =>
    DateTime.fromMillisecondsSinceEpoch(d * 86400000, isUtc: true);
String iso(int d) => date(d).toIso8601String().substring(0, 10);
int parse(String s) {
  final d = day(DateTime.parse('${s}T00:00:00Z'));
  if (iso(d) != s) throw const FormatException();
  return d;
}

class Month {
  final DateTime first;
  Month(int year, int month) : first = DateTime.utc(year, month);
  int get start => day(first) - first.weekday % 7;
  int get weeks =>
      (day(DateTime.utc(first.year, first.month + 1)) - start + 6) ~/ 7;
}

class Event {
  final String id, title, notes;
  final int start, end, color, created, updated;
  final String? from, to;
  final bool done;
  Event(
    this.id,
    this.title,
    this.start,
    this.end, {
    this.color = 0,
    this.notes = '',
    this.from,
    this.to,
    this.done = false,
    int? created,
    int? updated,
  }) : created = created ?? DateTime.now().millisecondsSinceEpoch,
       updated = updated ?? DateTime.now().millisecondsSinceEpoch;
  bool has(int d) => d >= start && d <= end;
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'startDate': iso(start),
    'endDate': iso(end),
    'color': color,
    'notes': notes,
    'startTime': from,
    'endTime': to,
    'isCompleted': done,
    'createdAt': created,
    'updatedAt': updated,
  };
  factory Event.read(Map m) {
    final e = Event(
      m['id'],
      m['title'],
      parse(m['startDate']),
      parse(m['endDate']),
      color: m['color'],
      notes: m['notes'],
      from: m['startTime'],
      to: m['endTime'],
      done: m['isCompleted'],
      created: m['createdAt'],
      updated: m['updatedAt'],
    );
    if (e.id.isEmpty ||
        e.title.trim().isEmpty ||
        e.end < e.start ||
        e.color < 0 ||
        e.color > 4 ||
        [e.from, e.to].whereType<String>().any(
          (s) => !RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(s),
        )) {
      throw const FormatException();
    }
    return e;
  }
  Event toggle() => Event.read({
    ...toJson(),
    'isCompleted': !done,
    'updatedAt': DateTime.now().millisecondsSinceEpoch,
  });
}

class Holiday extends Event {
  Holiday(String name, int a, int b, String info, {bool work = false})
    : super('holiday:$a:$name', name, a, b, notes: info, color: work ? 5 : 4);
}

typedef Segment = ({Event event, int left, int right, int lane});

class Week {
  final segments = <Segment>[];
  final hidden = List.filled(7, 0);
  Week(Iterable<Event> events, int start, int capacity) {
    final lanes = List.filled(capacity, 0);
    int priority(Event e) => e is Holiday
        ? 0
        : e.end > e.start
        ? 1
        : 2;
    final items =
        events.where((e) => e.end >= start && e.start < start + 7).toList()
          ..sort((a, b) {
            for (final c in [
              priority(a) - priority(b),
              (b.end - b.start) - (a.end - a.start),
              a.start - b.start,
              a.created.compareTo(b.created),
            ]) {
              if (c != 0) return c;
            }
            return a.id.compareTo(b.id);
          });
    for (final e in items) {
      final l = max(0, e.start - start), r = min(6, e.end - start);
      final mask = ((1 << (r - l + 1)) - 1) << l;
      final i = lanes.indexWhere((bits) => bits & mask == 0);
      if (i < 0) {
        for (int j = l; j <= r; j++) {
          hidden[j]++;
        }
      } else {
        lanes[i] |= mask;
        segments.add((event: e, left: l, right: r, lane: i));
      }
    }
  }
}
