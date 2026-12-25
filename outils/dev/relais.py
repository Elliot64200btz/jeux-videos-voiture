"""Relais UDP capricieux : relais.py <port d'écoute> <port du jeu> <délai ms> <variation ms> <perte 0-1> <secondes>"""
import heapq, random, select, socket, sys, time
listen, game = int(sys.argv[1]), int(sys.argv[2])
delay, vary, loss = float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5])
start = time.time(); end = start + float(sys.argv[6]); jump = float(sys.argv[7]) if len(sys.argv) > 7 else 0.0
front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); front.bind(("127.0.0.1", listen))
back = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); back.bind(("127.0.0.1", 0))
client, late, n, wave = None, [], 0, 0.0
while time.time() < end:
    now = time.time()
    while late and late[0][0] <= now:
        _, _, s, data, to = heapq.heappop(late)
        if to: s.sendto(data, to)
    wait = min(0.005, max(0.0, late[0][0] - now)) if late else 0.02
    for s in select.select([front, back], [], [], wait)[0]:
        data, who = s.recvfrom(4096)
        if random.random() < loss: continue
        if s is front: client = who; out, to = back, ("127.0.0.1", game)
        else: out, to = front, client
        n += 1
        spike = random.random() ** 3 * vary * 2.0        # surtout de petits retards, parfois un grand, comme en Wi-Fi
        heapq.heappush(late, (time.time() + (delay + spike + (jump if int((time.time() - start) / 9.0) % 2 else 0.0)) * 0.001, n, out, data, to))
print("paquets relayés :", n)
