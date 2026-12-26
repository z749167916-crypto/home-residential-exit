#!/usr/bin/env python3
"""Local HTTP-proxy forwarder: Chromium/curl -> this -> Muse tunnel proxy (3130)
-> Mac mixed proxy (tailnet) -> home broadband exit.
Env: MAC_TAILNET_IP, MAC_PROXY_PORT (default 18080), MAC_PROXY_USER/PASS optional.
Only listens on 127.0.0.1. Usage: python3 cloud_forwarder.py [local_port]
"""
import os, socket, threading, base64, sys
LOCAL_PORT=int(sys.argv[1]) if len(sys.argv)>1 else 18080
MAC_IP=os.environ["MAC_TAILNET_IP"]; MAC_PORT=int(os.environ.get("MAC_PROXY_PORT","18080"))
TUNNEL=os.environ.get("HTTPS_PROXY","").rsplit(":",1)[0]+":3130"  # host part
# tunnel proxy host: strip scheme/auth
th=TUNNEL.split("://",1)[-1].split("@")[-1]
TUNNEL_HOST,TUNNEL_PORT=th.rsplit(":",1)[0],int(th.rsplit(":",1)[1])
USER=os.environ.get("MAC_PROXY_USER",""); PASS=os.environ.get("MAC_PROXY_PASS","")
def relay(a,b):
    try:
        while True:
            d=a.recv(65536)
            if not d: break
            b.sendall(d)
    except OSError: pass
    finally:
        for s in (a,b):
            try: s.shutdown(socket.SHUT_RDWR)
            except OSError: pass
def handle(c):
    try:
        # read request head
        data=b""
        while b"\r\n\r\n" not in data and len(data)<65536:
            chunk=c.recv(4096)
            if not chunk: return
            data+=chunk
        head,rest=data.split(b"\r\n\r\n",1)
        lines=head.split(b"\r\n")
        # connect via tunnel to Mac proxy
        up=socket.create_connection((TUNNEL_HOST,TUNNEL_PORT),timeout=15)
        up.sendall(f"CONNECT {MAC_IP}:{MAC_PORT} HTTP/1.1\r\nHost: {MAC_IP}:{MAC_PORT}\r\n\r\n".encode())
        resp=b""
        while b"\r\n\r\n" not in resp:
            chunk=up.recv(4096)
            if not chunk: raise OSError("tunnel closed")
            resp+=chunk
        if b" 200" not in resp.split(b"\r\n")[0]:
            c.sendall(b"HTTP/1.1 502 Bad Gateway\r\n\r\n"); return
        # forward original request to Mac proxy, adding auth if set
        if USER:
            auth=base64.b64encode(f"{USER}:{PASS}".encode()).decode()
            lines.append(f"Proxy-Authorization: Basic {auth}".encode())
        up.sendall(b"\r\n".join(lines)+b"\r\n\r\n"+rest)
        threading.Thread(target=relay,args=(c,up),daemon=True).start()
        relay(up,c)
    except Exception as e:
        try: c.sendall(b"HTTP/1.1 502 Bad Gateway\r\n\r\n")
        except OSError: pass
    finally:
        try: c.close()
        except OSError: pass
srv=socket.socket(); srv.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
srv.bind(("127.0.0.1",LOCAL_PORT)); srv.listen(64)
print(f"forwarder 127.0.0.1:{LOCAL_PORT} -> tunnel {TUNNEL_HOST}:{TUNNEL_PORT} -> mac {MAC_IP}:{MAC_PORT}",flush=True)
while True:
    c,_=srv.accept(); threading.Thread(target=handle,args=(c,),daemon=True).start()
