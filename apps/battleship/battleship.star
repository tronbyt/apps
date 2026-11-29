"""
Applet: BattleShip
Summary: Watch a game of Battleship
Description: Watch a full game of Battleship play out on your display.
Author: Robert Ison
"""

load("random.star", "random")
load("render.star", "canvas", "render")
load("schema.star", "schema")

LENGTHS = [5, 4, 3, 3, 2]
DIRS = [(0, 1), (0, -1), (1, 0), (-1, 0)]
SHIP_C = ["#20d8d8", "#ffd028", "#38d070", "#d060ff", "#ff9040"]
SUNK_C = ["#555555", "#555555", "#555555", "#555555", "#555555"]

COL = {2: "#ff2020", 3: "#e8e8e8"}
for _k in range(5):
    COL[10 + _k] = SHIP_C[_k]
    COL[20 + _k] = SUNK_C[_k]
BOOM_D = [3, 5, 7, 9, 8, 5]
BOOM_C = ["#ffffff", "#ffee33", "#ff9900", "#ff4400", "#aa1100", "#441100"]

SPEED_DELAY = {"slow": 160, "medium": 100, "fast": 50}

def get_schema():
    return schema.Schema(
        version = "1",
        fields = [
            schema.Dropdown(
                id = "speed",
                name = "Game Speed",
                desc = "How fast the battle plays.",
                icon = "gauge",
                default = "medium",
                options = [
                    schema.Option(display = "Slow", value = "slow"),
                    schema.Option(display = "Medium", value = "medium"),
                    schema.Option(display = "Fast", value = "fast"),
                ],
            ),
        ],
    )

def rnd(n):
    if n <= 1:
        return 0
    return min(random.number(0, n - 1), n - 1)

def make_layout():
    W = canvas.width()
    H = canvas.height()
    s = max(1, W // 64)
    if H >= W:
        ox = [(W - 30 * s) // 2, (W - 30 * s) // 2]
        oy = [2 * s, 33 * s]
    else:
        ox = [1 * s, 33 * s]
        oy = [1 * s, 1 * s]
    return {"W": W, "H": H, "s": s, "ox": ox, "oy": oy}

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

def grid_widgets(side, lay):
    s = lay["s"]
    ox = lay["ox"][side]
    oy = lay["oy"][side]
    w = [render.Padding(
        pad = (ox, oy, 0, 0),
        child = render.Box(width = 30 * s, height = 30 * s, color = "#0b3d6b"),
    )]
    for i in range(10):
        w.append(render.Padding(
            pad = (ox + i * 3 * s + 2 * s, oy, 0, 0),
            child = render.Box(width = s, height = 30 * s, color = "#06223f"),
        ))
        w.append(render.Padding(
            pad = (ox, oy + i * 3 * s + 2 * s, 0, 0),
            child = render.Box(width = 30 * s, height = s, color = "#06223f"),
        ))
    return w

def make_frame(states, lay, grids, active = -1, boom = [], win = -1, winon = False):
    s = lay["s"]
    ch = [render.Box(width = lay["W"], height = lay["H"], color = "#000000")]
    for side in range(2):
        ch.extend(grids[side])
        st = states[side]
        for i in range(100):
            v = st[i]
            if v:
                ch.append(render.Padding(
                    pad = (lay["ox"][side] + (i % 10) * 3 * s, lay["oy"][side] + (i // 10) * 3 * s, 0, 0),
                    child = render.Box(width = 2 * s, height = 2 * s, color = COL[v]),
                ))
    if active >= 0:
        ch.append(render.Padding(
            pad = (lay["ox"][active], lay["oy"][active] - s, 0, 0),
            child = render.Box(width = 30 * s, height = s, color = "#ffee00"),
        ))
    if win >= 0 and winon:
        ch.append(render.Padding(
            pad = (lay["ox"][win], lay["oy"][win] - s, 0, 0),
            child = render.Box(width = 30 * s, height = s, color = "#00ff44"),
        ))
        ch.append(render.Padding(
            pad = (lay["ox"][win], lay["oy"][win] + 30 * s, 0, 0),
            child = render.Box(width = 30 * s, height = s, color = "#00ff44"),
        ))
    ch.extend(boom)
    return render.Stack(children = ch)

def boom_widgets(cx, cy, step, lay):
    s = lay["s"]
    d = BOOM_D[step] * s
    out = []
    for layer in range(2):
        dd = d if layer == 0 else max(1, d - 3 * s)
        col = BOOM_C[step] if layer == 0 else BOOM_C[max(0, step - 1)]
        left = max(0, min(lay["W"] - dd, cx - dd // 2))
        top = max(0, min(lay["H"] - dd, cy - dd // 2))
        out.append(render.Padding(
            pad = (left, top, 0, 0),
            child = render.Circle(diameter = dd, color = col),
        ))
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
    delay = SPEED_DELAY.get(config.get("speed", "medium"), 100)

    lay = make_layout()
    s = lay["s"]
    grids = [grid_widgets(0, lay), grid_widgets(1, lay)]
    fleets = []
    owners = []
    for side in range(2):
        sh, o = place_fleet()
        fleets.append(sh)
        owners.append(o)
    states = [[0] * 100, [0] * 100]
    shots = [[False] * 100, [False] * 100]
    sunk = [0, 0]
    frames = []

    def add(f, n = 1):
        for _ in range(n):
            frames.append(f)

    add(make_frame(states, lay, grids), 5)
    for k in range(len(LENGTHS)):
        for side in range(2):
            for cell in fleets[side][k]:
                states[side][cell] = 10 + k
            add(make_frame(states, lay, grids), 4)
    add(make_frame(states, lay, grids), 8)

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
                cx = lay["ox"][tgt] + ((c0 + c1) * 3 * s) // 2 + s
                cy = lay["oy"][tgt] + ((r0 + r1) * 3 * s) // 2 + s
                for step in range(len(BOOM_D)):
                    add(make_frame(states, lay, grids, tgt, boom_widgets(cx, cy, step, lay)))
                add(make_frame(states, lay, grids, tgt), 3)
            else:
                add(make_frame(states, lay, grids, tgt), 3)
        else:
            states[tgt][cell] = 3
            add(make_frame(states, lay, grids, tgt))
        if sunk[tgt] == len(LENGTHS):
            winner = turn
            break
        turn = 1 - turn

    for i in range(10):
        add(make_frame(states, lay, grids, -1, [], winner, i % 2 == 0), 4)

    return render.Root(
        delay = delay,
        show_full_animation = True,
        child = render.Animation(children = frames),
    )
