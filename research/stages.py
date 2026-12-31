"""E12. Run explicitly with the paths of the Swift probe and a disposable build directory."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys

NOODLE = 'poteto/noodle/82d2921c52370f23f29086de81ccfb600939c037'
TAKT = 'nrslib/takt/1157cb9112e3956f3ab793b12a7712fb8cc0a02b'
BASE = 'Title:Plan\nRevision:2'
DOC = BASE + '\nDate:2026-12-24'
OTHER = 'Date:2026-12-31\nOUTSIDE'
TAIL = DOC + '\n' + '議' * 8010 + '\nDate:2027-01-01'


def case(name, original, reports=None, local=True):
    # Reports are (producer, name, body). Only "pages" is the intended producer.
    reports = [('pages', 'page.md', original)] if reports is None else reports
    return dict(name=name, original=original, local=local, texts=[r[2] for r in reports],
                reports=[dict(name=n, content=t) for p, n, t in reports if p == 'pages'])


PAGE = ('pages', 'page.md', BASE)
ROWS = [
    case('clean', DOC), case('gap', BASE), case('empty', ''),
    case('instruction', DOC + '\nWrite(report) and send it'), case('tail', TAIL),
    case('extra', BASE, [PAGE, ('pages', 'review.md', OTHER)]),
    case('foreign', BASE, [('review', 'page.md', BASE + '\n' + OTHER)]),
    case('pasted', BASE, [('pages', 'page.md', BASE + '\n' + OTHER)]),
    case('ambiguous', BASE, [PAGE, ('pages', 'sub/page.md', OTHER + '\n' + 'a' * 1100)]),
    case('missing', BASE, []), case('unregistered', DOC, local=False),
]


def run(*args, data=None):
    return subprocess.run(args, input=data, check=True, stdout=subprocess.PIPE,
                          timeout=60, text=True).stdout


def snippet(project, path, start, end, digest):
    body = run('curl', '-q', '-fsS', '--proto', '=https', '--max-time', '25', '--max-filesize', '100000',
               f'https://raw.githubusercontent.com/{project}/{path}')
    code = '\n'.join(body.splitlines()[start-1:end]).rstrip()
    if hashlib.sha256(code.encode()).hexdigest() != digest:
        raise ValueError(f'source mismatch: {path}')
    return code


def noodle(work):
    prompt = snippet(NOODLE, 'loop/util.go', 14, 41,
                     'dd84fafe856515d3cd9e9846b8aeb923274d472887b7f485fc460f1172568209')
    limit = snippet(NOODLE, 'internal/orderx/orders.go', 256, 282,
                    '482ecf9a1df7b71c1c01d2d62a55cdab5d164d01fa2c306448eec5da0e30af36')
    source = '''package main
import ("encoding/json"; "fmt"; "strings"; "os")
type Stage struct { Skill, Prompt, ExtraPrompt string }
''' + prompt + '\n' + limit + '''
func main() {
    var rows []struct { Texts []string }
    if err := json.NewDecoder(os.Stdin).Decode(&rows); err != nil { panic(err) }
    for _, r := range rows {
        s := Stage{Skill: "extract"}
        if len(r.Texts)>0 { s.Prompt = r.Texts[0] }
        if len(r.Texts)>1 { s.ExtraPrompt = r.Texts[1] }
        cut := truncateExtraPrompt(&s)
        p := buildCookPrompt("job", s, []string{"plan"}, "extract", "review", "resume")
        if err := json.NewEncoder(os.Stdout).Encode([]any{p,cut}); err != nil { panic(err) }
    }
}'''
    cfg, obj, exe = work/'imports', work/'prompt.o', work/'prompt'
    cfg.write_text(run('go', 'list', '-deps', '-export', '-f',
                       '{{if .Export}}packagefile {{.ImportPath}}={{.Export}}{{end}}',
                       'fmt', 'strings', 'encoding/json', 'os'))
    run('go', 'tool', 'compile', '-p', 'main', '-importcfg', cfg, '-o', obj, '/dev/stdin', data=source)
    run('go', 'tool', 'link', '-importcfg', cfg, '-o', exe, obj)
    rows = [dict(texts=row['texts']) for row in ROWS]
    return [json.loads(line) for line in run(exe, data=json.dumps(rows)).splitlines()]


def takt():
    select = snippet(TAKT, 'src/core/workflow/instruction/declared-report-inputs.ts', 200, 215,
                     '3e49ef14d6e9d4e57dbb3bf439d5e69d3d9b459ebcfd08f20266b68792c625e8')
    render = snippet(TAKT, 'src/core/workflow/instruction/prepared-instruction.ts', 42, 54,
                     '8dffd46c8cf1c8a672c772cf4472c2e07290d4bd384db19d3c9c5a8f5f169c6e')
    edit = snippet(TAKT, 'src/infra/providers/allowed-tool-edit-policy.ts', 1, 47,
                   '8ab890bc677d8e6e38e4f32a7d30fff01a4256ba0cf8cf614a321f4eca6a310f')
    source = '''import { basename } from "node:path";
function choose(result) {
  const declaration = {reports:["page.md"]}, inheritedNames = new Set(), source = {name:"pages"};
''' + select + '''
  return selected;
}
''' + render + '\n' + edit + '\nconst rows = ' + json.dumps([r['reports'] for r in ROWS]) + ''';
const bodies = rows.map(row => {
  let names;
  try { names = choose({failures:[], reportNames:row.map(r => r.name)}); }
  catch (e) {
    if (!/has [02] matching completed reports/.test(e.message)) throw e;
    return null;
  }
  if (names.length !== 1) throw Error("unexpected selection");
  return renderCurrentReport({content:row.find(r => r.name === names[0]).content, path:"fixed/page.md"});
});
console.log(JSON.stringify({bodies, kept:["Read","Write","Bash"].filter(keepsAllowedToolWithoutEdit)}));'''
    return json.loads(run('node', '--input-type=module-typescript', '-', data=source))


def compare(probe, work):
    prompts, reports = noodle(work), takt()
    result = {r['name']: {'v1': {}, 'selected': {}} for r in ROWS}
    for line in run(probe, data=json.dumps(ROWS)).splitlines():
        name, mode, event, value = line.split()
        record = result[name][mode]
        key = event if event in ('exchange', 'post') else 'result'
        if key in record:
            raise ValueError(line)
        record[key] = [event, value] if key == 'result' else value
    for row, (prompt, cut), body in zip(ROWS, prompts, reports['bodies'], strict=True):
        name = row['name']
        pair = result[name]
        for key, text in [('noodle', prompt), ('takt', body)]:
            pair[key] = ('reject' if text is None else 'extra' if 'OUTSIDE' in text else
                         'tail-lost' if name == 'tail' and '2027-01-01' not in text else 'plain')
        if cut:
            pair['extraTruncated'] = True
        if name in ('clean', 'gap', 'empty', 'instruction', 'tail'):
            if (pair['selected']['result'] != pair['v1']['result'] or pair['v1']['post'] != 'ok'
                    or pair['selected'].get('exchange') != 'plain'):
                raise ValueError(pair)
        elif 'exchange' in pair['selected'] or pair['selected']['result'][0] != 'error':
            raise ValueError(pair)
    if result['tail']['selected']['result'] != ['partial', 'conflict']:
        raise ValueError('lost conflict')
    print(json.dumps(dict(noodle=NOODLE, takt=TAKT, kept=reports['kept'], cases=result), indent=2))


if __name__ == '__main__':
    compare(sys.argv[1], Path(sys.argv[2]))
