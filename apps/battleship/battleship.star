load("render.star", "render")
load("random.star", "random")

LENGTHS = [5, 4, 3, 3, 2]
OX = [1, 33]
OY = 1
DIRS = [(0, 1), (0, -1), (1, 0), (-1, 0)]
SHIP_C = ["#ff60a0", "#ffd028", "#38d070", "#d060ff", "#ff9040"]
SUNK_C = ["#803050", "#806810", "#1c6838", "#683080", "#804820"]
COL = {2: "#ff2020", 3: "#9ab0c8"}
for _k in range(5):
    COL[10 + _k] = SHIP_C[_k]
    COL[20 + _k] = SUNK_C[_k]

BOOM_D = [3, 5, 7, 9, 8, 5]
BOOM_C = ["#ffffff", "#ffee33", "#ff9900", "#ff4400", "#aa1100", "#441100"]

def rnd(n):
    if n <= 1:
        return 0
    return min(random.number(0, n - 1), n - 1)

def place_fleet():
    occ = [-1] * 100
    ships = []
    for k in range(len(LENGTHS)):
        L = LENGTHS[k]
        for _ in range(1000):
            horiz = rnd(2) == 0
            if horiz:
                r = rnd(10)
                c = rnd(11 - L)
            else:
                r = rnd(11 - L)
                c = rnd(10)
            cells = []
            for j in range(L):
                if horiz:
                    cells.append(r * 10 + c + j)
                else:
                    cells.append((r + j) * 10 + c)
            if all([occ[x] == -1 for x in cells]):
                for x in cells:
                    occ[x] = k
                ships.append(cells)
                break
    return ships, occ

def grid_widgets(side):
    w = [render.Padding(pad = (OX[side], OY, 0, 0),
                        child = render.Box(width = 30, height = 30, color = "#0b3d6b"))]
    for i in range(10):
        w.append(render.Padding(pad = (OX[side] + i * 3 + 2, OY, 0, 0),
                                child = render.Box(width = 1, height = 30, color = "#06223f")))
        w.append(render.Padding(pad = (OX[side], OY + i * 3 + 2, 0, 0),
                                child = render.Box(width = 30, height = 1, color = "#06223f")))
    return w

GRIDS = [grid_widgets(0), grid_widgets(1)]
BG = render.Box(width = 64, height = 32, color = "#000000")

def make_frame(states, active = -1, boom = [], win = -1, winon = False):
    ch = [BG]
    for side in range(2):
        ch.extend(GRIDS[side])
        st = states[side]
        for i in range(100):
            s = st[i]
            if s:
                ch.append(render.Padding(
                    pad = (OX[side] + (i % 10) * 3, OY + (i // 10) * 3, 0, 0),
                    child = render.Box(width = 2, height = 2, color = COL[s])))
    if active >= 0:
        ch.append(render.Padding(pad = (OX[active], 0, 0, 0),
                                 child = render.Box(width = 30, height = 1, color = "#ffee00")))
    if win >= 0 and winon:
        ch.append(render.Padding(pad = (OX[win], 0, 0, 0),
                                 child = render.Box(width = 30, height = 1, color = "#00ff44")))
        ch.append(render.Padding(pad = (OX[win], 31, 0, 0),
                                 child = render.Box(width = 30, height = 1, color = "#00ff44")))
    ch.extend(boom)
    return render.Stack(children = ch)

def boom_widgets(cx, cy, step):
    d = BOOM_D[step]
    out = []
    for layer in range(2):
        dd = d if layer == 0 else max(1, d - 3)
        col = BOOM_C[step] if layer == 0 else BOOM_C[max(0, step - 1)]
        left = max(0, min(64 - dd, cx - dd // 2))
        top = max(0, min(32 - dd, cy - dd // 2))
        out.append(render.Padding(pad = (left, top, 0, 0),
                                  child = render.Circle(diameter = dd, color = col)))
    return out

def pick_shot(shots, state):
    best = 0
    cands = []
    for h in range(100):
        if state[h] != 2:
            continue
        r = h // 10
        c = h % 10
        for d in DIRS:
            nr = r + d[0]
            nc = c + d[1]
            if nr < 0 or nr > 9 or nc < 0 or nc > 9:
                continue
            n = nr * 10 + nc
            if shots[n]:
                continue
            pr = r - d[0]
            pc = c - d[1]
            score = 1
            if pr >= 0 and pr <= 9 and pc >= 0 and pc <= 9 and state[pr * 10 + pc] == 2:
                score = 2
            if score > best:
                best = score
                cands = [n]
            elif score == best:
                cands.append(n)
    if cands:
        return cands[rnd(len(cands))]
    par = [i for i in range(100) if not shots[i] and ((i // 10) + (i % 10)) % 2 == 0]
    if par:
        return par[rnd(len(par))]
    anyc = [i for i in range(100) if not shots[i]]
    return anyc[rnd(len(anyc))]

def main(config):
    fleets = []
    owners = []
    for side in range(2):
        s, o = place_fleet()
        fleets.append(s)
        owners.append(o)
    states = [[0] * 100, [0] * 100]
    shots = [[False] * 100, [False] * 100]
    sunk = [0, 0]
    frames = []

    def add(f, n = 1):
        for _ in range(n):
            frames.append(f)

    add(make_frame(states), 5)
    for k in range(len(LENGTHS)):
        for side in range(2):
            for cell in fleets[side][k]:
                states[side][cell] = 10 + k
            add(make_frame(states), 4)
    add(make_frame(states), 8)

    winner = -1
    turn = 0
    for _ in range(200):
        tgt = 1 - turn
        cell = pick_shot(shots[tgt], states[tgt])
        shots[tgt][cell] = True
        if owners[tgt][cell] >= 0:
            states[tgt][cell] = 2
            idx = owners[tgt][cell]
            ship = fleets[tgt][idx]
            if all([states[tgt][x] == 2 for x in ship]):
                for x in ship:
                    states[tgt][x] = 20 + idx
                sunk[tgt] += 1
                r0 = ship[0] // 10
                c0 = ship[0] % 10
                r1 = ship[-1] // 10
                c1 = ship[-1] % 10
                cx = OX[tgt] + ((c0 + c1) * 3) // 2 + 1
                cy = OY + ((r0 + r1) * 3) // 2 + 1
                for step in range(len(BOOM_D)):
                    add(make_frame(states, tgt, boom_widgets(cx, cy, step)), 1)
                add(make_frame(states, tgt), 3)
            else:
                add(make_frame(states, tgt), 3)
        else:
            states[tgt][cell] = 3
            add(make_frame(states, tgt), 1)
        if sunk[tgt] == len(LENGTHS):
            winner = turn
            break
        turn = 1 - turn

    for i in range(10):
        add(make_frame(states, -1, [], winner, i % 2 == 0), 4)

    return render.Root(
        delay = 100,
        show_full_animation = True,
        child = render.Animation(children = frames),
    )
