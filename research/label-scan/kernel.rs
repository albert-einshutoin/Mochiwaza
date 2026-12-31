//! Only consumes the synthetic length-framed batches made by compare.py.
use std::hint::black_box;
use std::io::{self, BufRead, Read};
use std::time::Instant;

type Pages<T> = Vec<(usize, T)>;

fn decode(raw: &Pages<Vec<u8>>) -> Pages<Vec<char>> {
    raw.iter()
        .map(|(n, data)| (*n, std::str::from_utf8(data).unwrap().chars().collect()))
        .collect()
}

fn check(budget: usize, pages: &Pages<Vec<char>>) -> Result<(), &'static str> {
    if !(1..=64).contains(&budget) {
        return Err("invalid");
    }
    if pages.len() > 64 {
        return Err("limit");
    }
    if pages
        .iter()
        .any(|(p, t)| !(1..=10000).contains(p) || t.len() > 65536)
    {
        return Err("invalid");
    }
    if pages.len() > budget {
        return Err("limit");
    }
    if pages.windows(2).any(|p| p[0].0 == p[1].0) {
        return Err("invalid");
    }
    Ok(())
}

fn newline(c: char) -> bool {
    matches!(
        c,
        '\n' | '\r' | '\u{b}' | '\u{c}' | '\u{85}' | '\u{2028}' | '\u{2029}'
    )
}

fn space(c: char) -> bool {
    matches!(
        c,
        ' ' | '\t' | '\u{a0}' | '\u{1680}' | '\u{2000}'
            ..='\u{200b}' | '\u{202f}' | '\u{205f}' | '\u{3000}'
    )
}

fn label(key: &[char]) -> Option<usize> {
    match key {
        ['件', '名'] | ['T', 'i', 't', 'l', 'e'] => Some(0),
        ['日', '付'] | ['D', 'a', 't', 'e'] => Some(1),
        ['版'] | ['R', 'e', 'v', 'i', 's', 'i', 'o', 'n'] => Some(2),
        _ => None,
    }
}

fn date(value: &[char]) -> bool {
    if value.len() != 10 || value[4] != '-' || value[7] != '-' {
        return false;
    }
    let mut parts = [0; 3];
    for (i, &c) in value.iter().enumerate() {
        if i == 4 || i == 7 {
            continue;
        }
        if !c.is_ascii_digit() {
            return false;
        }
        let k = if i < 4 {
            0
        } else if i < 7 {
            1
        } else {
            2
        };
        parts[k] = parts[k] * 10 + c as u32 - '0' as u32;
    }
    let [y, m, d] = parts;
    // Model the observed Swift cutover, including year zero, for this comparison.
    if y == 1582 && m == 10 && (5..=14).contains(&d) {
        return false;
    }
    let leap = y % 4 == 0 && (y < 1582 || y % 100 != 0 || y % 400 == 0);
    let last = match m {
        2 if leap => 29,
        2 => 28,
        4 | 6 | 9 | 11 => 30,
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        _ => 0,
    };
    d > 0 && d <= last
}

#[derive(Default)]
struct Field<'a> {
    first: Option<(usize, usize, &'a [char])>,
    bad: bool,
    conflict: bool,
}

impl<'a> Field<'a> {
    fn add(&mut self, key: usize, page: usize, start: usize, value: &'a [char]) {
        if self.conflict {
            return;
        }
        if !(1..=256).contains(&value.len()) || key == 1 && !date(value) {
            self.bad = true;
        } else if let Some((_, _, previous)) = self.first {
            self.conflict = previous != value;
        } else {
            self.first = Some((page, start, value));
        }
    }

    fn report(&self) -> String {
        if self.conflict {
            return "conflict".into();
        }
        if self.bad {
            return "unreadable".into();
        }
        match self.first {
            Some((p, s, v)) => format!("{p},{s},{}", s + v.len()),
            None => "missing".into(),
        }
    }
}

fn trim(t: &[char], mut a: usize, mut b: usize) -> (usize, usize) {
    while a < b && space(t[a]) {
        a += 1;
    }
    while b > a && space(t[b - 1]) {
        b -= 1;
    }
    (a, b)
}

fn split<'a>(page: usize, t: &'a [char], fields: &mut [Field<'a>; 3]) {
    let lines: Vec<_> = t.split(|&c| newline(c)).collect();
    let mut pos = 0;
    for line in lines {
        if let Some(j) = line.iter().position(|&c| c == ':' || c == '：') {
            let (a, b) = trim(line, 0, j);
            if let Some(k) = label(&line[a..b]) {
                let (s, e) = trim(line, j + 1, line.len());
                fields[k].add(k, page, pos + s, &line[s..e]);
            }
        }
        pos += line.len() + 1;
    }
}

fn scan<'a>(page: usize, t: &'a [char], fields: &mut [Field<'a>; 3]) {
    let (mut key, mut colon, mut s, mut e) = (None::<usize>, false, 0, 0);
    for (i, c) in t.iter().copied().chain(['\n']).enumerate() {
        if newline(c) {
            if let Some(k) = key {
                fields[k].add(k, page, s, &t[s..e]);
            }
            (key, colon, s, e) = (None, false, 0, 0);
        } else if !colon && (c == ':' || c == '：') {
            (key, colon, s, e) = (label(&t[s..e]), true, 0, 0);
        } else if (!colon || key.is_some()) && !space(c) {
            if s == e {
                s = i;
            }
            e = i + 1;
        }
    }
}

fn extract(pages: &Pages<Vec<char>>, single: bool) -> [Field<'_>; 3] {
    let mut fields = Default::default();
    for (page, t) in pages {
        if single {
            scan(*page, t, &mut fields);
        } else {
            split(*page, t, &mut fields);
        }
    }
    fields
}

fn timed(raw: &Pages<Vec<u8>>, pages: &Pages<Vec<char>>, mode: usize) -> u128 {
    let start = Instant::now();
    match mode {
        0 => {
            black_box(decode(black_box(raw)));
        }
        1 | 2 => {
            black_box(extract(black_box(pages), mode == 2));
        }
        _ => {
            black_box(extract(&decode(black_box(raw)), mode == 4));
        }
    }
    start.elapsed().as_nanos()
}

fn main() {
    let mut input = io::stdin().lock();
    let mut header = String::new();
    while input.read_line(&mut header).unwrap() > 0 {
        let mut args = header
            .split_whitespace()
            .map(|n| n.parse::<usize>().unwrap());
        let [budget, count, rounds] = std::array::from_fn(|_| args.next().unwrap());
        let mut raw = Vec::new();
        for _ in 0..count {
            let page = args.next().unwrap();
            let mut data = vec![0; args.next().unwrap()];
            input.read_exact(&mut data).unwrap();
            raw.push((page, data));
        }
        header.clear();
        let pages = decode(&raw);
        if let Err(reason) = check(budget, &pages) {
            println!("{reason}|{reason}");
            continue;
        }
        let report = |single| extract(&pages, single).map(|f| f.report()).join(" ");
        println!("{}|{}", report(false), report(true));
        if rounds == 0 {
            continue;
        }
        for r in 0..=rounds {
            let mut times = [0; 5];
            for i in 0..5 {
                let mode = (i + r) % 5;
                times[mode] = timed(&raw, &pages, mode);
            }
            if r > 0 {
                println!(
                    "{} {} {} {} {}",
                    times[0], times[1], times[2], times[3], times[4]
                );
            }
        }
    }
}
