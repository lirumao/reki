"""Regenerate festival dates in assets/holidays/cn.json for 2000-2100."""

import argparse
import calendar
import datetime as dt
import json
from pathlib import Path

from lunar_python import Lunar

START_YEAR = 2000
END_YEAR = 2100

# Display order when several festivals share a date.
ORDER = [
    "元旦",
    "除夕",
    "春节",
    "元宵节",
    "清明节",
    "劳动节",
    "端午节",
    "七夕节",
    "中秋节",
    "国庆节",
    "重阳节",
    "腊八节",
    "情人节",
    "妇女节",
    "植树节",
    "愚人节",
    "青年节",
    "母亲节",
    "儿童节",
    "父亲节",
    "建党节",
    "建军节",
    "教师节",
    "感恩节",
    "万圣节",
    "平安夜",
    "圣诞节",
]
RANK = {name: i for i, name in enumerate(ORDER)}


def add(events, date, name):
    if not (START_YEAR <= date.year <= END_YEAR):
        return
    events.setdefault(date.isoformat(), []).append(name)


def nth_weekday(year, month, weekday, n):
    first = dt.date(year, month, 1)
    offset = (weekday - first.weekday()) % 7
    return first + dt.timedelta(days=offset + 7 * (n - 1))


def build_festivals():
    events = {}

    for year in range(START_YEAR, END_YEAR + 1):
        for month, day, name in [
            (1, 1, "元旦"),
            (2, 14, "情人节"),
            (3, 8, "妇女节"),
            (3, 12, "植树节"),
            (4, 1, "愚人节"),
            (5, 1, "劳动节"),
            (5, 4, "青年节"),
            (6, 1, "儿童节"),
            (7, 1, "建党节"),
            (8, 1, "建军节"),
            (9, 10, "教师节"),
            (10, 1, "国庆节"),
            (10, 31, "万圣节"),
            (12, 24, "平安夜"),
            (12, 25, "圣诞节"),
        ]:
            add(events, dt.date(year, month, day), name)
        add(events, nth_weekday(year, 5, calendar.SUNDAY, 2), "母亲节")
        add(events, nth_weekday(year, 6, calendar.SUNDAY, 3), "父亲节")
        add(events, nth_weekday(year, 11, calendar.THURSDAY, 4), "感恩节")
        qingming = Lunar.fromYmd(year, 1, 1).getJieQiTable()["清明"]
        add(events, dt.date.fromisoformat(qingming.toYmd()), "清明节")

    for lunar_year in range(START_YEAR - 1, END_YEAR + 1):
        for month, day, name in [
            (1, 1, "春节"),
            (1, 15, "元宵节"),
            (5, 5, "端午节"),
            (7, 7, "七夕节"),
            (8, 15, "中秋节"),
            (9, 9, "重阳节"),
            (12, 8, "腊八节"),
        ]:
            solar = Lunar.fromYmd(lunar_year, month, day).getSolar()
            add(events, dt.date.fromisoformat(solar.toYmd()), name)
        new_year = Lunar.fromYmd(lunar_year, 1, 1).getSolar()
        eve = dt.date.fromisoformat(new_year.toYmd()) - dt.timedelta(days=1)
        add(events, eve, "除夕")

    return {
        date: sorted(set(names), key=RANK.__getitem__)
        for date, names in sorted(events.items())
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--output",
        type=Path,
        default=Path("assets/holidays/cn.json"),
    )
    parser.add_argument(
        "--date",
        default=dt.date.today().isoformat(),
        help="dataDate recorded in the output file",
    )
    args = parser.parse_args()
    dt.date.fromisoformat(args.date)

    existing = json.loads(args.output.read_text(encoding="utf-8"))
    output = {
        "dataDate": args.date,
        "festivals": build_festivals(),
        "breaks": existing.get("breaks", []),
        "work": existing.get("work", []),
        "sources": existing.get("sources", []),
    }
    args.output.write_text(
        json.dumps(output, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
