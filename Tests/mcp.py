import json
import statistics
from fixture import APP,Peer,serve,time

url=serve()
p=Peer([APP,'--mcp'])
try:
    tools=p.init()
    assert len(tools)==17 and 'browser_batch' in tools, tools
    def run(name,**args):
        return json.loads(p.call('browser_'+name,**args))
    run('open',url=url)
    timing=run('metrics')
    assert timing['elementCount']>40 and timing['viewport'][0]>0,timing
    print('WebKit metrics',timing)
    page=run('snapshot')
    refs={row[2]:row[0] for row in page['nodes']}
    assert 'Name' in refs and 'Save' in refs
    changes=run('batch',steps=[
        dict(op='fill',ref=refs['Name'],text='Sam'),
        dict(op='click',ref=refs['Save']),
        dict(op='wait',text='Saved Sam'),
        dict(op='snapshot',diff=True)
    ])['results'][-1]
    assert changes['changed'][0]['name']=='Saved Sam'
    run('open',url=url+'second')
    run('snapshot')
    bad=p.rpc('tools/call',name='browser_click',arguments={'ref':refs['Save']})
    assert bad['isError']
    assert 'Ready' in run('read')['text']
    print('PASS MCP negotiation, tool list, batch, stale ref rejection')
    samples=[]
    for i in range(14):
        snap=run('snapshot')
        ref=next(row[0] for row in snap['nodes'] if row[2]=='Save')
        start=time.perf_counter_ns()
        result=run('batch',steps=[
            dict(op='fill',ref=next(row[0] for row in snap['nodes'] if row[2]=='Name'),text=str(i)),
            dict(op='click',ref=ref),dict(op='wait',text='Saved '+str(i)),
            dict(op='snapshot',diff=True)
        ])
        elapsed=(time.perf_counter_ns()-start)/1e6
        assert result['results'][-1]['changed'][0]['name']=='Saved '+str(i)
        if i>=4: samples.append(elapsed)
    print("Median of 10 local fill/click/wait/diff batches: %.3f ms" % statistics.median(samples))
finally:
    p.close()
