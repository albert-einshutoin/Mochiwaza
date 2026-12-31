// Appended to the E3 scanner in memory. The caller owns all buffers during this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn extract_rows(bytes: *const u8, length: u32, pairs: *const u32,
                                     count: u32, scan: u32, result: *mut u32) -> i32 {
    if count > 64 || length > 1048576 || scan > 1 ||
       bytes.is_null() || pairs.is_null() || result.is_null() {
        return -1;
    }
    // Swift lends length bytes, count pairs and nine disjoint result words.
    let data = unsafe { std::slice::from_raw_parts(bytes, length as usize) };
    let meta = unsafe { std::slice::from_raw_parts(pairs, 2 * count as usize) };
    let out = unsafe { std::slice::from_raw_parts_mut(result, 9) };
    let mut pages = Vec::with_capacity(count as usize);
    let mut start = 0;
    for pair in meta.chunks_exact(2) {
        let end = start + pair[1] as usize;
        let Some(chunk) = data.get(start..end) else { return -1 };
        let Ok(text) = std::str::from_utf8(chunk) else { return -1 };
        pages.push((pair[0] as usize, text.chars().collect::<Vec<char>>()));
        start = end;
    }
    if start != data.len() { return -1; }
    for (row, field) in out.chunks_exact_mut(3).zip(extract(&pages, scan != 0)) {
        let record = if field.conflict {
            [0, 3, 0]
        } else if field.bad {
            [0, 2, 0]
        } else if let Some((p,s,v)) = field.first {
            [p as u32, s as u32, (s+v.len()) as u32]
        } else {
            [0, 1, 0]
        };
        row.copy_from_slice(&record);
    }
    0
}
