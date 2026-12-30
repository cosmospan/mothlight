"""Optional MCP microbenchmark. Pass an absolute path to playwright-mcp."""
import sys
import statistics
import tempfile
import os
from fixture import APP, Peer, serve, time

url = serve()
with tempfile.TemporaryDirectory() as tmp:
    os.chdir(tmp)
    clients = [Peer([APP,'--mcp']), Peer([sys.argv[1],'--headless','--isolated','--browser','chrome'])]
    try:
        for i, peer in enumerate(clients):
            assert 'browser_snapshot' in peer.init()
            peer.call(['browser_open','browser_navigate'][i],url=url)
        for op, args in [('snapshot',{}),('find',dict(text='Choice 24'))]:
            result=[[],[]]
            for trial in range(24):
                for i in ([0,1] if trial%2 == 0 else [1,0]):
                    start=time.perf_counter_ns()
                    response=clients[i].call('browser_'+op,**args)
                    ms=(time.perf_counter_ns()-start)/1e6
                    assert 'Choice 24' in response, response
                    if op=='snapshot':
                        assert all('Choice '+str(n) in response for n in range(1,41))
                        assert 'Reading list' in response and 'Name' in response and 'Save' in response
                    if trial>=4:
                        result[i].append((ms,len(response.encode())))
            for name,rows in zip(('Mothlight','Playwright'),result):
                print(op,name,'median ms %.3f' % statistics.median(x[0] for x in rows),
                      'median bytes',statistics.median(x[1] for x in rows),flush=True)
    finally:
        for peer in clients:
            peer.close()
