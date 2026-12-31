"""Extract only non-personal calendar features from two pinned public snapshots."""
from datetime import datetime
from hashlib import sha256
import json
from pathlib import Path
import re
import sys

URLS = {
    'fed': 'https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm',
    'nhs': 'https://www.penninecare.nhs.uk/boardmeetings',
}
HASHES = {
    'fed': '4b9c2f3a03e74b38cea084757f0f09a495c6bc670b0c0860d8f555a1ec9e7af9',
    'nhs': 'e0e885b7e7cbd8c7b205727e326b263f9c7447f5d6844b504a7c192a2c3b082d',
}


def fed(soup):
    for row in soup.select('div.fomc-meeting'):
        year = row.find_previous('h4').get_text(strip=True)[:4]
        if not '2021' <= year <= '2026':
            continue
        span = row.select_one('.fomc-meeting__date').get_text(strip=True)
        days = re.fullmatch(r'(\d+)-(\d+)\*?', span)
        if not days:  # Unscheduled event, outside the regular two-day series.
            continue
        month = row.select_one('.fomc-meeting__month').get_text(strip=True)
        def calendar(m, d):
            return datetime.strptime(f'{year} {m[:3]} {d}', '%Y %b %d').date()
        first = calendar(month.split('/')[0], days[1])
        last = calendar(month.split('/')[-1], days[2])
        links = [a['href'] for a in row.select('a[href]')]
        statement, = [s for s in links if re.search(r'/monetary\d{8}a\.htm$', s)]
        minutes, = [s for s in links if re.search(r'/fomcminutes\d{8}\.htm$', s)]
        key = re.search(r'\d{8}', minutes)[0]
        assert key in statement and key == last.strftime('%Y%m%d') and (last-first).days == 1
        released = re.search(r'\(Released (.*?)\)', row.get_text(' ', strip=True))[1]
        published = datetime.strptime(released, '%B %d, %Y').date()
        assert published > last
        yield [str(first), last.strftime('%d %B %Y'), key, str(published)]


def nhs(soup):
    for table in soup.select('table'):
        rows = table.select('tr')
        titles = [x.get_text(strip=True) for x in rows[0].select('th,td')]
        assert titles[:2] in (['Meeting Date', 'Time'], ['Meeting date', 'Time'])
        assert titles[2:4] == ['Agenda', 'Minutes']
        for row in rows[1:]:
            cells = row.select('th,td')
            assert len(cells) == len(titles)
            day, hour = [x.get_text(strip=True) for x in cells[:2]]
            parsed = datetime.strptime(day, '%A %d %B %Y')
            if not 2024 <= parsed.year <= 2026:
                continue
            assert parsed.strftime('%A') == day.split()[0] and hour == '1pm'
            # Agenda links sometimes omit the year. Use it from the calendar only in that case.
            agenda = cells[2].get_text(' ', strip=True)
            assert agenda.startswith(day.split(' ', 1)[1].removesuffix(' ' + str(parsed.year)) + ' ')
            yield [titles[0], day, hour, bool(cells[3].select('a[href]'))]


def snapshot(directory):
    import bs4
    for name, reader, size in [('fed', fed, 48), ('nhs', nhs, 23)]:
        data = (directory/name).read_bytes()
        if sha256(data).hexdigest() != HASHES[name]:
            raise ValueError(f'{name} has changed, use the frozen features or review a new snapshot')
        rows = list(reader(bs4.BeautifulSoup(data, 'html.parser')))
        assert len(rows) == size and len(set(r[1] for r in rows)) == size
        yield name, rows


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('enable assertions')
    for key, rows in snapshot(Path(sys.argv[1])):
        for row in rows:
            print(json.dumps([key, *row], separators=(',', ':')))
