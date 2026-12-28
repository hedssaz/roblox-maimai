"""studio.py list | call <tool> <json-file or json>: talks to the MCP server that comes with Roblox Studio."""
import json,subprocess,sys,threading,queue,time
B='/Applications/RobloxStudio.app/Contents/MacOS/StudioMCP'
class Studio:
    def __init__(s):
        s.p=subprocess.Popen([B],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,bufsize=1); s.q=queue.Queue(); s.err=[]; s.n=0
        threading.Thread(target=lambda:[s.q.put(l) for l in s.p.stdout],daemon=True).start(); threading.Thread(target=lambda:[s.err.append(l) for l in s.p.stderr],daemon=True).start()
        s.info=s.ask('initialize',{'protocolVersion':'2025-06-18','capabilities':{},'clientInfo':{'name':'local-client','version':'1'}},20); s.send({'jsonrpc':'2.0','method':'notifications/initialized'})
    def send(s,m): s.p.stdin.write(json.dumps(m)+'\n'); s.p.stdin.flush()
    def ask(s,method,params,wait=60):
        s.n+=1; i=s.n; s.send({'jsonrpc':'2.0','id':i,'method':method,'params':params}); end=time.time()+wait
        while time.time()<end:
            try: l=s.q.get(timeout=.5)
            except queue.Empty:
                if s.p.poll() is not None: break
                continue
            try: m=json.loads(l)
            except ValueError: continue
            if m.get('id')==i: return m.get('result') or m.get('error')
        return {'no answer':method,'stderr':''.join(s.err)[-1500:],'exit':s.p.poll()}
    def call(s,name,args,wait=60): return s.ask('tools/call',{'name':name,'arguments':args},wait)
    def close(s): s.p.stdin.close(); s.p.terminate()
if __name__=='__main__':
    s=Studio(); print(json.dumps(s.info,ensure_ascii=False)[:1500]); time.sleep(2)
    if sys.argv[1]=='list':
        for t in s.ask('tools/list',{}).get('tools',[]): print('-',t['name'],'|',t.get('description','')[:260].replace('\n',' '),'|',json.dumps(t.get('inputSchema',{}).get('properties',{}),ensure_ascii=False)[:500])
    else: print(json.dumps(s.call(sys.argv[2],json.loads(sys.argv[3])),ensure_ascii=False)[:4000])
    print('stderr:',''.join(s.err)[-800:]); s.close()
