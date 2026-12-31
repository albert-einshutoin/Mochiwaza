"""Local, review-only OCR for a bounded schedule region. Never emit v1 dates."""
import re

import numpy as np
from PIL import ImageOps
from tesserocr import PyTessBaseAPI


def segments(bits, minimum=1):
    hits = np.flatnonzero(bits)
    return [(int(g[0]), int(g[-1])+1)
            for g in np.split(hits, np.flatnonzero(np.diff(hits) > 1)+1) if len(g) >= minimum]


def recognize(api, crop, scale, pad):
    scaled = crop.resize((crop.width * scale, crop.height * scale))
    api.SetImage(ImageOps.expand(scaled, border=pad, fill=255))
    return api.GetUTF8Text()


def read_grid(image, api, mode):
    """Only five-column ruled calendars. Merges stay explicit, with no copied values."""
    gray = np.asarray(image)
    ink = gray < 155

    def rules(axis):
        return [round((a+b-1)/2) for a, b in segments(ink.mean(axis=axis) > .48)]

    xs, ys = rules(0), rules(1)
    if len(xs) != 6 or not 3 <= len(ys) <= 65 or any(
            not 12 <= b-a <= limit for lines, limit in [(xs, 700), (ys, 180)]
            for a, b in zip(lines, lines[1:])):
        return [], 'unsupported-grid'
    cells = []
    for row, (t, b) in enumerate(zip(ys, ys[1:])):
        borders = [ink[t+3:b-3, max(0, x-2):x+3].any(axis=1).mean() for x in xs]
        if min(borders[0], borders[-1]) < .7 or any(.45 < r < .7 for r in borders):
            return [], 'unclear-rule'
        indices = [i for i, r in enumerate(borders) if r >= .7]
        for i, j in zip(indices, indices[1:]):
            if i == 4:
                continue  # Exclude notes.
            l, r = xs[i], xs[j]
            field = ('month', 'day', 'weekday', 'agenda')[i] if i+1 == j else 'merged'
            box = l+2, t+2, r-2, b-2
            text = ''
            if field != 'merged':
                crop = image.crop(box)
                blank = np.count_nonzero(gray[t+3:b-3, l+3:r-3] < 120) <= 5
                if mode in ('psm6', 'psm7') or not blank:
                    if mode == 'cells':
                        api.SetPageSegMode(6 if field == 'agenda' else 7)
                        text = recognize(api, ImageOps.autocontrast(crop), 3, 12)
                    else:
                        text = recognize(api, crop, 2, 0)
            cells.append(dict(row=row, columns=[i, j], field=field, box=box, text=text))
    header = [''.join(c['text'].split()) for c in cells if c['row'] == 0]
    status = 'schedule' if header == ['月', '日', '曜', '日程'] else 'unknown-header'
    return cells, status


def agreed_number(readings, limit, minimum_digits):
    """Preserve one actual OCR string. A strong disagreement blocks the hint."""
    values = {raw.strip(): raw for raw, confidence in readings
              if confidence >= 50 and len(raw.strip()) >= minimum_digits}
    if len(values) != 1:
        return None
    value, raw = next(iter(values.items()))
    if re.fullmatch('[0-9]{1,2}', value) and 1 <= int(value) <= limit:
        return raw
    return None


def read_columns(image, api, digits, mode):
    ink = np.asarray(image) < 120
    columns = segments(ink.any(axis=0), 10)
    if not 1 <= len(columns) <= 64:
        return [], 'unsupported-columns'
    cells = []
    for i, (l, r) in enumerate(reversed(columns)):
        runs = segments(ink[:, l:r].any(axis=1), 9)
        if len(runs) > 24 or r-l > 64:
            return [], 'unsupported-column'
        if digits is None:
            box = l, 0, r, image.height
            cells.append(dict(column=i, field='column', box=box,
                              text=recognize(api, image.crop(box), 2, 14)))
            continue
        for (t, b), (s, u) in zip(runs, runs[1:]):
            # A month or range mark can touch the digits. Require the unit below
            # to still be independently legible and retain only the measured half.
            if mode in ('pairs', 'checked') and b-t >= 30 and 1.7 <= (b-t)/(u-s) <= 2.3:
                t = (t+b+1)//2
            glyph = image.crop((l, t, r, b))
            if mode == 'checked':
                # Check adjacency before considering a number. Keep the original
                # frame, even when the word recognizer trims horizontal margins.
                if s-b > (u-s)/2 or not .5 <= (b-t)/(u-s) <= 1.5:
                    continue
                suffix = recognize(api, image.crop((l, s, r, u)), 3, 14)
                if suffix.strip() not in ('月', '日') or api.MeanTextConf() < 50:
                    continue
                mask = np.asarray(glyph) < 150
                parts = segments(mask.any(axis=0))
                if not 1 <= len(parts) <= 2:
                    continue
                tight = glyph.crop((parts[0][0], 0, parts[-1][1], glyph.height))
                # Two separated ink bands cannot be supported by a one-digit
                # result. Touching digits may still occupy a single band.
                views = [(7, glyph, 3, 14), (8, tight, 2, 8)]
                if len(parts) == 2:
                    views.append((8, glyph, 2, 8))
                readings = []
                for psm, patch, scale, pad in views:
                    digits.SetPageSegMode(psm)
                    readings.append((recognize(digits, patch, scale, pad), digits.MeanTextConf()))
                number = agreed_number(readings, 31 if suffix.strip() == '日' else 12, len(parts))
                if number is None:
                    continue
            else:
                number = recognize(digits, glyph, 3, 14)
                if digits.MeanTextConf() < 50 or not re.fullmatch('[0-9]{1,2}', number.strip()):
                    continue
                suffix = recognize(api, image.crop((l, s, r, u)), 3, 14)
            if suffix.strip() in ('月', '日'):
                cells.append(dict(column=i, field='month' if suffix.strip() == '月' else 'day',
                                  box=(l, t, r, b), text=number, suffix=suffix, suffixBox=(l, s, r, u)))
    return cells, 'vertical'


def transcribe(image, root, mode, region=None):
    if image.width * image.height > 4_000_000 or max(image.size) > 3000:
        raise ValueError('raster budget')
    l, t, r, b = region or (0, 0, *image.size)
    if not (0 <= l < r <= image.width and 0 <= t < b <= image.height):
        raise ValueError('region')
    crop = image.crop((l, t, r, b)).convert('L')
    if mode in ('cells', 'psm6', 'psm7', 'blank-aware'):
        with PyTessBaseAPI(path=str(root), lang='jpn', psm=7 if mode == 'psm7' else 6) as api:
            cells, status = read_grid(crop, api, mode)
    elif mode == 'psm5':
        with PyTessBaseAPI(path=str(root), lang='jpn_vert', psm=5) as api:
            cells, status = read_columns(crop, api, None, mode)
    elif mode in ('glyphs', 'pairs', 'checked'):
        with PyTessBaseAPI(path=str(root), lang='jpn', psm=6) as api, \
             PyTessBaseAPI(path=str(root), lang='eng', psm=7) as digits:
            if not digits.SetVariable('tessedit_char_whitelist', '0123456789'):
                raise ValueError('digit model')
            cells, status = read_columns(crop, api, digits, mode)
    else:
        raise ValueError('mode')
    transcript = ''
    for cell in cells:
        for key in ('box', 'suffixBox'):
            if key in cell:
                x, y, a, z = cell[key]
                cell[key] = [l+x, t+y, l+a, t+z]
        text = cell.pop('text')
        cell['span'] = [len(transcript), len(transcript)+len(text)]
        transcript += text + '\n'
        if 'suffix' in cell:
            text = cell.pop('suffix')
            cell['suffixSpan'] = [len(transcript), len(transcript)+len(text)]
            transcript += text + '\n'
    if len(transcript.encode()) > 1 << 20:
        raise ValueError('OCR budget')
    return dict(reviewOnly=True, layout=status, transcript=transcript, cells=cells)


def days(report):
    """Retain the exact OCR token and its scalar span. Do not complete dates."""
    if report['layout'] not in ('schedule', 'vertical'):
        return
    for c in report['cells']:
        if c.get('row') == 0 or c['field'] not in ('day', 'column'):
            continue
        start, end = c['span']
        raw = report['transcript'][start:end]
        pattern = r'(?<![0-9])([0-9]{1,2})\s*日' if c['field'] == 'column' else r'^\s*([0-9]{1,2})\s*$'
        for m in re.finditer(pattern, raw):
            if 1 <= int(m[1]) <= 31:
                yield dict(day=m[1], box=c['box'], span=[start+m.start(1), start+m.end(1)])
