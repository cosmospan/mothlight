import base64
from fixture import APP, Peer, serve, time

url=serve()
agent=Peer([APP,'--agent'])
def run(op,**args):
    response=agent.send(dict(op=op,**args))
    assert 'error' not in response, response
    return response
try:
    assert 'error' in agent.send(dict(op='open',url='file:///'))
    tab=run('open',url=url)['tab']
    snapshot=run('snapshot')
    refs={e['name']:e['ref'] for e in snapshot['nodes']}
    print('Visible nodes',len(refs),flush=True)
    assert 'Hidden' not in refs and 'Private' not in refs
    assert len(run('snapshot',limit=5)['nodes'])==5
    assert run('snapshot',limit=5,offset=5)['nodes'][0]['name']=='Choice 2'
    run('snapshot')
    changed=run('batch',steps=[
        dict(op='fill',ref=refs['Name'],text='Moth'),
        dict(op='click',ref=refs['Save']),
        dict(op='wait',text='Saved Moth',timeout=2000),
        dict(op='snapshot',diff=True)
    ])['results'][-1]
    assert len(changed['changed'])==1, changed
    assert 'Saved Moth' in run('read')['text']
    assert len(run('find',text='Choice 24')['nodes'])==1
    assert base64.b64decode(run('screenshot')['png']).startswith(b'\x89PNG')
    assert 'error' in agent.send(dict(op='click',ref=refs['Save']))
    print('PASS snapshot, paging, filtered refs, batch, diff, wait, read, screenshot',flush=True)
    second=None
    for i in range(11):
        n=run('new')['tab']
        second=second or n
        run('open',url=url+'?page='+str(i))
    for _ in range(40):
        stats=run('stats')
        if stats['retainedViews']<=stats['budget'] and stats['live']<=stats['budget']:break
        time.sleep(0.05)
    print('12-tab test',stats,flush=True)
    assert stats['retainedViews']<=stats['budget'] and stats['sleeping']==12-stats['budget']
    assert not run('tabs')['tabs'][0]['sleeping']
    assert run('select',tab=second)['url'].endswith('?page=0')
    assert 'Reading list' in run('read')['text']
    run('select',tab=tab)
    assert 'Saved Moth' in run('read')['text']
    print('PASS tab release, restore and edited-page protection')
finally:
    agent.close()
