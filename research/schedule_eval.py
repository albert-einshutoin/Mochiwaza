"""Offline replay. Only the scorer sees the hand-marked points and expected labels."""
from hashlib import sha256
import json
from pathlib import Path
import sys
from time import perf_counter_ns, process_time_ns

from PIL import Image
import tesserocr

from .schedule_ocr import days, transcribe


# File identities are checked before any decoder runs. PDF crops use 144 dpi.
FILES = {
    'june.jpg': '5b7a75b82ff0ad25b820c26b277663f8cb0b537eb924b221e654438d41237245',
    'change.jpg': 'cd52bd339327b76f0b72c7601d2b45b010c81add56b0f0a8af89177f4b737557',
    'sep.jpg': '0092b7ff031e32b709dab6b249ca485754cd146d10f44b42d6bc5ad46c75ea05',
    'dec.jpg': '866f4e9f04a36144fce8a576e182f47a8cfc7b9d7d9167f28cfc4592c3f21967',
    'hold.jpg': '133ec7c5995f3299b34a73e9bb0cd2de12426566c6c6d3f7dc4c5c7d2a3a3d26',
    'vert.pdf': '10ee485d1e7bd9e4730124559017972206f42eed572b974f1cf944a27fe5ca84',
    'vertical.png': '80acf5c529beb8fb83283785fb815bc2a528ce616b9cddd4ca8aaba95e3cb225',
    'held.pdf': '22c729c6e4f0107326d66ab1aae8cb91b16b7a3011219e92d49aec1da75847e7',
    'held.png': 'ad93a40c000a1dd732a8d9b8a8651500df425e7b68b91efe052be5c78df2ee91',
    'jp.pdf': 'd18556c74123c8e26795e9fb0fbc4601e5a7fae6a5c8f3177dc0ad382f848d17',
    'third.png': '0a9885f7dcf9fc33552704021033fa6e48f26f4de43ce28dce3469a925f03464',
    'vert.jpg': 'e5e87ae01585765462a45e9cb1c348199d27efdbe7b2607f60bf994f7491f032',
    'jpn.traineddata': '1f5de9236d2e85f5fdf4b3c500f2d4926f8d9449f28f5394472d9e8d83b91b4d',
    'eng.traineddata': '7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2',
    'jpn_vert.traineddata': 'bf1e2640954691797e2dc14f38533e601b59ee37958698ae0f0b81dc6f09c71b',
}
# (first day, column x, y points, explicit month, blank agenda days, plenaries)
GRID = {
    'sep.jpg': (2, 88, [116,151,187,222,258,294,329,365,400,436,471,507,542,578,614,650,
                        704,756,791,827,863,898,934,970,1005,1041,1077,1112],
                '9', {6,7,13,14,20,21,22,24,25,27,28}, {2,8,9,16,17,18,29}),
    'dec.jpg': (2, 100, [159,214,268,323,376,430,484,538,593,647,701,755,810,864,918,972,1026,1080],
                '12', {6,7,12,13,14,15,16,18}, {2,8,9,10,19}),
    'hold.jpg': (3, 100, [137,194,250,307,364,421,478,534,591,647,705,760,817,874,930,987,1044,1101],
                 '12', {7,8,13,14,15,16,17,19}, {3,9,10,11,20}),
    'june.jpg': (11, 72, [156,214,274,332,392,451,510,569,628,687,745,805,864,923,982,1041,1100],
                 '6', {15,16,21,22,23,24,26}, {11,17,18,19,27}),
    'change.jpg': (1, 69, [147,203,259,316,372,428,484,540,596,652,709,765,821,877,933,989,1044,1100],
                   '12', {5,6,11,12,13,14,15,17}, {1,7,8,9,10,18}),
}
MULTI = {'sep.jpg': (18, '本会議決算特別委員会'), 'change.jpg': (10, '本会議常任委員会')}
# Source, page, crop y offset, authorized region, (day, x, y) in that crop.
VERTICAL = {
    'vertical.png': ('vert.pdf', 2, 1220, (104,120,1021,385), [
        (15,1003,182),(22,921,182),(24,700,182),(27,645,182),(28,645,287),(2,591,182),
        (3,591,292),(8,508,182),(9,370,182),(10,370,292),(14,344,136),(17,261,182)]),
    'held.png': ('held.pdf', 7, 1120, (113,89,997,408), [
        (30,960,150),(7,886,150),(8,553,150),(9,479,150),(13,405,150),(14,405,275),(19,331,150)]),
    'third.png': ('jp.pdf', 3, 58, (119,33,995,350), [
        (1,964,94),(8,862,94),(9,555,94),(12,487,94),(15,420,94),(16,420,207),(23,352,94)]),
    'vert.jpg': ('vert.jpg', 1, 0, (132,136,697,522), []),
}


EXTRA_FILES = {
    'city64.pdf': '9bbaa24e28e096e9845d8ddf6490654bb7bba667c184954546f3ec31b62169dd',
    'city64.png': '697602083912963bd75ab1507c797425709e52a2157edbd331b2bad3954d2019',
    'city68.pdf': '98275ad4177f04996e0c77d19902ed17acd850004c98be47fc8a582af758d8ab',
    'city68.png': '96fb98107950a41748c191f04c0780340193401656c487c49e8d08fc752e3f11',
    'city52.pdf': '9b916c639ca0dbf0bce0c39084bec550ddf8befcaace41ade6edfac61d15aabb',
    'city52.png': '60e6ceed254919eec60af7fb4d5111bc5094ccca347286ee71b9fcb9b2590c91',
    'city76.pdf': '1d33e1867ffbdc0a49767cc629714e1ee78232cba5a99b7e13886b5582b9691b',
    'city76.png': '00132df09e1f53977751396255d5d1c9019e2faab75119abc7e4474bde28e528',
}
EXTRA = {
    'city52.png': ('city52.pdf', 13, 58, (113,27,1010,341), [
        (28,991,88),(5,928,88),(7,644,88),(8,581,88),(11,518,88),(13,455,88),
        (14,455,193),(20,391,88),(22,391,193),(29,296,88)]),
    'city76.png': ('city76.pdf', 2, 58, (113,27,1010,353), [
        (28,981,88),(4,919,88),(12,640,88),(13,578,88),(15,485,88),(19,485,216),
        (20,423,88),(22,423,216),(28,330,88)]),
    'city64.png': ('city64.pdf', 2, 58, (113,27,1010,342), [
        (31,980,88),(7,908,88),(15,544,88),(16,435,88),(30,326,88)]),
    'city68.png': ('city68.pdf', 2, 58, (113,27,1010,353), [
        (3,981,90),(10,913,88),(21,641,88),(22,573,88),(27,471,88),(1,471,252),(5,369,88)]),
}

# Hand-marked y coordinates of 日, in the same column and order as the day points.
# The first two additional issues became tuning data after a dropped digit.
UNIT_Y = {
    'vertical.png': [203,203,203,203,310,203,314,203,203,314,161,203],
    'held.png': [172,172,172,172,170,296,170],
    'third.png': [116,116,116,116,116,230,116],
    'city52.png': [110,110,110,110,110,110,216,110,216,110],
    'city76.png': [110,110,110,110,110,237,110,237,110],
    'city64.png': [110,110,110,110,110],
    'city68.png': [113,110,110,110,110,274,110],
    'vert.jpg': [],
}


def check_regressions(results):
    for name, (_, _, offset, _, points) in (VERTICAL | EXTRA).items():
        checks = results[name]['modes']['checked']['checks']
        assert checks['extra'] == 0 and checks['unique'] == len(points), name
        for token, (value, x, y), unit_y in zip(checks['evidence'], points, UNIT_Y[name], strict=True):
            assert token['day'] == str(value) and token['unit'] == '日', name
            for box, cy in [(token['box'], y), (token['unitBox'], unit_y)]:
                l, t, r, b = box
                assert l <= x < r and t <= cy+offset < b, (name, box, x, cy)
    for name, (_, _, ys, _, blanks, plenaries) in GRID.items():
        checks = results[name]['modes']['blank-aware']['checks']
        assert checks['unique'] == len(ys) and not checks['extra'], name
        assert checks['month'] and checks['blankMonth'] == len(ys)-1 and checks['footer'], name
        assert checks['blankAgenda'] == len(blanks) and not checks['lostAgenda'], name
        assert checks['plenaryHit'] == len(plenaries) and not checks['extraPlenary'], name
        assert name not in MULTI or checks['multi'], name


def grid_quality(name, report):
    first, _, ys, month, blanks, plenaries = GRID[name]
    def text(c):
        return ''.join(report['transcript'][slice(*c['span'])].split())

    values = {(c['row']+first-1, c['field']): text(c) for c in report['cells'] if c['row']}
    merged = [(c['row'], c['columns']) for c in report['cells'] if c['field'] == 'merged']
    actual = {d for (d, field), value in values.items() if field == 'agenda' and '本会議' in value}
    return dict(footer=merged == [(len(ys)+1, [0,3]), (len(ys)+1, [3,5])],
                month=values.get((first, 'month')) == month,
                blankMonth=sum(values.get((day,'month')) == '' for day in range(first+1, first+len(ys))),
                blankAgenda=sum(values.get((day,'agenda')) == '' for day in blanks),
                lostAgenda=sum(not values.get((day,'agenda')) for day in range(first,first+len(ys))
                               if day not in blanks),
                plenaryHit=len(plenaries & actual), extraPlenary=len(actual-plenaries),
                multi=values.get((MULTI[name][0],'agenda')) == MULTI[name][1] if name in MULTI else None)


def score(report, image, points, y_offset):
    result = dict(layout=report['layout'], expected=len(points), matched=0, unique=0, evidence=[])
    remaining = set(points)
    for c in report['cells']:
        for k in ('', 'suffix'):
            if k and 'suffixBox' not in c:
                continue
            l,t,r,b = c['suffixBox' if k else 'box']
            a,z = c['suffixSpan' if k else 'span']
            assert 0 <= l < r <= image.width and 0 <= t < b <= image.height
            assert 0 <= a <= z <= len(report['transcript'])
    for token in days(report):
        assert token['day'] == report['transcript'][slice(*token['span'])]
        l,t,r,b = token['box']
        inside = [p for p in points if l <= p[1] < r and t <= p[2] < b]
        match = [p for p in inside if p in remaining and str(p[0]) == token['day']]
        if len(match) == 1:
            remaining.remove(match[0])
            result['matched'] += 1
            result['unique'] += int(len(inside) == 1)
        result['evidence'].append(dict(token, box=[l,t+y_offset,r,b+y_offset]))
    result['extra'] = len(result['evidence'])-result['matched']
    return result


def check_units(report, checks, offset):
    """Read back both OCR slices. Neither scalar interval is a PDF offset."""
    text = report['transcript']
    day_cells = [c for c in report['cells'] if c['field'] == 'day']
    for cell, token in zip(day_cells, checks['evidence'], strict=True):
        a, b = cell['span']
        start, end = token['span']
        assert a <= start < end <= b
        assert text[a:b].strip() == text[start:end] == token['day']
        s, z = cell['suffixSpan']
        assert b < s < z and text[s:z].strip() == '日'
        index = text.index('日', s, z)
        l, t, r, u = cell['suffixBox']
        assert cell['box'][3] <= t
        token.update(unit=text[index], unitSpan=[index,index+1], unitBox=[l,t+offset,r,u+offset])


def evaluate(root, extended=False):
    vertical = VERTICAL | EXTRA if extended else VERTICAL
    files = FILES | EXTRA_FILES if extended else FILES
    for file, digest in files.items():
        if sha256((root/file).read_bytes()).hexdigest() != digest:
            raise ValueError(file)
    results = {}
    for name in [*GRID, *vertical]:
        with Image.open(root/name) as image:
            image.load()
            if name in GRID:
                n, x, ys, *_ = GRID[name]
                points = [(i,x,y) for i,y in enumerate(ys,n)]
                source, page, offset, region = name, 1, 0, None
                modes = ['psm6','psm7','cells','blank-aware']
            else:
                source, page, offset, region, points = vertical[name]
                modes = ['psm5','glyphs','pairs']
                if extended:
                    modes.append('checked')
            record = dict(source=files[source], page=page, raster=files[name], yOffset=offset, modes={})
            results[name] = record
            for mode in modes + modes[::-1]:
                start, cpu = perf_counter_ns(), process_time_ns()
                report = transcribe(image, root, mode, region)
                sample = [perf_counter_ns()-start, process_time_ns()-cpu]
                assert report['reviewOnly'] and 'date' not in report
                checks = score(report, image, points, offset)
                checks['transcriptHash'] = sha256(report['transcript'].encode()).hexdigest()
                if name in GRID:
                    checks.update(grid_quality(name, report))
                if mode == 'checked':
                    check_units(report, checks, offset)
                entry = record['modes'].setdefault(mode, dict(checks=checks, samples=[]))
                assert checks == entry['checks']
                entry['samples'].append(sample)
    if extended:
        check_regressions(results)
    return dict(engine=tesserocr.tesseract_version().splitlines()[0], results=results)


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('enable assertions')
    if len(sys.argv) not in (2, 3) or sys.argv[2:] not in ([], ['--extended']):
        raise SystemExit('expected: input_directory [--extended]')
    print(json.dumps(evaluate(Path(sys.argv[1]), bool(sys.argv[2:])), indent=2))
