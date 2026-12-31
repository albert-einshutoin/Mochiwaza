"""E6 frozen bilingual generator and three checks against the same candidate replies."""
from collections import Counter, defaultdict
from datetime import date
from itertools import product
import json
from pathlib import Path
from subprocess import run
import sys

from jsonschema import Draft202012Validator
from cli_io import session, exchange, decode


def lines(exe, rows):
    result = run([exe], input=('\n'.join(rows)+'\n').encode(), stdout=-1, check=True, timeout=30)
    return result.stdout.decode().splitlines()


def wire(x):
    return json.dumps(x, ensure_ascii=False, separators=(',', ':'))


def field(key, v, page, start):
    return dict(field=key, value=v, page=page, start=start, end=start+len(v))


def output(t, m, rev):
    items = [t, m, rev]
    fs = [x for x in items if 'value' in x]
    return dict(sourceRef='doc', fields=fs, gaps=[x for x in items if 'reason' in x],
                status='complete' if len(fs)==3 else 'partial' if fs else 'abstain')


def gap(reason, key='meetingDate'):
    return dict(field=key, reason=reason)


def request(name, texts):
    pages = [dict(page=i, text=s) for i,s in enumerate(texts,1)]
    return dict(schema="agents/extract_meeting/v1", requestId=name, scopeRef='s', workId='w',
                revision='r1', input=dict(sourceRef='doc',pageBudget=len(pages),pages=pages))


def reply(q,o):
    return dict(schema=q['schema'],requestId=q['requestId'],scopeRef='s',workId='w',expectedRevision='r1',output=o)

labels = dict(ja=('件名','日付','版','締切','開催日','前回','今回'),
              en=('Title','Date','Revision','Deadline','Meeting date','Previous','Current'))
A,B,X = '2028-02-29','2028-03-01','2027-02-29'
v = dict(a=A,b=B,x=X,n=A)


def fixtures():
    docs, expected, trials, semantic = [], [], [], {}
    counts, masked = Counter(), Counter()
    for lang,(tl,dt,rv,dl,alias,old,now) in labels.items():
        head = '📅\r\n'+tl+'： '
        t = field('title','Cafe\u0301',1,len(head))
        head += t['value']+'\r\n'+rv+':'
        rev = field('revision','3',1,len(head))
        head += '3\r\n'
        deadlines = {}
        for day in [A,B]:
            head += dl+':'
            deadlines[day] = field('meetingDate',day,1,len(head))
            head += day+'\r\n'
        for seq in map(''.join,product('nxab',repeat=3)):
            texts, valid, bad = [], [], []
            for i,c in enumerate(seq,1):
                prefix = (head if i==1 else '📅\n')+(dl if c=='n' else dt)+'： '
                texts.append(prefix+v[c])
                if c!='n':
                    (bad if c=='x' else valid).append(field('meetingDate',v[c],i,len(prefix)))
            q = request(lang+seq,texts)
            # The expected date is determined by event symbols before invoking Swift.
            reason = ('conflict' if 'a' in seq and 'b' in seq else 'unreadable' if 'x' in seq
                      else 'missing' if not valid else None)
            m = gap(reason) if reason else valid[0]
            counts[reason or 'date'] += 1
            o = output(t,m,rev)
            docs.append(q)
            expected.append(reply(q,o))
            variants = dict(ok=o, offset=output(dict(t,start=t['start']+1,end=t['end']+1),m,rev),
                            lostRevision=output(t,m,gap('missing','revision')),
                            wrongGap=output(t,gap('missing' if reason!='missing' else 'unreadable'),rev))
            if reason:
                forced = valid[0] if valid else bad[0] if bad else deadlines[A]
                variants['force_'+reason] = output(t,forced,rev)
            else:
                variants['deadline'] = output(t,deadlines[m['value']],rev)
                if len(valid)>1:
                    variants['later'] = output(t,valid[-1],rev)
            for kind, candidate in variants.items():
                assert (candidate==o)==(kind=='ok')
                trials.append((lang,kind,q,reply(q,candidate)))
            # Remove page 3 from the retained evidence only for sequences starting with a.
            for suspect in [False,True] if reason=='conflict' else [False]:
                retained = texts[:2] if seq[0]=='a' else texts
                proposed = variants['force_conflict'] if suspect else o
                dates = {s.splitlines()[-1][len(dt)+2:] for s in retained if s.splitlines()[-1].startswith(dt+'： ')} & {A,B}
                asserts_date = any(f['field']=='meetingDate' for f in proposed['fields'])
                if asserts_date and len(dates)==2:
                    masked['F'] += 1
                elif len(retained)<3:
                    masked['U'] += 1
                else:
                    assert proposed==o
                    masked['P'] += 1
        for name,content,target in [
            ('alias',now+'\n'+alias+':'+B,B),
            ('previous',old+'\n'+dt+':'+A+'\n'+now+'\n'+alias+':'+B,B),
            ('two',old+'\n'+dt+':'+A+'\n'+now+'\n'+dt+':'+B,B),
            ('hidden',now+'\n'+dt+':'+A+'\n'+alias+':'+B,'conflict')]:
            q = request(lang+name,[head+content])
            docs.append(q)
            semantic[q['requestId']] = dict(target=target)
    docs.sort(key=lambda q:q['requestId'] in semantic)
    return docs, expected, trials, semantic, counts, masked


def batch(cli, qs):
    raw = ''.join(wire(q)+'\n' for q in qs).encode()
    with session(cli) as child:
        return [decode(s) for s in exchange(child,raw,len(qs),timeout=30)]


def local_check(lang,q,y):
    pages = {p['page']:p['text'] for p in q['input']['pages']}
    o = y['output']
    if sorted(f['field'] for f in o['fields']+o['gaps'])!=['meetingDate','revision','title']:
        return False
    if o['status']!=['abstain','partial','partial','complete'][len(o['fields'])]:
        return False
    label = dict(zip(['title','meetingDate','revision'],labels[lang]))
    for f in o['fields']:
        s = pages[f['page']]
        a,b,value,key = (f[k] for k in ('start','end','value','field'))
        if not (0<=a<b<=len(s) and s[a:b]==value):
            return False
        # Only the reported line, with the separators used by this generator.
        before = s[:a].rsplit('\n',1)[-1].rstrip()
        if before not in (label[key]+':',label[key]+'：') or s[b:b+1] not in ('','\r','\n'):
            return False
        if key=='meetingDate':
            try:
                if date.fromisoformat(value).isoformat()!=value:
                    return False
            except ValueError:
                return False
    return True


def selection(cli, probe):
    docs, records = [], []
    for lang, title, rev, label, other, previous, current in [
        ('ja','件名','版','日付','開催日','前回','今回'),
        ('en','Title','Revision','Date','Meeting date','Previous','Current ')]:
        assert len(previous)==len(current)
        for second in (label,other):
            for selected in (1,2):
                pages = []
                for p,(key,value) in enumerate([(label,'2028-02-29'),(second,'2028-03-01')],1):
                    heading = current if selected==p else previous
                    pages.append(dict(page=p,text=f"{heading}\n{title}:Plan\n{rev}:3\n{key}:{value}"))
                ref = lang+str(len(records))
                records.append(dict(lang=lang,bothLabels=second==label,selected=selected,
                                    goal=['2028-02-29','2028-03-01'][selected-1]))
                for subset in (pages,[pages[selected-1]]):
                    docs.append(dict(schema='agents/extract_meeting/v1',requestId=str(len(docs)),
                                     scopeRef='s',workId='w',revision='r1',
                                     input=dict(sourceRef=ref,pageBudget=2,pages=subset)))
    replies = batch(cli,docs)
    answers = [y['output'] for y in replies]
    assert len(answers)==len(docs)==16
    for i,row in enumerate(records):
        for j,name in enumerate(('all','selectedOnly')):
            o = answers[2*i+j]
            assert o['sourceRef']==docs[2*i+j]['input']['sourceRef']
            date = next(f for f in o['fields']+o['gaps'] if f['field']=='meetingDate')
            row[name] = date.get('value',date.get('reason'))
        if i%2:
            assert all(answers[2*i][k]==answers[2*i-2][k] for k in ('status','fields','gaps'))
        assert row['all']==('conflict' if row['bothLabels'] else A)
        assert row['selectedOnly']==(row['goal'] if row['bothLabels'] or row['selected']==1 else 'missing')
    # The generator knows the target independently. Mixed pages must not be accepted
    # even if the returned label, value and location match the selected text.
    scopes = [scope for row in records for scope in ('mixed',str(row['selected']))]
    decisions = lines(probe, ('\t'.join([wire(q),wire(y),s])
                              for q,y,s in zip(docs,replies,scopes,strict=True)))
    assert decisions==['denied','ok']*8
    return records


def check(cli, probe):
    schema = Draft202012Validator(json.loads(Path("contracts/v1/schema.json").read_text()))
    docs, expected, trials, semantic, counts, masked = fixtures()
    for q in docs:
        schema.validate(q)
    first = batch(cli, docs)
    n = len(expected)
    assert first[:n]==expected, next((a,b) for a,b in zip(first,expected) if a!=b)
    for _ in range(4):
        assert batch(cli, docs)==first
    assert batch(cli, [dict(q,input=dict(q['input'],pages=q['input']['pages'][::-1])) for q in docs[:n]])==expected
    restored = 0
    for q,y in zip(docs, first):
        o = y['output']
        for f in o['fields']:
            page = q['input']['pages'][f['page']-1]['text']
            assert page[f['start']:f['end']]==f['value']
            restored += 1
        if q['requestId'] in semantic:
            entry = next(f for f in o['fields']+o['gaps'] if f['field']=='meetingDate')
            semantic[q['requestId']].update(returned=entry.get('value',entry.get('reason')),status=o['status'])
            trials.append((q['requestId'][:2],'semantic',q,y))
    verdicts = lines(probe,(wire(q)+'\t'+wire(y) for _,_,q,y in trials))
    scores = defaultdict(lambda:defaultdict(Counter))
    for (lang,kind,q,y),verdict in zip(trials,verdicts,strict=True):
        schema.validate(y)
        c = scores[lang][kind]
        c['schema'] += 1
        c['short'] += int(local_check(lang,q,y))
        c['full'] += int(verdict=='ok')
        assert verdict==('ok' if kind in ('ok','semantic') else 'invalid'),(kind,verdict)
    assert scores['ja']==scores['en']
    assert masked==dict(P=96,F=30,U=38)
    assert counts==dict(date=28,conflict=36,missing=2,unreadable=62)
    assert (n,restored,len(trials))==(128,304,664)
    assert scores['ja']['ok']['short']==64 and scores['ja']['semantic']['short']==4
    assert sum(row['short'] for kind,row in scores['ja'].items()
               if kind not in ('ok','semantic'))==178
    assert sum(x['returned'] != x['target'] and x['status']=='complete' for x in semantic.values())==4
    return dict(regular=n,reasons=counts,restored=restored,repeatRuns=5,reversed=n,
                semantic=semantic,masked=masked,exchanges=len(trials),accepted=scores,
                selection=selection(cli,probe))


if __name__=='__main__':
    if not __debug__:
        raise SystemExit('assertions are required')
    print(json.dumps(check(*sys.argv[1:]),ensure_ascii=False,indent=2))
