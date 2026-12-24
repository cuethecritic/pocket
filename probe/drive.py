import json, os, subprocess, sys, time
binary, app = sys.argv[1], sys.argv[2]
p = subprocess.Popen([binary], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, bufsize=1)
def send(m): p.stdin.write(json.dumps(m) + "\n"); p.stdin.flush()
def read(i):
    while True:
        line = p.stdout.readline()
        if not line: return "EOF"
        m = json.loads(line)
        if m.get("id") == i: return m
send({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"probe","version":"1"}}})
read(1)
send({"jsonrpc":"2.0","method":"notifications/initialized"})
t = time.time()
send({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"launch_app","arguments":{"name":app}}})
r = read(2)
print(f"RESULT {binary} app={app} took={time.time()-t:.1f}s {json.dumps(r)[:500]}")
p.kill()
