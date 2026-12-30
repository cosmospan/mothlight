"""Self-contained page and transport for local integration tests."""
import http.server
import json
import pathlib
import subprocess
import threading
import time

APP = pathlib.Path(__file__).resolve().parents[1]/'build/direct/Mothlight.app/Contents/MacOS/Mothlight'
HTML = b"""<!doctype html><meta charset="utf-8"><title>Reading list</title>
<style>body{font:16px system-ui}button{padding:5px}</style>
<h1>Reading list</h1>
<label>Name <input id="name"></label>
<button onclick="document.querySelector('h2').textContent='Saved '+document.getElementById('name').value">Save</button>
<h2>Ready</h2><input type="password" aria-label="Private">
<button hidden>Hidden</button>
""" + b''.join(b'<button>Choice %d</button> ' % i for i in range(1,41))

class Site(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass

    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type","text/html")
        self.send_header("Content-Length",str(len(HTML)))
        self.end_headers()
        self.wfile.write(HTML)

def serve():
    server = http.server.ThreadingHTTPServer(("127.0.0.1",0),Site)
    threading.Thread(target=server.serve_forever,daemon=True).start()
    return "http://127.0.0.1:%d/" % server.server_port

class Peer:
    def __init__(self, command):
        self.process = subprocess.Popen(command,stdin=subprocess.PIPE,stdout=subprocess.PIPE)
        self.seq = 0
    def close(self):
        self.process.stdin.close()
        try:
            self.process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.process.terminate()
            self.process.wait(timeout=5)

    def send(self, obj, notify=False):
        self.process.stdin.write(json.dumps(obj).encode()+b'\n')
        self.process.stdin.flush()
        if not notify:
            raw = self.process.stdout.readline()
            if not raw:
                raise RuntimeError('Protocol ended')
            return json.loads(raw)

    def rpc(self, method, **params):
        self.seq+=1
        response=self.send(dict(jsonrpc="2.0",id=self.seq,method=method,params=params))
        while "id" not in response:
            response=json.loads(self.process.stdout.readline())
        assert response['id']==self.seq and 'result' in response, response
        return response['result']

    def init(self):
        self.rpc('initialize',protocolVersion='2025-06-18',capabilities={},clientInfo=dict(name='fixture',version='1'))
        self.send(dict(jsonrpc='2.0',method='notifications/initialized'),True)
        return [t['name'] for t in self.rpc('tools/list')['tools']]

    def call(self, name, **args):
        result=self.rpc('tools/call',name=name,arguments=args)
        assert not result.get('isError'),result
        return result['content'][0]['text']
