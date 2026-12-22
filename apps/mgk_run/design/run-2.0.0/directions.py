"""Draws the Run 2.0.0 directions. Same training day in every one.
usage: build.py <blob json> [<canvas index as served>]  -> project/*.dc.html, project/canvas.json, preview*.html"""
import json, os, sys, datetime
HERE = os.path.dirname(os.path.abspath(__file__))
P = os.path.join(HERE, 'project'); os.makedirs(P, exist_ok=True)
blobs = json.load(open(sys.argv[1])) if len(sys.argv) > 1 else {}
IMG = lambda n: '{{IMG:%s}}' % n
W2, G, D = '#FFFFFF', '#A9AFB9', '#1A1A1A'

def t(size, wt, col, text, x='', tag='div'):
    return f'<{tag} style="margin: 0; font-size: {size}px; font-weight: {wt}; color: {col}; {x}">{text}</{tag}>'
def box(style, *kids, tag='div', attr=''):
    return f'<{tag}{" "+attr if attr else ""} style="{style}">' + ''.join(kids) + f'</{tag}>'
def row(*k, x='', gap=0): return box(f'display: flex; align-items: center; gap: {gap}px; {x}', *k)
def col(*k, x='', gap=0): return box(f'display: flex; flex-direction: column; gap: {gap}px; {x}', *k)
def btn(text, x=''):
    return box('font-family: inherit; border: 0; cursor: pointer; min-height: 56px; font-size: 17px; font-weight: 600; ' + x, text, tag='button')
def photo(n, x='', op=1):
    return f'<img src="{IMG(n)}" alt="" style="position: absolute; left: 0; top: 0; width: 390px; height: 844px; object-fit: cover; opacity: {op}; {x}">'
def shade(bg): return box(f'position: absolute; left: 0; top: 0; width: 390px; height: 844px; background: {bg};')
IC = {
 'home': '<path d="M4 11l8-7 8 7v9h-5v-6H9v6H4z"/>',
 'plan': '<path d="M4 6h16v14H4zM4 10h16M8 3v4M16 3v4"/>',
 'you': '<circle cx="12" cy="8" r="4"/><path d="M4 21c1-5 4-7 8-7s7 2 8 7"/>',
 'back': '<path d="M15 5l-7 7 7 7"/>', 'x': '<path d="M6 6l12 12M18 6L6 18"/>',
 'up': '<path d="M12 19V5M6 11l6-6 6 6"/>', 'pause': '<path d="M9 5v14M15 5v14"/>',
 'tick': '<path d="M5 13l4 4L19 7"/>', 'talk': '<path d="M4 5h16v11H10l-4 4v-4H4z"/>',
}
def ic(n, c, s=22, w=1.8):
    return f'<svg aria-hidden="true" width="{s}" height="{s}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" style="flex: none; display: block">{IC[n]}</svg>'
def ib(n, label, c=W2, x=''):
    return box('border: 0; background: transparent; width: 44px; height: 44px; padding: 0; display: flex; align-items: center; justify-content: center; cursor: pointer; ' + x, ic(n, c), tag='button', attr=f'aria-label="{label}"')
def cmark(bg, fg, s=26):
    return box(f'flex: none; width: {s}px; height: {s}px; border-radius: {s//3}px; background: {bg}; color: {fg}; font-size: {int(s*.52)}px; font-weight: 800; display: flex; align-items: center; justify-content: center;', 'C')
ROUTE = 'M64 214 C40 170 52 112 104 92 C150 74 168 40 224 46 C286 52 330 92 322 142 C316 184 268 186 250 216 C230 250 180 262 138 250 C104 242 80 240 64 214'
def route(h, c, w=4, x='', extra=''):
    return f'<svg role="img" aria-label="Route of the run" width="390" height="{h}" viewBox="0 0 390 290" fill="none" style="display: block; {x}">{extra}<path d="{ROUTE}" stroke="{c}" stroke-width="{w}" stroke-linecap="round"/></svg>'
STREETS = ''.join(f'<path d="{d}" stroke="#2B2B2B" stroke-width="{w}"/>' for d, w in [
 ('M-10 60 L400 20', 5), ('M-10 150 L400 110', 3), ('M-10 236 L400 206', 6), ('M-10 290 L400 270', 3), ('M40 -10 L70 300', 3), ('M130 -10 L150 300', 5), ('M218 -10 L232 300', 3), ('M300 -10 L322 300', 5), ('M365 -10 L380 300', 3)])
# the week: day, date, session, planned, ran, state
WEEK = [('Mon', 11, 'Rest', '', '', 'rest'), ('Tue', 12, 'Easy', '6', '6.1', 'done'), ('Wed', 13, 'Rest', '', '', 'rest'),
        ('Thu', 14, 'Threshold', '8', '', 'today'), ('Fri', 15, 'Rest', '', '', 'rest'), ('Sat', 16, 'Easy', '5', '', 'next'), ('Sun', 17, 'Long', '16', '', 'next')]
VOL = [24, 27, 30, 24, 32, 35, 38, 30, 41, 43, 30, 14]
REPS = [('1', '4:51', 51), ('2', '4:49', 49), ('3', '4:52', 52), ('4', '4:47', 47)]
screens = {}

# ---------------------------------------------------------------- A: Road
def navA(on):
    k = []
    for n, l in (('home', 'Today'), ('plan', 'Plan'), ('you', 'You')):
        a = n == on
        k.append(box('flex: 1; border: 0; background: transparent; font-family: inherit; min-height: 50px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; cursor: pointer;', ic(n, W2 if a else G), t(11, 600 if a else 500, W2 if a else G, l), tag='button'))
    return box('position: absolute; left: 0; bottom: 0; width: 390px; box-sizing: border-box; padding: 6px 24px 22px; display: flex;', *k)
def askA(text):
    return box('width: 100%; box-sizing: border-box; font-family: inherit; text-align: left; border: 1px solid rgba(255,255,255,0.22); background: rgba(0,0,0,0.34); border-radius: 26px; min-height: 52px; padding: 0 18px 0 13px; display: flex; align-items: center; gap: 11px; cursor: pointer;', cmark(W2, D), t(15, 500, W2, text), tag='button')
def weekA():
    k = []
    for d, n, s, p, r, st in WEEK:
        c = W2 if st in ('today', 'done') else G
        mark = {'done': box('width: 8px; height: 8px; border-radius: 4px; background: #FFFFFF;'), 'today': box('width: 22px; height: 3px; border-radius: 2px; background: #FFFFFF;'), 'next': box('box-sizing: border-box; width: 8px; height: 8px; border-radius: 4px; border: 1.5px solid #A9AFB9;'), 'rest': box('width: 8px; height: 1.5px; background: #6B7280;')}[st]
        k.append(col(t(12, 700 if st == 'today' else 500, c, d[0]), box('height: 10px; display: flex; align-items: center;', mark), t(12, 600, c, r or p or '&nbsp;'), x='flex: 1; align-items: center;', gap=6))
    return row(*k)
screens['A1-Today'] = box('background: #0A0A0A;', photo('summary', 'top: -190px;'), shade('linear-gradient(180deg, rgba(10,10,10,0.55) 0%, rgba(10,10,10,0.05) 22%, rgba(10,10,10,0.15) 38%, rgba(10,10,10,0.88) 62%, #0A0A0A 82%)'),
    row(t(15, 600, W2, 'Thursday 14 January'), t(15, 500, '#D5D8DD', '45 days to go'), x='position: absolute; left: 24px; right: 24px; top: 62px; justify-content: space-between;'),
    col(t(17, 600, W2, 'Threshold'), t(80, 200, W2, '4 &times; 1 km', 'letter-spacing: -4px; line-height: 84px; margin-left: -5px;', 'h1'),
        t(16, 400, '#D5D8DD', '4:45 to 4:55 a kilometre, with a 90 second jog between. 8 km in all.', 'line-height: 23px; margin-top: 4px;'),
        btn('Start', 'width: 100%; background: #FFFFFF; color: #111111; border-radius: 28px; margin-top: 18px;'),
        box('margin-top: 12px;', askA('You kept Tuesday easy, so this is on.')), box('margin-top: 18px;', weekA()), x='position: absolute; left: 24px; right: 24px; bottom: 96px;'), navA('home'))
def arc(w, h, c, dim, now=5):
    n = len(VOL); xs = [i * w / (n - 1) for i in range(n)]; ys = [h - 6 - (v - 10) / 35 * (h - 14) for v in VOL]
    pts = lambda a, b: ' '.join(f'{xs[i]:.1f},{ys[i]:.1f}' for i in range(a, b))
    return f'<svg role="img" aria-label="Weekly distance across the 12 weeks, peaking at 43 km in week 10" width="{w}" height="{h}" viewBox="-6 0 {w+12} {h}" fill="none" style="display: block"><polyline points="{pts(now, n)}" stroke="{dim}" stroke-width="2.5" stroke-dasharray="2 6" stroke-linecap="round"/><polyline points="{pts(0, now+1)}" stroke="{c}" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/><circle cx="{xs[now]:.1f}" cy="{ys[now]:.1f}" r="6" fill="{c}"/></svg>'
def dayA(d, n, s, p, r, st):
    c = W2 if st != 'rest' else G; big = st == 'today'
    sub = {'done': 'Ran 6.1 km at 5:52', 'today': '4 &times; 1 km, 90 s jog', 'next': 'Conversational' if s == 'Easy' else 'Easy effort, last 3 km steady', 'rest': ''}[st]
    left = col(t(13, 600 if big else 500, W2 if big else G, d), t(20, 600 if big else 400, W2 if big else G, str(n)), x='width: 44px;')
    mid = col(t(20 if big else 17, 600, c, s + (' run' if s in ('Easy', 'Long') else '')), *( [t(14, 400, G, sub)] if sub else []), x='flex: 1;', gap=2)
    end = ic('tick', W2) if st == 'done' else t(17, 600, c, f'{p} km' if p else '')
    return row(left, mid, end, x=f'min-height: {76 if big else (40 if st=="rest" else 62)}px;' + (' margin: 0 -14px; padding: 0 14px; border-radius: 18px; background: rgba(255,255,255,0.13);' if big else ''))
screens['A2-Plan'] = box('background: #0E0E0E;', photo('onboarding', 'height: 420px; object-position: 50% 0%;', .62), box('position: absolute; left: 0; top: 0; width: 390px; height: 421px; background: linear-gradient(180deg, rgba(14,14,14,0.62) 0%, rgba(14,14,14,0.5) 45%, #0E0E0E 100%);'),
    col(t(34, 600, W2, 'Half marathon', 'letter-spacing: -1px;', 'h1'), t(16, 400, '#E3E5E8', 'Sunday 28 February. Week 6 of 12.'), box('margin-top: 16px;', arc(342, 84, W2, '#C9CDD3')), row(t(13, 500, '#D5D8DD', 'This week 35 km'), t(13, 500, '#D5D8DD', 'Peak 43 km'), x='justify-content: space-between; margin-top: 6px;'), x='position: absolute; left: 24px; right: 24px; top: 62px;', gap=2),
    col(*[dayA(*w) for w in WEEK], x='position: absolute; left: 24px; right: 24px; top: 272px;'),
    box('position: absolute; left: 24px; right: 24px; bottom: 92px;', askA('Change something this week')), navA('plan'))
def repbar(on, off, dim, h=6):
    return row(*[box(f'flex: 1; height: {h}px; border-radius: 3px; background: {on if i < 2 else (f"linear-gradient(90deg, {on} 62%, {dim} 62%)" if i == 2 else dim)};') for i in range(4)], gap=6)
screens['A3-Running'] = box('background: #121212;', box('position: absolute; left: 0; top: 40px;', route(400, W2, 4, '', STREETS)), box('position: absolute; left: 0; top: 0; width: 390px; height: 470px; background: linear-gradient(180deg, rgba(18,18,18,0.75) 0%, rgba(18,18,18,0) 30%, rgba(18,18,18,0) 60%, #121212 100%);'),
    row(t(16, 600, W2, 'Rep 3 of 4'), t(16, 500, '#D5D8DD', '380 m left'), x='position: absolute; left: 24px; right: 24px; top: 62px; justify-content: space-between;'), box('position: absolute; left: 24px; right: 24px; top: 94px;', repbar(W2, W2, '#4A4A4A')),
    col(t(16, 500, G, 'Pace'), t(136, 200, W2, '4:52', 'letter-spacing: -8px; line-height: 136px; margin-left: -8px; font-variant-numeric: tabular-nums;', 'h1'), t(17, 500, W2, 'Right where it should be. Hold 4:45 to 4:55.', 'line-height: 24px;'),
        row(col(t(14, 500, G, 'Distance'), t(30, 300, W2, '5.22 km')), col(t(14, 500, G, 'Time'), t(30, 300, W2, '27:45')), x='margin-top: 20px;', gap=56),
        row(btn('Pause', 'flex: 1; background: #FFFFFF; color: #111111; border-radius: 32px; min-height: 64px;'), btn('Skip rep', 'flex: 1; background: #2E2E2E; color: #FFFFFF; border-radius: 32px; min-height: 64px;'), x='margin-top: 22px;', gap=12), x='position: absolute; left: 24px; right: 24px; bottom: 40px;'))
def feel(bg, fg, bd, sel=3, r=22, selbg=W2, selfg='#111111'):
    return row(*[box(f'flex: 1; font-family: inherit; min-height: 44px; border-radius: {r}px; cursor: pointer; font-size: 14px; font-weight: 600; padding: 0; ' + (f'background: {selbg}; color: {selfg}; border: 0;' if i == sel else f'background: {bg}; color: {fg}; border: 1px solid {bd};'), l, tag='button') for i, l in enumerate(['Easy', 'Fine', 'Hard', 'All out'])], gap=8)
def repsA():
    k = []
    for n, p, s in REPS:
        k.append(row(t(15, 500, G, n, 'width: 20px;'), box(f'width: {int(150 + (55-s)*16)}px; height: 8px; border-radius: 4px; background: {W2 if n == "4" else "#8B9099"};'), t(16, 600, W2, p, 'margin-left: auto; font-variant-numeric: tabular-nums;'), x='height: 32px;'))
    return col(*k)
screens['A4-Finished'] = box('background: #0E0E0E;', photo('in-run', 'height: 300px; object-position: 50% 0%;', .5), box('position: absolute; left: 0; top: 0; width: 390px; height: 301px; background: linear-gradient(180deg, rgba(14,14,14,0.55) 0%, rgba(14,14,14,0.2) 40%, #0E0E0E 100%);'),
    box('position: absolute; left: 12px; top: 44px;', ib('x', 'Close')), box('position: absolute; left: 48px; top: 66px;', route(210, W2, 5).replace('width="390"', 'width="294"')),
    col(row(t(76, 200, W2, '8.02', 'letter-spacing: -4px; line-height: 76px; margin-left: -4px;', 'h1'), t(20, 500, W2, 'km', 'align-self: flex-end; padding-bottom: 9px;'), gap=8),
        row(t(16, 500, '#D5D8DD', '42:49'), t(16, 500, '#D5D8DD', '5:20 /km'), t(16, 500, '#D5D8DD', 'Threshold'), gap=20),
        row(cmark(W2, D), t(19, 600, W2, 'Your last rep was the quickest.', 'line-height: 25px;'), x='margin-top: 20px;', gap=11),
        t(15, 400, '#C9CDD3', 'All four landed inside 4:45 to 4:55, five seconds apart. Next Thursday can go to five.', 'line-height: 22px; margin-top: 8px;'),
        box('margin-top: 14px;', repsA()),
        t(16, 600, W2, 'How did it feel?', 'margin: 18px 0 10px;'), feel('transparent', W2, '#5A5F68', 2),
        btn('Done', 'width: 100%; background: #FFFFFF; color: #111111; border-radius: 28px; margin-top: 20px;'), x='position: absolute; left: 24px; right: 24px; bottom: 34px;'))
def composer(bg, bd, fg, r, sb, sf):
    return box('position: absolute; left: 24px; right: 24px; bottom: 30px; display: flex; gap: 10px;', f'<input type="text" aria-label="Message your coach" placeholder="Ask your coach" style="flex: 1; min-width: 0; box-sizing: border-box; height: 52px; border-radius: {r}px; border: 1px solid {bd}; background: {bg}; color: {fg}; font-family: inherit; font-size: 16px; padding: 0 18px">', box(f'width: 52px; height: 52px; border: 0; border-radius: {r}px; background: {sb}; display: flex; align-items: center; justify-content: center; padding: 0; cursor: pointer;', ic('up', sf, 22, 2.4), tag='button', attr='aria-label="Send"'))
Q = "My calf's a bit tight. Should I still do Sunday's 16?"
AN = "Make it 12. Your calf gets an easier day and you still get the long run. If it's pain rather than tightness, skip it and get it looked at."
def swap(bg, fg, sub, r, b1, b1f, b2, b2f, br):
    return box(f'background: {bg}; border-radius: {r}px; padding: 18px;', t(14, 600, sub, 'Sunday 17 January'), row(t(40, 300, sub, '16', 'text-decoration: line-through; text-decoration-thickness: 2px;'), t(40, 600, fg, '12 km'), x='margin-top: 2px;', gap=14), t(14, 400, sub, 'The week goes from 35 to 31 km. Nothing else moves.', 'line-height: 20px; margin-top: 2px;'),
        row(btn('Change it', f'flex: 1; min-height: 48px; font-size: 16px; background: {b1}; color: {b1f}; border-radius: {br}px;'), btn('Keep 16', f'flex: 1; min-height: 48px; font-size: 16px; background: {b2}; color: {b2f}; border-radius: {br}px;'), x='margin-top: 16px;', gap=10))
screens['A5-Coach'] = box('background: #0E0E0E;', photo('summary', 'width: 780px; height: 1688px; left: -300px; top: -330px;', .5), shade('linear-gradient(180deg, rgba(14,14,14,0.4) 0%, rgba(14,14,14,0.72) 45%, #0E0E0E 88%)'),
    row(row(cmark(W2, D, 30), t(18, 600, W2, 'Coach', '', 'h1'), gap=11), ib('x', 'Close', W2, 'margin-right: -10px;'), x='position: absolute; left: 24px; right: 24px; top: 52px; justify-content: space-between;'),
    col(box('align-self: flex-end; max-width: 270px; background: #FFFFFF; border-radius: 22px 22px 6px 22px; padding: 13px 17px;', t(16, 500, '#111111', Q, 'line-height: 23px;')),
        t(14, 500, '#C9CDD3', 'Checked Tuesday\'s run and this week\'s plan'), t(18, 400, W2, AN, 'line-height: 27px;'), swap('rgba(255,255,255,0.12)', W2, '#C9CDD3', 22, W2, '#111111', '#3A3A3A', W2, 24), x='position: absolute; left: 24px; right: 24px; bottom: 112px;', gap=18), composer('rgba(0,0,0,0.4)', '#6B7280', W2, 26, W2, '#111111'))

# ---------------------------------------------------------------- B: Logbook
INK, LINE, BG = '#F2F2F2', '#343434', '#121212'
def navB(on):
    k = []
    for l in ('Today', 'Plan', 'Coach', 'You'):
        a = l == on
        k.append(box(f'flex: 1; border: 0; border-top: 2px solid {INK if a else "transparent"}; margin-top: -1px; background: transparent; font-family: inherit; min-height: 54px; font-size: 15px; font-weight: {700 if a else 500}; color: {INK if a else G}; cursor: pointer; padding: 0;', l, tag='button'))
    return box(f'position: absolute; left: 24px; right: 24px; bottom: 16px; border-top: 1px solid {LINE}; display: flex; background: {BG};', *k)
def ln(*k, h=46, x='', last=False): return row(*k, x=f'min-height: {h}px; border-top: 1px solid {LINE};' + (f' border-bottom: 1px solid {LINE};' if last else '') + x)
num = 'font-variant-numeric: tabular-nums;'
def stepsB():
    S = [('Warm up', 'easy', '2 km'), ('4 &times; 1 km', '4:45 to 4:55', '4 km'), ('Jog between', '90 seconds', '1 km'), ('Cool down', 'easy', '1 km')]
    return col(*[ln(t(17, 700 if i == 1 else 500, INK, a, 'width: 134px;'), t(16, 400, INK if i == 1 else G, b, 'flex: 1;' + num), t(16, 600 if i == 1 else 400, INK, c, num), last=i == 3) for i, (a, b, c) in enumerate(S)])
screens['B1-Today'] = box(f'background: {BG};', col(t(15, 500, G, 'Thursday 14 January'),
    t(40, 700, INK, 'Four hard kilometres today.', 'letter-spacing: -1.6px; line-height: 43px; margin-top: 14px;', 'h1'),
    t(17, 400, '#CDD0D5', "You kept Tuesday slow, so your legs should be ready. Run the first one at 4:55 and let the rest come down.", 'line-height: 26px; margin: 14px 0 24px;'),
    stepsB(), btn('Start', f'width: 100%; background: {INK}; color: #111111; border-radius: 4px; margin-top: 24px; min-height: 58px;'),
    row(t(15, 600, INK, 'This week'), t(15, 500, G, '6.1 of 35 km', num), x='justify-content: space-between; margin-top: 34px;'),
    row(*[col(t(13, 700 if w[5] == 'today' else 500, INK if w[5] in ('today', 'done') else G, w[0]), t(17, 700 if w[5] == 'today' else 500, INK if w[5] in ('today', 'done') else G, w[4] or w[3] or '&ndash;', num), x='flex: 1;', gap=4) for w in WEEK], x='margin-top: 12px;'),
    x='position: absolute; left: 24px; right: 24px; top: 62px;'), navB('Today'))
def dayB(d, n, s, p, r, st, last):
    c = INK if st != 'rest' else G
    if st == 'today':
        return row(t(15, 700, '#111111', f'{d} {n}', 'width: 72px;' + num), col(t(18, 700, '#111111', s), t(14, 500, '#3D3D3D', '4 &times; 1 km at 4:50'), x='flex: 1;', gap=1), t(16, 700, '#111111', p, 'width: 44px; text-align: right;' + num), t(16, 500, '#3D3D3D', 'today', 'width: 58px; text-align: right;'), x=f'min-height: 70px; background: {INK}; margin: 0 -24px; padding: 0 24px;')
    return ln(t(15, 500, G, f'{d} {n}', 'width: 72px;' + num), t(17, 600 if st == 'done' else 500, c, s, 'flex: 1;'), t(16, 500, G if st != 'next' else INK, p or '', 'width: 44px; text-align: right;' + num), t(16, 700, INK, r, 'width: 58px; text-align: right;' + num), h=50, last=last)
screens['B2-Plan'] = box(f'background: {BG};', col(t(15, 500, G, 'Week 6 of 12'), t(40, 700, INK, 'Half marathon in 45 days.', 'letter-spacing: -1.6px; line-height: 43px; margin-top: 14px;', 'h1'),
    row(t(14, 500, G, '11 to 17 January', 'flex: 1;'), t(14, 500, G, 'Plan', 'width: 44px; text-align: right;'), t(14, 500, G, 'Ran', 'width: 58px; text-align: right;'), x='height: 34px; margin-top: 22px;'),
    *[dayB(*w, i == 6) for i, w in enumerate(WEEK)],
    row(t(16, 700, INK, 'Total', 'flex: 1;'), t(16, 700, INK, '35', 'width: 44px; text-align: right;' + num), t(16, 700, INK, '6.1', 'width: 58px; text-align: right;' + num), x='height: 46px;'),
    row(*[col(box(f'width: 100%; height: {int(v*1.35)}px; background: {INK if i == 5 else ("#8B9099" if i < 5 else "#3E3E3E")};'), t(12, 700 if i == 5 else 500, INK if i == 5 else G, str(i+1)), x='flex: 1; justify-content: flex-end; align-items: center;', gap=5) for i, v in enumerate(VOL)], x='height: 80px; align-items: flex-end; margin-top: 12px;', gap=5),
    x='position: absolute; left: 24px; right: 24px; top: 62px;'), navB('Plan'))
screens['B3-Running'] = box('background: #0A0A0A;', col(row(t(18, 700, INK, 'Rep 3 of 4'), t(18, 500, G, '27:45', num), x='justify-content: space-between;'),
    t(170, 700, INK, '4:52', 'letter-spacing: -13px; line-height: 160px; margin: 58px 0 0 -10px;' + num, 'h1'), t(22, 600, INK, 'Good. Stay there.', 'margin-top: 14px;'), t(17, 400, G, 'Between 4:45 and 4:55 a kilometre', 'margin-top: 6px;'),
    x='position: absolute; left: 24px; right: 24px; top: 62px;'),
    col(ln(t(17, 500, G, 'Left in this rep', 'flex: 1;'), t(30, 700, INK, '380 m', num), h=66), ln(t(17, 500, G, 'Then', 'flex: 1;'), t(20, 600, INK, '90 s jog'), h=58), ln(t(17, 500, G, 'Distance', 'flex: 1;'), t(20, 600, INK, '5.22 km', num), h=58, last=True),
        row(btn('Pause', f'flex: 2; background: {INK}; color: #111111; border-radius: 4px; min-height: 68px; font-size: 19px;'), btn('Skip rep', f'flex: 1; background: transparent; color: {INK}; border: 1px solid #6B7280; border-radius: 4px; min-height: 68px;'), x='margin-top: 28px;', gap=10), x='position: absolute; left: 24px; right: 24px; bottom: 40px;'))
screens['B4-Finished'] = box(f'background: {BG};', col(row(t(15, 500, G, 'Threshold, just now'), ib('x', 'Close', INK, 'margin-right: -12px;'), x='justify-content: space-between; height: 24px;'),
    t(40, 700, INK, 'Your last rep was the quickest.', 'letter-spacing: -1.6px; line-height: 43px; margin-top: 10px;', 'h1'), t(17, 400, '#CDD0D5', 'All four were inside 4:45 to 4:55, five seconds apart. Next Thursday can go to five.', 'line-height: 26px; margin: 14px 0 20px;'),
    row(*[col(t(26, 700, INK, a, 'letter-spacing: -0.6px;' + num), t(14, 500, G, b), x='flex: 1;', gap=2) for a, b in (('8.02', 'km'), ('42:49', 'time'), ('5:20', 'a kilometre'))], x='margin-bottom: 20px;'),
    *[ln(t(16, 500, G, f'Rep {n}', 'width: 72px;'), box('flex: 1; position: relative; height: 14px; margin-right: 22px; border-left: 1px solid #6B7280; border-right: 1px solid #6B7280;', box(f'position: absolute; top: 2px; left: {(s-45)*10-3}%; width: 10px; height: 10px; border-radius: 5px; background: {INK};')), t(17, 700 if n == '4' else 500, INK, p, num), h=42, last=n == '4') for n, p, s in REPS],
    row(t(13, 500, G, '4:45', 'margin-left: 72px;'), t(13, 500, G, '4:55', 'margin-left: auto; margin-right: 58px;'), x='height: 26px;'),
    t(17, 700, INK, 'How did it feel?', 'margin: 14px 0 10px;'), feel('transparent', INK, '#6B7280', 2, 4, INK), btn('Done', f'width: 100%; background: {INK}; color: #111111; border-radius: 4px; margin-top: 20px;'), x='position: absolute; left: 24px; right: 24px; top: 58px;'))
screens['B5-Coach'] = box(f'background: {BG};', col(t(15, 500, G, 'Coach, today'), t(24, 600, INK, Q, 'line-height: 32px; letter-spacing: -0.5px; margin-top: 14px;', 'h1'), box(f'height: 1px; background: {LINE}; margin: 22px 0;'),
    t(18, 400, '#DADCE0', AN, 'line-height: 28px;'), t(14, 500, G, "From Tuesday's run and this week's plan", 'margin: 14px 0 22px;'),
    row(t(14, 500, G, 'Sunday 17 January', 'flex: 1;'), t(14, 500, G, 'Now', 'width: 60px; text-align: right;'), t(14, 500, G, 'Instead', 'width: 70px; text-align: right;'), x='height: 32px;'),
    ln(t(17, 600, INK, 'Long run', 'flex: 1;'), t(20, 500, G, '16', 'width: 60px; text-align: right;' + num), t(26, 700, INK, '12', 'width: 70px; text-align: right;' + num), h=56), ln(t(17, 500, INK, 'Week total', 'flex: 1;'), t(17, 500, G, '35', 'width: 60px; text-align: right;' + num), t(17, 600, INK, '31', 'width: 70px; text-align: right;' + num), h=48, last=True),
    row(btn('Change it', f'flex: 1; background: {INK}; color: #111111; border-radius: 4px;'), btn('Keep 16', f'flex: 1; background: transparent; color: {INK}; border: 1px solid #6B7280; border-radius: 4px;'), x='margin-top: 20px;', gap=10), x='position: absolute; left: 24px; right: 24px; top: 62px;'),
    composer('#1C1C1C', '#6B7280', INK, 4, INK, '#111111').replace('bottom: 30px', 'bottom: 88px'), navB('Coach'))

# ---------------------------------------------------------------- C: Shape
SL, SF, BK = '#E4E4E4', '#262626', '#161616'
#   (relative distance, effort height, kind)
PROF = [(2, .34, 'e')] + [x for i in range(4) for x in ((1, 1, 'r'), (.33, .2, 'j'))][:-1] + [(1, .34, 'e')]
def prof(w, h, hot, cool, done=None, gap=4, now=None, dimhot='#5C5C5C', dimcool='#3A3A3A'):
    tot = sum(p[0] for p in PROF); u = (w - gap * (len(PROF) - 1)) / tot; k = []
    for i, (d, e, kd) in enumerate(PROF):
        c = hot if kd == 'r' else cool
        if done is not None and i > done: c = dimhot if kd == 'r' else dimcool
        if now == i: c = f'linear-gradient(90deg, {hot} 62%, {dimhot} 62%)'
        k.append(box(f'width: {d*u:.1f}px; height: {int(e*h)}px; border-radius: {min(7, int(d*u/3))}px; background: {c}; flex: none;'))
    return row(*k, x=f'height: {h}px; align-items: flex-end;', gap=gap)
def navC(on):
    k = []
    for n, l in (('home', 'Today'), ('plan', 'Plan'), ('talk', 'Coach'), ('you', 'You')):
        a = n == on
        k.append(box(f'flex: 1; border: 0; background: {"#3A3A3A" if a else "transparent"}; border-radius: 18px; font-family: inherit; min-height: 54px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 3px; cursor: pointer; padding: 0;', ic(n, W2 if a else G, 21, 2), t(12, 600, W2 if a else G, l), tag='button'))
    return box(f'position: absolute; left: 16px; right: 16px; bottom: 20px; background: {SF}; border-radius: 24px; padding: 6px; display: flex; gap: 2px;', *k)
def weekC(h=92):
    k = []
    for d, n, s, p, r, st in WEEK:
        v = float(r or p or 0); H = max(6, int(v / 16 * h)); c = {'done': W2, 'today': W2, 'next': '#5A5A5A', 'rest': '#3A3A3A'}[st]
        k.append(col(t(13, 600, W2 if st in ('done', 'today') else G, r or p or '', num), box(f'width: 100%; height: {H}px; border-radius: 7px; box-sizing: border-box; ' + (f'border: 2px solid {W2};' if st == 'today' else f'background: {c};')), t(13, 800 if st == 'today' else 500, W2 if st == 'today' else G, d[0]), x=f'flex: 1; height: {h+44}px; justify-content: flex-end; align-items: center;', gap=6))
    return row(*k, x='align-items: flex-end;', gap=8)
screens['C1-Today'] = box(f'background: {BK};', col(row(t(28, 800, W2, 'Thursday', 'letter-spacing: -0.8px;'), t(15, 600, G, '45 days to go'), x='justify-content: space-between;'),
    box(f'background: {SL}; border-radius: 28px; padding: 22px; margin-top: 16px;', t(16, 700, '#3D3D3D', 'Threshold, 8 km'), t(58, 800, '#111111', '4 &times; 1 km', 'letter-spacing: -3px; line-height: 62px; margin-left: -2px;', 'h1'),
        box('margin: 16px 0 14px;', prof(302, 88, '#111111', '#9A9A9A')), t(16, 500, '#333333', 'Hard ones at 4:45 to 4:55, with a 90 second jog between.', 'line-height: 23px;'), btn('Start', 'width: 100%; background: #111111; color: #FFFFFF; border-radius: 18px; margin-top: 18px; min-height: 60px; font-weight: 700; font-size: 18px;')),
    row(cmark(W2, D, 30), t(16, 500, W2, 'You kept Tuesday easy. Your legs should be ready for this.', 'line-height: 23px;'), x=f'background: {SF}; border-radius: 22px; padding: 16px 18px; margin-top: 10px;', gap=14),
    box(f'background: {SF}; border-radius: 22px; padding: 16px 18px 14px; margin-top: 10px;', row(t(16, 700, W2, 'This week'), t(15, 600, G, '6.1 of 35 km', num), x='justify-content: space-between; margin-bottom: 12px;'), weekC(50)), x='position: absolute; left: 16px; right: 16px; top: 58px;'), navC('home'))
def dayC(d, n, s, p, r, st):
    if st == 'rest': return row(t(15, 600, G, d, 'width: 48px;'), t(15, 500, G, 'Rest'), x='height: 34px; padding: 0 16px;')
    td = st == 'today'; bg = SL if td else SF; fg = '#111111' if td else W2; sb = '#3D3D3D' if td else G
    shape = prof(96, 32, fg, '#9A9A9A' if td else '#7C7C7C', gap=2) if td else box(f'width: 96px; height: {12 if s == "Easy" else 14}px;', box(f'width: {int(float(p)/16*96)}px; height: 100%; border-radius: 5px; background: {W2 if st == "done" else "#7C7C7C"};'))
    return row(t(15, 700, fg, d, 'width: 48px;'), col(t(17, 700, fg, s), t(14, 500, sb, {'done': 'Ran 6.1 km', 'today': '4 &times; 1 km'}.get(st, f'{p} km')), x='flex: 1;', gap=1), shape, x=f'height: 62px; padding: 0 16px; border-radius: 18px; background: {bg};')
screens['C2-Plan'] = box(f'background: {BK};', col(row(t(28, 800, W2, 'Half marathon', 'letter-spacing: -0.8px;', 'h1'), t(15, 600, G, '28 Feb'), x='justify-content: space-between;'),
    box(f'background: {SF}; border-radius: 22px; padding: 16px 18px 14px; margin-top: 16px;', row(t(16, 700, W2, 'Week 6 of 12'), t(15, 600, G, '35 km, peak 43'), x='justify-content: space-between;'),
        row(*[box(f'flex: 1; height: {int(v*1.7)}px; border-radius: 6px; background: {W2 if i == 5 else ("#8B9099" if i < 5 else "#454545")};') for i, v in enumerate(VOL)], x='height: 78px; align-items: flex-end; margin-top: 12px;', gap=6)),
    col(*[dayC(*w) for w in WEEK], x='margin-top: 14px;', gap=6),
    row(btn('Ask to change this week', f'width: 100%; background: transparent; color: {W2}; border: 1.5px solid #6B7280; border-radius: 18px; min-height: 50px; font-size: 16px;'), x='margin-top: 14px;'), x='position: absolute; left: 16px; right: 16px; top: 58px;'), navC('plan'))
def runC(light):
    bg, fg, sb = (SL, '#111111', '#3D3D3D') if light else (BK, W2, G)
    big, lab, say = ('4:52', 'Rep 3 of 4', 'On pace') if light else ('0:52', 'Jog', 'Rep 4 is next')
    p = prof(342, 76, fg, '#9A9A9A' if light else '#8B9099', done=5 if light else 6, now=5 if light else None, dimhot='#B4B4B4' if light else '#454545', dimcool='#C9C9C9' if light else '#333333')
    return box(f'background: {bg};', col(row(t(22, 800, fg, lab), t(22, 600, sb, '27:45' if light else '29:48', num), x='justify-content: space-between;'), box('margin-top: 24px;', p),
        t(152, 800, fg, big, 'letter-spacing: -11px; line-height: 150px; margin: 48px 0 0 -8px;' + num, 'h1'), t(30, 800, fg, say, 'letter-spacing: -0.8px; margin-top: 8px;'), t(18, 500, sb, 'Hold 4:45 to 4:55' if light else 'Walk if you need to', 'margin-top: 4px;'), x='position: absolute; left: 24px; right: 24px; top: 62px;'),
        col(row(col(t(16, 600, sb, 'Left in rep' if light else 'Next rep'), t(36, 800, fg, '380 m' if light else '1 km', 'letter-spacing: -1px;' + num), x='flex: 1;'), col(t(16, 600, sb, 'Distance'), t(36, 800, fg, '5.22' if light else '5.74', 'letter-spacing: -1px;' + num), x='flex: 1;')),
            row(btn('Pause', f'flex: 2; background: {fg}; color: {bg}; border-radius: 22px; min-height: 72px; font-size: 20px; font-weight: 700;'), btn('Skip', f'flex: 1; background: {"#CBCBCB" if light else SF}; color: {fg}; border-radius: 22px; min-height: 72px; font-weight: 700;'), x='margin-top: 26px;', gap=10), x='position: absolute; left: 24px; right: 24px; bottom: 40px;'))
screens['C3-Running-hard'] = runC(True)
screens['C3b-Running-jog'] = runC(False)
def finC():
    k = []
    for i, (n, p, s) in enumerate(REPS):
        k.append(col(t(15, 800 if n == '4' else 600, '#111111', p, num), box(f'width: 100%; height: {36 + (55-s)*7}px; border-radius: 9px; background: {"#111111" if n == "4" else "#6E6E6E"};'), t(14, 600, '#3D3D3D', n), x='flex: 1; justify-content: flex-end; align-items: center;', gap=6))
    return row(*k, x='height: 138px; align-items: flex-end;', gap=10)
screens['C4-Finished'] = box(f'background: {BK};', col(row(t(28, 800, W2, 'Done', 'letter-spacing: -0.8px;'), ib('x', 'Close', W2, 'margin-right: -8px;'), x='justify-content: space-between; height: 36px;'),
    box(f'background: {SL}; border-radius: 28px; padding: 22px; margin-top: 14px;', t(30, 800, '#111111', 'Your last rep was the quickest.', 'letter-spacing: -1.1px; line-height: 34px;', 'h1'), box('margin-top: 14px;', finC()), t(16, 500, '#333333', 'All four were inside 4:45 to 4:55. Next Thursday can go to five.', 'line-height: 23px; margin-top: 14px;')),
    row(*[col(t(26, 800, W2, a, 'letter-spacing: -0.8px;' + num), t(14, 600, G, b), x='flex: 1;', gap=1) for a, b in (('8.02', 'km'), ('42:49', 'time'), ('5:20', 'per km'))], x=f'background: {SF}; border-radius: 22px; padding: 16px 18px; margin-top: 10px;'),
    box(f'background: {SF}; border-radius: 22px; padding: 16px 18px 18px; margin-top: 10px;', t(17, 700, W2, 'How did it feel?', 'margin-bottom: 12px;'), feel('#3A3A3A', W2, '#3A3A3A', 2, 14)),
    btn('Done', f'width: 100%; background: {W2}; color: #111111; border-radius: 18px; margin-top: 16px; min-height: 60px; font-weight: 700; font-size: 18px;'), x='position: absolute; left: 16px; right: 16px; top: 54px;'))
screens['C5-Coach'] = box(f'background: {BK};', col(t(28, 800, W2, 'Coach', 'letter-spacing: -0.8px;', 'h1'), box(f'align-self: flex-end; max-width: 280px; background: {SF}; border-radius: 22px; padding: 14px 18px; margin-top: 20px;', t(17, 500, W2, Q, 'line-height: 24px;')),
    row(cmark(W2, D, 30), t(14, 600, G, "Checked Tuesday's run and this week"), x='margin-top: 20px;', gap=12), t(18, 500, W2, AN, 'line-height: 27px; margin: 12px 0 18px;'), swap(SL, '#111111', '#3D3D3D', 26, '#111111', W2, '#C9C9C9', '#111111', 16), x='position: absolute; left: 16px; right: 16px; top: 58px;'),
    composer(SF, '#6B7280', W2, 18, W2, '#111111').replace('left: 24px; right: 24px; bottom: 30px', 'left: 16px; right: 16px; bottom: 98px'), navC('talk'))

# ---------------------------------------------------------------- the two mixes of A and C
# Decided 22 Dec: the coach has a tab and one line on each screen; sessions carry steps; heart rate is live.
def nav4(on, floating):
    k = []
    for n, l in (('home', 'Today'), ('plan', 'Plan'), ('talk', 'Coach'), ('you', 'You')):
        a = n == on
        if floating:
            k.append(box(f'flex: 1; border: 0; background: {"#3A3A3A" if a else "transparent"}; border-radius: 18px; font-family: inherit; min-height: 54px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 3px; cursor: pointer; padding: 0;', ic(n, W2 if a else G, 21, 2), t(13, 600, W2 if a else G, l), tag='button'))
        else:
            k.append(box('flex: 1; border: 0; background: transparent; font-family: inherit; min-height: 52px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; cursor: pointer; padding: 0;', ic(n, W2 if a else G), t(13, 600 if a else 500, W2 if a else G, l), tag='button'))
    if floating: return box(f'position: absolute; left: 16px; right: 16px; bottom: 20px; background: {SF}; border-radius: 24px; padding: 6px; display: flex; gap: 2px;', *k)
    return box('position: absolute; left: 0; bottom: 0; width: 390px; box-sizing: border-box; padding: 6px 12px 20px; display: flex;', *k)
def cline(text, bg, fg, r=22):
    return box(f'width: 100%; box-sizing: border-box; font-family: inherit; text-align: left; border: 0; background: {bg}; border-radius: {r}px; padding: 14px 18px; display: flex; align-items: center; gap: 14px; cursor: pointer;', cmark(W2, D, 30), t(16, 500, fg, text, 'line-height: 23px;'), tag='button')
def steady(km, c, long=False, w=96):
    km = float(km); W = int(km / 16 * w)
    if long:
        a = int(W * (km - 3) / km) - 2
        return row(box(f'width: {a}px; height: 12px; border-radius: 5px; background: {c};'), box(f'width: {W - a - 2}px; height: 20px; border-radius: 5px; background: {c};'), x=f'width: {w}px; height: 32px; align-items: flex-end; flex: none;', gap=2)
    return box(f'width: {w}px; height: 32px; display: flex; align-items: flex-end; flex: none;', box(f'width: {W}px; height: 12px; border-radius: 5px; background: {c};'))
def repcols(dark, h=124):
    hot, mid, lab, lab2 = (W2, '#8B9099', W2, G) if dark else ('#111111', '#6E6E6E', '#111111', '#3D3D3D')
    k = []
    for n, p, s in REPS:
        k.append(col(t(15, 700 if n == '4' else 500, lab, p, num), box(f'width: 100%; height: {28 + (55-s)*6}px; border-radius: 9px; background: {hot if n == "4" else mid};'), t(14, 500, lab2, 'Rep ' + n if dark else n), x='flex: 1; justify-content: flex-end; align-items: center;', gap=6))
    return row(*k, x=f'height: {h}px; align-items: flex-end;', gap=10)

# ---------------------------------------------------------------- D: Shape leads
screens['D1-Today'] = box(f'background: {BK};', photo('summary', 'height: 683px; top: -250px;'),
    box(f'position: absolute; left: 0; top: 0; width: 390px; height: 434px; background: linear-gradient(180deg, rgba(22,22,22,0.62) 0%, rgba(22,22,22,0.12) 28%, rgba(22,22,22,0.1) 52%, {BK} 100%);'),
    row(t(15, 600, W2, 'Thursday 14 January'), t(15, 500, '#E3E5E8', '45 days to go'), x='position: absolute; left: 24px; right: 24px; top: 60px; justify-content: space-between;'),
    col(box(f'background: {SL}; border-radius: 28px; padding: 20px 22px 22px;', t(16, 600, '#3D3D3D', 'Threshold, 8 km'), t(60, 200, '#111111', '4 &times; 1 km', 'letter-spacing: -3px; line-height: 64px; margin-left: -4px;', 'h1'),
            box('margin: 14px 0 14px;', prof(302, 72, '#111111', '#9A9A9A')), t(16, 500, '#333333', 'Warm up for 2 km. Hard ones at 4:45 to 4:55, with a 90 second jog between.', 'line-height: 23px;'),
            btn('Start', 'width: 100%; background: #111111; color: #FFFFFF; border-radius: 18px; margin-top: 18px; min-height: 60px; font-size: 18px;')),
        box('margin-top: 10px;', cline('Tuesday was easy, so today is on.', SF, W2)), box('margin-top: 16px; padding: 0 8px;', weekA()), x='position: absolute; left: 16px; right: 16px; top: 262px;'), nav4('home', True))
def dayD(d, n, s, p, r, st):
    if st == 'rest': return row(t(15, 500, G, d, 'width: 48px;'), t(15, 500, G, 'Rest'), x='height: 30px; padding: 0 16px;')
    td = st == 'today'; bg = SL if td else SF; fg = '#111111' if td else W2; sb = '#3D3D3D' if td else G
    sub = {'done': 'Ran 6.1 of 6 km', 'today': '4 &times; 1 km, 8 km in all'}.get(st, f'{p} km, ' + ('conversational' if s == 'Easy' else 'last 3 steady'))
    shape = prof(96, 32, fg, '#9A9A9A', gap=2) if td else steady(r or p, W2 if st == 'done' else '#7C7C7C', s == 'Long')
    name = row(t(17, 600, fg, s), *([ic('tick', W2, 18, 2.2)] if st == 'done' else []), gap=8)
    return row(t(15, 600, fg, d, 'width: 48px;'), col(name, t(14, 500, sb, sub), x='flex: 1;', gap=1), shape, x=f'height: 62px; padding: 0 16px; border-radius: 18px; background: {bg};')
screens['D2-Plan'] = box(f'background: {BK};', col(box('padding: 0 8px;', t(15, 500, G, 'Half marathon, Sunday 28 February'), row(t(60, 200, W2, '45', 'letter-spacing: -3px; line-height: 62px; margin-left: -3px;' + num, 'h1'), t(17, 500, W2, 'days to go', 'padding-bottom: 10px;'), x='align-items: flex-end;', gap=10)),
    box(f'background: {SF}; border-radius: 22px; padding: 14px 18px; margin-top: 12px;', row(t(16, 600, W2, 'Week 6 of 12'), t(15, 500, G, '35 km, peak 43'), x='justify-content: space-between;'),
        row(*[box(f'flex: 1; height: {int(v*1.25)}px; border-radius: 5px; background: {W2 if i == 5 else ("#8B9099" if i < 5 else "#454545")};') for i, v in enumerate(VOL)], x='height: 56px; align-items: flex-end; margin-top: 10px;', gap=6)),
    col(*[dayD(*w) for w in WEEK], x='margin-top: 12px;', gap=6), box('margin-top: 12px;', cline('Sunday is your longest run so far.', SF, W2)), x='position: absolute; left: 16px; right: 16px; top: 54px;'), nav4('plan', True))
def runD(light):
    bg, fg, sb = (SL, '#111111', '#3D3D3D') if light else (BK, W2, G)
    big, lab, say = ('4:52', 'Rep 3 of 4', 'On pace') if light else ('0:52', 'Jog', 'Rep 4 is next')
    p = prof(342, 76, fg, '#9A9A9A' if light else '#8B9099', done=5 if light else 6, now=5 if light else None, dimhot='#B4B4B4' if light else '#454545', dimcool='#C9C9C9' if light else '#333333')
    st = (('Left in rep', '380 m'), ('Heart rate', '168'), ('Distance', '5.22')) if light else (('Next rep', '1 km'), ('Heart rate', '151'), ('Distance', '5.74'))
    return box(f'background: {bg};', col(row(t(22, 700, fg, lab), t(22, 500, sb, '27:45' if light else '29:48', num), x='justify-content: space-between;'), box('margin-top: 24px;', p),
        t(152, 800, fg, big, 'letter-spacing: -11px; line-height: 150px; margin: 44px 0 0 -8px;' + num, 'h1'), t(30, 700, fg, say, 'letter-spacing: -0.8px; margin-top: 8px;'), t(18, 500, sb, 'Hold 4:45 to 4:55' if light else 'Walk if you need to', 'margin-top: 4px;'), x='position: absolute; left: 24px; right: 24px; top: 62px;'),
        col(row(*[col(t(15, 600, sb, a), t(32, 700, fg, b, 'letter-spacing: -0.8px;' + num), x='flex: 1;', gap=2) for a, b in st]),
            row(btn('Pause', f'flex: 2; background: {fg}; color: {bg}; border-radius: 22px; min-height: 72px; font-size: 20px; font-weight: 700;'), btn('Skip', f'flex: 1; background: {"#CBCBCB" if light else SF}; color: {fg}; border-radius: 22px; min-height: 72px; font-weight: 700;'), x='margin-top: 26px;', gap=10), x='position: absolute; left: 24px; right: 24px; bottom: 40px;'))
screens['D3-Running-hard'] = runD(True)
screens['D3b-Running-jog'] = runD(False)
screens['D4-Finished'] = box(f'background: {BK};', photo('in-run', 'height: 270px; object-position: 50% 0%;', .55),
    box(f'position: absolute; left: 0; top: 0; width: 390px; height: 271px; background: linear-gradient(180deg, rgba(22,22,22,0.5) 0%, rgba(22,22,22,0.3) 45%, {BK} 100%);'),
    box('position: absolute; right: 10px; top: 42px;', ib('x', 'Close')),
    col(box('padding: 0 8px;', t(15, 500, '#E3E5E8', 'Threshold, Thursday 14 January'), row(t(76, 200, W2, '8.02', 'letter-spacing: -4px; line-height: 78px; margin-left: -4px;' + num, 'h1'), t(20, 500, W2, 'km', 'padding-bottom: 12px;'), x='align-items: flex-end;', gap=8)),
        box(f'background: {SL}; border-radius: 28px; padding: 20px 22px; margin-top: 12px;', row(cmark('#111111', W2, 28), t(22, 600, '#111111', 'Your last rep was the quickest.', 'letter-spacing: -0.5px; line-height: 27px;'), gap=12), box('margin-top: 12px;', repcols(False)), t(15, 500, '#333333', 'All four were inside 4:45 to 4:55. Next Thursday can go to five.', 'line-height: 22px; margin-top: 12px;')),
        row(*[col(t(24, 300, W2, a, 'letter-spacing: -0.5px;' + num), t(14, 500, G, b), x='flex: 1;', gap=1) for a, b in (('42:49', 'time'), ('5:20', 'per km'), ('162', 'avg bpm'), ('612', 'kcal'))], x=f'background: {SF}; border-radius: 22px; padding: 14px 18px; margin-top: 10px;'),
        box(f'background: {SF}; border-radius: 22px; padding: 16px 18px; margin-top: 10px;', t(17, 600, W2, 'How did it feel?', 'margin-bottom: 12px;'), feel('#3A3A3A', W2, '#3A3A3A', 2, 14)),
        btn('Done', f'width: 100%; background: {W2}; color: #111111; border-radius: 18px; margin-top: 14px; min-height: 60px; font-size: 18px;'), x='position: absolute; left: 16px; right: 16px; top: 58px;'))
screens['D5-Coach'] = box(f'background: {BK};', col(row(cmark(W2, D, 30), t(22, 600, W2, 'Coach', 'letter-spacing: -0.4px;', 'h1'), x='padding: 0 8px;', gap=12),
    box(f'align-self: flex-end; max-width: 280px; background: {SF}; border-radius: 22px 22px 6px 22px; padding: 14px 18px; margin-top: 20px;', t(17, 500, W2, Q, 'line-height: 24px;')),
    box('padding: 0 8px;', t(14, 500, G, "Checked Tuesday's run and this week", 'margin-top: 20px;'), t(18, 400, W2, AN, 'line-height: 27px; margin: 10px 0 18px;')), swap(SL, '#111111', '#3D3D3D', 26, '#111111', W2, '#C9C9C9', '#111111', 16), x='position: absolute; left: 16px; right: 16px; top: 58px;'),
    composer(SF, '#6B7280', W2, 18, W2, '#111111').replace('left: 24px; right: 24px; bottom: 30px', 'left: 16px; right: 16px; bottom: 98px'), nav4('talk', True))

# ---------------------------------------------------------------- E: Road leads
HAZE = 'rgba(255,255,255,0.46)'
screens['E1-Today'] = box('background: #0A0A0A;', photo('summary', 'height: 683px; top: -215px;'),
    box('position: absolute; left: 0; top: 0; width: 390px; height: 469px; background: linear-gradient(180deg, rgba(10,10,10,0.6) 0%, rgba(10,10,10,0.08) 22%, rgba(10,10,10,0.12) 56%, rgba(10,10,10,0.82) 80%, #0A0A0A 100%);'),
    row(t(15, 600, W2, 'Thursday 14 January'), t(15, 500, '#E3E5E8', '45 days to go'), x='position: absolute; left: 24px; right: 24px; top: 62px; justify-content: space-between;'),
    col(t(17, 600, W2, 'Threshold'), t(80, 200, W2, '4 &times; 1 km', 'letter-spacing: -4px; line-height: 84px; margin-left: -5px;', 'h1'),
        box('margin: 12px 0 14px;', prof(342, 56, W2, HAZE)), t(16, 400, '#D5D8DD', '4:45 to 4:55 a kilometre, with a 90 second jog between. 8 km in all.', 'line-height: 23px;'),
        btn('Start', 'width: 100%; background: #FFFFFF; color: #111111; border-radius: 28px; margin-top: 18px;'),
        box('margin-top: 12px;', askA('You kept Tuesday easy, so this is on.')), box('margin-top: 18px;', weekA()), x='position: absolute; left: 24px; right: 24px; bottom: 96px;'), nav4('home', False))
def dayE(d, n, s, p, r, st):
    c = W2 if st != 'rest' else G; big = st == 'today'
    sub = {'done': 'Ran 6.1 of 6 km at 5:52', 'today': '4 &times; 1 km, 90 s jog, 8 km', 'next': 'Conversational' if s == 'Easy' else 'Easy effort, last 3 km steady', 'rest': ''}[st]
    left = col(t(13, 600 if big else 500, W2 if big else G, d), t(20, 600 if big else 400, W2 if big else G, str(n)), x='width: 44px;')
    mid = col(t(20 if big else 17, 600, c, s + (' run' if s in ('Easy', 'Long') else '')), *([t(14, 400, '#D5D8DD' if big else G, sub)] if sub else []), x='flex: 1;', gap=2)
    end = ic('tick', W2) if st == 'done' else (prof(88, 30, W2, HAZE, gap=2) if big else t(17, 600, c, f'{p} km' if p else ''))
    return row(left, mid, end, x=f'min-height: {76 if big else (40 if st=="rest" else 62)}px;' + (' margin: 0 -14px; padding: 0 14px; border-radius: 18px; background: rgba(255,255,255,0.13);' if big else ''))
screens['E2-Plan'] = box('background: #0E0E0E;', photo('onboarding', 'height: 420px; object-position: 50% 0%;', .62), box('position: absolute; left: 0; top: 0; width: 390px; height: 421px; background: linear-gradient(180deg, rgba(14,14,14,0.62) 0%, rgba(14,14,14,0.5) 45%, #0E0E0E 100%);'),
    col(t(34, 600, W2, 'Half marathon', 'letter-spacing: -1px;', 'h1'), t(16, 400, '#E3E5E8', 'Sunday 28 February. Week 6 of 12.'), box('margin-top: 16px;', arc(342, 84, W2, '#C9CDD3')), row(t(13, 500, '#D5D8DD', 'This week 35 km'), t(13, 500, '#D5D8DD', 'Peak 43 km'), x='justify-content: space-between; margin-top: 6px;'), x='position: absolute; left: 24px; right: 24px; top: 62px;', gap=2),
    col(*[dayE(*w) for w in WEEK], x='position: absolute; left: 24px; right: 24px; top: 268px;'),
    box('position: absolute; left: 24px; right: 24px; bottom: 92px;', askA('Sunday is your longest run so far.')), nav4('plan', False))
screens['E3-Running'] = box('background: #121212;', box('position: absolute; left: 0; top: 96px;', route(360, W2, 4, '', STREETS)), box('position: absolute; left: 0; top: 0; width: 390px; height: 470px; background: linear-gradient(180deg, #121212 0%, rgba(18,18,18,0.9) 30%, rgba(18,18,18,0) 46%, rgba(18,18,18,0) 70%, #121212 100%);'),
    row(t(16, 600, W2, 'Rep 3 of 4'), t(16, 500, '#D5D8DD', '380 m left'), x='position: absolute; left: 24px; right: 24px; top: 62px; justify-content: space-between;'), box('position: absolute; left: 24px; right: 24px; top: 96px;', prof(342, 44, W2, '#9A9FA8', done=5, now=5, dimhot='#4A4A4A', dimcool='#3A3A3A')),
    col(t(16, 500, G, 'Pace'), t(136, 200, W2, '4:52', 'letter-spacing: -8px; line-height: 136px; margin-left: -8px; font-variant-numeric: tabular-nums;', 'h1'), t(17, 500, W2, 'Right where it should be. Hold 4:45 to 4:55.', 'line-height: 24px;'),
        row(*[col(t(14, 500, G, a), t(28, 300, W2, b, num)) for a, b in (('Distance', '5.22 km'), ('Time', '27:45'), ('Heart rate', '168'))], x='margin-top: 20px; justify-content: space-between;'),
        row(btn('Pause', 'flex: 1; background: #FFFFFF; color: #111111; border-radius: 32px; min-height: 64px;'), btn('Skip rep', 'flex: 1; background: #2E2E2E; color: #FFFFFF; border-radius: 32px; min-height: 64px;'), x='margin-top: 22px;', gap=12), x='position: absolute; left: 24px; right: 24px; bottom: 40px;'))
screens['E4-Finished'] = box('background: #0E0E0E;', photo('in-run', 'height: 300px; object-position: 50% 0%;', .5), box('position: absolute; left: 0; top: 0; width: 390px; height: 301px; background: linear-gradient(180deg, rgba(14,14,14,0.55) 0%, rgba(14,14,14,0.2) 40%, #0E0E0E 100%);'),
    box('position: absolute; left: 12px; top: 44px;', ib('x', 'Close')), box('position: absolute; left: 74px; top: 62px;', route(180, W2, 5).replace('width="390"', 'width="242"')),
    col(row(t(76, 200, W2, '8.02', 'letter-spacing: -4px; line-height: 76px; margin-left: -4px;', 'h1'), t(20, 500, W2, 'km', 'align-self: flex-end; padding-bottom: 9px;'), gap=8),
        row(*[t(16, 500, '#D5D8DD', a, num) for a in ('42:49', '5:20 /km', '162 bpm', '612 kcal')], gap=18),
        row(cmark(W2, D), t(19, 600, W2, 'Your last rep was the quickest.', 'line-height: 25px;'), x='margin-top: 18px;', gap=11),
        t(15, 400, '#C9CDD3', 'All four landed inside 4:45 to 4:55, five seconds apart. Next Thursday can go to five.', 'line-height: 22px; margin-top: 8px;'),
        box('margin-top: 12px;', repcols(True, 126)),
        t(16, 600, W2, 'How did it feel?', 'margin: 16px 0 10px;'), feel('transparent', W2, '#5A5F68', 2),
        btn('Done', 'width: 100%; background: #FFFFFF; color: #111111; border-radius: 28px; margin-top: 18px;'), x='position: absolute; left: 24px; right: 24px; bottom: 34px;'))
screens['E5-Coach'] = box('background: #0E0E0E;', photo('summary', 'width: 780px; height: 1688px; left: -300px; top: -330px;', .5), shade('linear-gradient(180deg, rgba(14,14,14,0.4) 0%, rgba(14,14,14,0.72) 40%, #0E0E0E 80%)'),
    row(cmark(W2, D, 30), t(18, 600, W2, 'Coach', '', 'h1'), x='position: absolute; left: 24px; right: 24px; top: 58px;', gap=11),
    col(box('align-self: flex-end; max-width: 270px; background: #FFFFFF; border-radius: 22px 22px 6px 22px; padding: 13px 17px;', t(16, 500, '#111111', Q, 'line-height: 23px;')),
        t(14, 500, '#C9CDD3', 'Checked Tuesday\'s run and this week\'s plan'), t(18, 400, W2, AN, 'line-height: 27px;'), swap('rgba(255,255,255,0.12)', W2, '#C9CDD3', 22, W2, '#111111', '#3A3A3A', W2, 24), x='position: absolute; left: 24px; right: 24px; bottom: 164px;', gap=16),
    composer('rgba(0,0,0,0.4)', '#6B7280', W2, 26, W2, '#111111').replace('bottom: 30px', 'bottom: 92px'), nav4('talk', False))

# ---------------------------------------------------------------- the two mixes of A and B
IC['fwd'] = '<path d="M9 5l7 7-7 7"/>'
LN2 = 'rgba(255,255,255,0.2)'
def lnF(*k, h=40, x='', last=False, line=LN2): return row(*k, x=f'min-height: {h}px; border-top: 1px solid {line};' + (f' border-bottom: 1px solid {line};' if last else '') + x)
STEPS = [('Warm up', 'easy', '2 km'), ('4 &times; 1 km', '4:45 to 4:55', '4 km'), ('Jog between', '90 seconds', '1 km'), ('Cool down', 'easy', '1 km')]
def stepsT(ink, sub, line, h):
    return col(*[lnF(t(16, 600 if i == 1 else 400, ink, a, 'width: 128px;'), t(15, 400, ink if i == 1 else sub, b, 'flex: 1;' + num), t(17, 300, ink, c, num), h=h, last=i == 3, line=line) for i, (a, b, c) in enumerate(STEPS)])
def repsT(ink, sub, line, h=36):
    k = [row(t(15, 500, sub, f'Rep {n}', 'width: 60px;'), box(f'flex: 1; position: relative; height: 14px; margin-right: 20px; border-left: 1px solid {sub}; border-right: 1px solid {sub};', box(f'position: absolute; top: 2px; left: {(s-45)*10-3}%; width: 10px; height: 10px; border-radius: 5px; background: {ink};')), t(16, 600 if n == '4' else 400, ink, p, num), x=f'min-height: {h}px; border-top: 1px solid {line};' + (f' border-bottom: 1px solid {line};' if n == '4' else '')) for n, p, s in REPS]
    return col(*k, row(t(13, 500, sub, '4:45', 'margin-left: 60px;'), t(13, 500, sub, '4:55', 'margin-left: auto; margin-right: 56px;'), x='height: 24px;'))
def swapT(ink, sub, line, br, b1, b1f, b2, b2f, b2x=''):
    R = 'text-align: right;' + num
    return col(row(t(14, 500, sub, 'Sunday 17 January', 'flex: 1;'), t(14, 500, sub, 'Now', 'width: 60px; text-align: right;'), t(14, 500, sub, 'Instead', 'width: 70px; text-align: right;'), x='height: 30px;'),
        lnF(t(17, 600, ink, 'Long run', 'flex: 1;'), t(20, 300, sub, '16', 'width: 60px;' + R), t(26, 600, ink, '12', 'width: 70px;' + R), h=54, line=line),
        lnF(t(16, 500, ink, 'Week total', 'flex: 1;'), t(17, 300, sub, '35', 'width: 60px;' + R), t(17, 600, ink, '31', 'width: 70px;' + R), h=46, last=True, line=line),
        row(btn('Change it', f'flex: 1; min-height: 52px; background: {b1}; color: {b1f}; border-radius: {br}px;'), btn('Keep 16', f'flex: 1; min-height: 52px; background: {b2}; color: {b2f}; border-radius: {br}px; {b2x}'), x='margin-top: 18px;', gap=10))

# ---------------------------------------------------------------- F: Road leads, with Logbook's tables
screens['F1-Today'] = box('background: #0A0A0A;', photo('summary', 'height: 683px; top: -246px;'),
    box('position: absolute; left: 0; top: 0; width: 390px; height: 438px; background: linear-gradient(180deg, rgba(10,10,10,0.6) 0%, rgba(10,10,10,0.08) 24%, rgba(10,10,10,0.12) 52%, rgba(10,10,10,0.86) 74%, #0A0A0A 100%);'),
    row(t(15, 600, W2, 'Thursday 14 January'), t(15, 500, '#E3E5E8', '45 days to go'), x='position: absolute; left: 24px; right: 24px; top: 58px; justify-content: space-between;'),
    col(t(17, 600, W2, 'Threshold, 8 km'), t(80, 200, W2, '4 &times; 1 km', 'letter-spacing: -4px; line-height: 84px; margin-left: -5px;', 'h1'),
        box('margin-top: 10px;', stepsT(W2, '#C9CDD3', LN2, 36)), btn('Start', 'width: 100%; background: #FFFFFF; color: #111111; border-radius: 28px; margin-top: 18px;'),
        box('margin-top: 12px;', askA('You kept Tuesday easy, so this is on.')), box('margin-top: 18px;', weekA()), x='position: absolute; left: 24px; right: 24px; bottom: 96px;'), nav4('home', False))
def dayF(d, n, s, p, r, st):
    c = W2 if st != 'rest' else G; big = st == 'today'
    cells = [t(15, 600 if big else 500, W2 if big else G, f'{d} {n}', 'width: 66px;' + num),
             col(t(17, 600 if st in ('today', 'done') else 500, c, s), *([t(14, 400, '#D5D8DD', '4 &times; 1 km at 4:45 to 4:55')] if big else []), x='flex: 1;', gap=1),
             t(16, 300, G if st == 'done' else W2, p, 'width: 44px; text-align: right;' + num), t(16, 600, W2, r, 'width: 52px; text-align: right;' + num)]
    if big: return row(*cells, x='min-height: 62px; margin: 0 -14px; padding: 0 14px; border-radius: 16px; background: rgba(255,255,255,0.14);')
    return lnF(*cells, h=40 if st == 'rest' else 48)
screens['F2-Plan'] = box('background: #0E0E0E;', photo('onboarding', 'height: 420px; object-position: 50% 0%;', .62), box('position: absolute; left: 0; top: 0; width: 390px; height: 421px; background: linear-gradient(180deg, rgba(14,14,14,0.62) 0%, rgba(14,14,14,0.5) 45%, #0E0E0E 100%);'),
    col(t(34, 600, W2, 'Half marathon', 'letter-spacing: -1px;', 'h1'), t(16, 400, '#E3E5E8', 'Sunday 28 February. Week 6 of 12.'), box('margin-top: 16px;', arc(342, 84, W2, '#C9CDD3')), x='position: absolute; left: 24px; right: 24px; top: 62px;', gap=2),
    col(row(t(13, 500, '#D5D8DD', '11 to 17 January', 'flex: 1;'), t(13, 500, '#D5D8DD', 'Plan', 'width: 44px; text-align: right;'), t(13, 500, '#D5D8DD', 'Ran', 'width: 52px; text-align: right;'), x='height: 30px;'),
        *[dayF(*w) for w in WEEK], lnF(t(16, 600, W2, 'Total', 'flex: 1;'), t(16, 300, W2, '35', 'width: 44px; text-align: right;' + num), t(16, 600, W2, '6.1', 'width: 52px; text-align: right;' + num), h=44, last=True), x='position: absolute; left: 24px; right: 24px; top: 250px;'),
    box('position: absolute; left: 24px; right: 24px; bottom: 92px;', askA('Sunday is your longest run so far.')), nav4('plan', False))
screens['F3-Running'] = box('background: #121212;', box('position: absolute; left: 0; top: 112px;', route(240, W2, 4, '', STREETS)), box('position: absolute; left: 0; top: 0; width: 390px; height: 380px; background: linear-gradient(180deg, #121212 0%, rgba(18,18,18,0.85) 28%, rgba(18,18,18,0) 44%, rgba(18,18,18,0) 76%, #121212 100%);'),
    row(t(16, 600, W2, 'Rep 3 of 4'), t(16, 500, '#D5D8DD', '27:45', num), x='position: absolute; left: 24px; right: 24px; top: 62px; justify-content: space-between;'), box('position: absolute; left: 24px; right: 24px; top: 94px;', repbar(W2, W2, '#4A4A4A')),
    col(t(16, 500, G, 'Pace'), t(136, 200, W2, '4:52', 'letter-spacing: -8px; line-height: 136px; margin-left: -8px;' + num, 'h1'), t(17, 500, W2, 'On pace. Hold 4:45 to 4:55.', 'line-height: 24px;'),
        box('margin-top: 16px;', col(*[lnF(t(16, 500, G, a, 'flex: 1;'), t(22, 300, W2, b, num), h=48, last=i == 2) for i, (a, b) in enumerate((('Left in this rep', '380 m'), ('Then', '90 s jog'), ('Heart rate', '168')))])),
        row(btn('Pause', 'flex: 1; background: #FFFFFF; color: #111111; border-radius: 32px; min-height: 64px;'), btn('Skip rep', 'flex: 1; background: #2E2E2E; color: #FFFFFF; border-radius: 32px; min-height: 64px;'), x='margin-top: 22px;', gap=12), x='position: absolute; left: 24px; right: 24px; bottom: 40px;'))
screens['F4-Finished'] = box('background: #0E0E0E;', photo('in-run', 'height: 290px; object-position: 50% 0%;', .5), box('position: absolute; left: 0; top: 0; width: 390px; height: 291px; background: linear-gradient(180deg, rgba(14,14,14,0.55) 0%, rgba(14,14,14,0.2) 40%, #0E0E0E 100%);'),
    box('position: absolute; left: 12px; top: 44px;', ib('x', 'Close')), box('position: absolute; left: 81px; top: 54px;', route(170, W2, 5).replace('width="390"', 'width="228"')),
    col(row(t(76, 200, W2, '8.02', 'letter-spacing: -4px; line-height: 76px; margin-left: -4px;', 'h1'), t(20, 500, W2, 'km', 'align-self: flex-end; padding-bottom: 9px;'), gap=8),
        row(*[t(16, 500, '#D5D8DD', a, num) for a in ('42:49', '5:20 /km', '162 bpm', '612 kcal')], gap=18),
        row(cmark(W2, D), t(19, 600, W2, 'Your last rep was the quickest.', 'line-height: 25px;'), x='margin-top: 18px;', gap=11),
        t(15, 400, '#C9CDD3', 'All four landed inside 4:45 to 4:55, five seconds apart. Next Thursday can go to five.', 'line-height: 22px; margin-top: 8px;'),
        box('margin-top: 12px;', repsT(W2, '#A9AFB9', LN2)),
        t(16, 600, W2, 'How did it feel?', 'margin: 12px 0 10px;'), feel('transparent', W2, '#5A5F68', 2),
        btn('Done', 'width: 100%; background: #FFFFFF; color: #111111; border-radius: 28px; margin-top: 18px;'), x='position: absolute; left: 24px; right: 24px; bottom: 34px;'))
screens['F5-Coach'] = box('background: #0E0E0E;', photo('summary', 'width: 780px; height: 1688px; left: -300px; top: -330px;', .5), shade('linear-gradient(180deg, rgba(14,14,14,0.4) 0%, rgba(14,14,14,0.78) 34%, #0E0E0E 56%)'),
    row(cmark(W2, D, 30), t(18, 600, W2, 'Coach', '', 'h1'), x='position: absolute; left: 24px; right: 24px; top: 58px;', gap=11),
    col(box('align-self: flex-end; max-width: 270px; background: #FFFFFF; border-radius: 22px 22px 6px 22px; padding: 13px 17px;', t(16, 500, '#111111', Q, 'line-height: 23px;')),
        t(14, 500, '#C9CDD3', 'Checked Tuesday\'s run and this week\'s plan'), t(18, 400, W2, AN, 'line-height: 27px;'), swapT(W2, '#C9CDD3', LN2, 26, W2, '#111111', '#3A3A3A', W2), x='position: absolute; left: 24px; right: 24px; bottom: 168px;', gap=16),  #F5
    composer('rgba(0,0,0,0.4)', '#6B7280', W2, 26, W2, '#111111').replace('bottom: 30px', 'bottom: 92px'), nav4('talk', False))

# ---------------------------------------------------------------- G: Logbook leads, with Road's photograph and thin figures
def askG(text):
    return box(f'width: 100%; box-sizing: border-box; font-family: inherit; text-align: left; background: transparent; border: 0; border-top: 1px solid {LINE}; border-bottom: 1px solid {LINE}; min-height: 50px; padding: 0; display: flex; align-items: center; gap: 12px; cursor: pointer;', cmark(INK, '#111111', 24), t(15, 600, INK, text, 'flex: 1;'), ic('fwd', G, 18, 2), tag='button')
screens['G1-Today'] = box(f'background: {BG};', photo('summary', 'height: 683px; top: -306px;'),
    box(f'position: absolute; left: 0; top: 0; width: 390px; height: 378px; background: linear-gradient(180deg, rgba(18,18,18,0.45) 0%, rgba(18,18,18,0.05) 28%, rgba(18,18,18,0.18) 48%, {BG} 61%);'),
    col(row(t(15, 500, G, 'Thursday 14 January'), t(15, 500, G, '45 days to go'), x='justify-content: space-between;'),
        t(40, 700, INK, 'Four hard kilometres today.', 'letter-spacing: -1.6px; line-height: 43px; margin-top: 12px;', 'h1'),
        t(17, 400, '#CDD0D5', 'You kept Tuesday slow. Start at 4:55 and let the rest come down.', 'line-height: 26px; margin: 12px 0 18px;'),
        stepsT(INK, G, LINE, 42), btn('Start', f'width: 100%; background: {INK}; color: #111111; border-radius: 4px; margin-top: 20px; min-height: 58px;'),
        box('margin-top: 14px;', askG('Ask about this session')), x='position: absolute; left: 24px; right: 24px; top: 232px;'), navB('Today'))
def dayG(d, n, s, p, r, st, last):
    c = INK if st != 'rest' else G
    if st == 'today':
        return row(t(15, 700, '#111111', f'{d} {n}', 'width: 72px;' + num), col(t(18, 700, '#111111', s), t(14, 500, '#3D3D3D', '4 &times; 1 km at 4:50'), x='flex: 1;', gap=1), t(16, 700, '#111111', p, 'width: 44px; text-align: right;' + num), t(16, 500, '#3D3D3D', 'today', 'width: 58px; text-align: right;'), x=f'min-height: 64px; background: {INK}; margin: 0 -24px; padding: 0 24px;')
    return ln(t(15, 500, G, f'{d} {n}', 'width: 72px;' + num), t(17, 600 if st == 'done' else 500, c, s, 'flex: 1;'), t(16, 300, G if st != 'next' else INK, p or '', 'width: 44px; text-align: right;' + num), t(16, 700, INK, r, 'width: 58px; text-align: right;' + num), h=40 if st == 'rest' else 48, last=last)
screens['G2-Plan'] = box(f'background: {BG};', photo('onboarding', 'height: 300px; object-position: 50% 0%;', .4), box(f'position: absolute; left: 0; top: 0; width: 390px; height: 301px; background: linear-gradient(180deg, rgba(18,18,18,0.5) 0%, rgba(18,18,18,0.55) 50%, {BG} 100%);'),
    col(t(15, 500, '#D5D8DD', 'Week 6 of 12'), t(40, 700, INK, 'Half marathon in 45 days.', 'letter-spacing: -1.6px; line-height: 43px; margin-top: 12px;', 'h1'),
    row(t(14, 500, G, '11 to 17 January', 'flex: 1;'), t(14, 500, G, 'Plan', 'width: 44px; text-align: right;'), t(14, 500, G, 'Ran', 'width: 58px; text-align: right;'), x='height: 32px; margin-top: 18px;'),
    *[dayG(*w, i == 6) for i, w in enumerate(WEEK)],
    row(t(16, 700, INK, 'Total', 'flex: 1;'), t(16, 300, INK, '35', 'width: 44px; text-align: right;' + num), t(16, 700, INK, '6.1', 'width: 58px; text-align: right;' + num), x='height: 42px;'),
    row(*[col(box(f'width: 100%; height: {int(v*1.0)}px; background: {INK if i == 5 else ("#8B9099" if i < 5 else "#3E3E3E")};'), t(13, 700 if i == 5 else 500, INK if i == 5 else G, str(i+1)), x='flex: 1; justify-content: flex-end; align-items: center;', gap=4) for i, v in enumerate(VOL)], x='height: 64px; align-items: flex-end; margin: 4px 0 12px;', gap=5),
    askG('Sunday is your longest run so far'), x='position: absolute; left: 24px; right: 24px; top: 58px;'), navB('Plan'))
screens['G3-Running'] = box('background: #0A0A0A;', col(row(t(18, 700, INK, 'Rep 3 of 4'), t(18, 400, G, '5.22 km, 27:45', num), x='justify-content: space-between;'),
    t(160, 200, INK, '4:52', 'letter-spacing: -9px; line-height: 156px; margin: 50px 0 0 -9px;' + num, 'h1'), t(22, 600, INK, 'Good. Stay there.', 'margin-top: 12px;'), t(17, 400, G, 'Between 4:45 and 4:55 a kilometre', 'margin-top: 6px;'),
    x='position: absolute; left: 24px; right: 24px; top: 62px;'),
    col(ln(t(17, 500, G, 'Left in this rep', 'flex: 1;'), t(30, 300, INK, '380 m', num), h=64), ln(t(17, 500, G, 'Then', 'flex: 1;'), t(22, 300, INK, '90 s jog'), h=56), ln(t(17, 500, G, 'Heart rate', 'flex: 1;'), t(22, 300, INK, '168', num), h=56, last=True),
        row(btn('Pause', f'flex: 2; background: {INK}; color: #111111; border-radius: 4px; min-height: 68px; font-size: 19px;'), btn('Skip rep', f'flex: 1; background: transparent; color: {INK}; border: 1px solid #6B7280; border-radius: 4px; min-height: 68px;'), x='margin-top: 28px;', gap=10), x='position: absolute; left: 24px; right: 24px; bottom: 40px;'))
screens['G4-Finished'] = box(f'background: {BG};', photo('in-run', 'height: 250px; object-position: 50% 0%;', .4), box(f'position: absolute; left: 0; top: 0; width: 390px; height: 251px; background: linear-gradient(180deg, rgba(18,18,18,0.5) 0%, rgba(18,18,18,0.5) 45%, {BG} 100%);'),
    col(row(t(15, 500, '#D5D8DD', 'Threshold, just now'), ib('x', 'Close', INK, 'margin-right: -12px;'), x='justify-content: space-between; height: 24px;'),
    t(40, 700, INK, 'Your last rep was the quickest.', 'letter-spacing: -1.6px; line-height: 43px; margin-top: 10px;', 'h1'), t(17, 400, '#CDD0D5', 'All four were inside 4:45 to 4:55, five seconds apart. Next Thursday can go to five.', 'line-height: 26px; margin: 12px 0 18px;'),
    row(*[col(t(21, 300, INK, a, 'letter-spacing: -0.6px;' + num), t(14, 500, G, b), x='flex: 1;', gap=2) for a, b in (('8.02', 'km'), ('42:49', 'time'), ('5:20', 'per km'), ('162', 'avg bpm'), ('612', 'kcal'))], x='margin-bottom: 18px;'),
    repsT(INK, G, LINE, 40),
    t(17, 700, INK, 'How did it feel?', 'margin: 10px 0 10px;'), feel('transparent', INK, '#6B7280', 2, 4, INK), btn('Done', f'width: 100%; background: {INK}; color: #111111; border-radius: 4px; margin-top: 18px;'), x='position: absolute; left: 24px; right: 24px; top: 58px;'))
screens['G5-Coach'] = box(f'background: {BG};', photo('summary', 'width: 780px; height: 1688px; left: -300px; top: -330px;', .32), shade(f'linear-gradient(180deg, rgba(18,18,18,0.45) 0%, rgba(18,18,18,0.8) 30%, {BG} 52%)'),
    col(t(15, 500, '#D5D8DD', 'Coach, today'), t(24, 600, INK, Q, 'line-height: 32px; letter-spacing: -0.5px; margin-top: 14px;', 'h1'), box(f'height: 1px; background: {LINE}; margin: 22px 0;'),
    t(18, 400, '#DADCE0', AN, 'line-height: 28px;'), t(14, 500, G, "From Tuesday's run and this week's plan", 'margin: 14px 0 20px;'),
    swapT(INK, G, LINE, 4, INK, '#111111', 'transparent', INK, 'border: 1px solid #6B7280;'), x='position: absolute; left: 24px; right: 24px; top: 62px;'),
    composer('#1C1C1C', '#6B7280', INK, 4, INK, '#111111').replace('bottom: 30px', 'bottom: 88px'), navB('Coach'))

# ---------------------------------------------------------------- output
# usage: build.py <blob json> [<the canvas index as served>]
# With an index, rows it does not hold yet are added below what is there and nothing already placed is moved.
ROOT = "position: relative; width: 390px; height: 844px; overflow: hidden; font-family: Inter, system-ui, sans-serif; -webkit-font-smoothing: antialiased; "
def wrap(name, html):
    title = name.split('-', 1)[1].replace('-', ' ')
    html = html.replace('<div style="', f'<div style="{ROOT}', 1)
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@200;300;400;500;600;700;800&display=swap">
<style>
body{{margin:0}}
a{{color:#C0C0C0}}a:hover{{color:#FFFFFF}}
</style>
</helmet>
{html}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":844}}}}'>
class Component extends DCLogic {{
renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
'''
def fill(s, f):
    for n in ('summary', 'onboarding', 'in-run'): s = s.replace(IMG(n), f(n))
    return s
DIR = {'A': 'A. Road: the photograph leads', 'B': 'B. Logbook: words and tables', 'C': 'C. Shape: you see the session',
       'D': "D. Mix, Shape leads: C's layout with A's photograph and thin numerals", 'E': "E. Mix, Road leads: A's layout with C's blocks",
       'F': "F. Mix, Road leads: A's layout with B's tables", 'G': "G. Mix, Logbook leads: B's layout with A's photograph and thin figures"}
fname = lambda n: 'Main.dc.html' if n == 'A1-Today' else n + '.dc.html'
rows = {L: [n for n in screens if n[0] == L] for L in DIR}
base = json.load(open(sys.argv[2])) if len(sys.argv) > 2 else None
if base:
    index = base; boards, order, notes = base['boards'], base['order'], base['notes']
    todo = [L for L in rows if not all(fname(n) in boards for n in rows[L])]
    y0 = max(b['y'] + b['h'] for b in boards.values()) + 396; x0 = min(b['x'] for b in boards.values())
else:
    boards, order, notes = {}, [], {}; todo = list(rows); y0 = x0 = 0
    index = {'v': 3, 'createdOnFiles': {'v': 1, 'at': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}, 'title': 'Run 2.0.0 design directions', 'launch': {'view': 'canvas'}, 'pages': [], 'boards': boards, 'order': order, 'notes': notes, 'designSystems': []}
new = []
for r, L in enumerate(todo):
    y = y0 + r * 1240
    notes['t' + L] = {'x': x0, 'y': y - 250, 'text': DIR[L], 'kind': 'title1', 'maxW': len(rows[L]) * 470 - 80}
    for c, n in enumerate(rows[L]):
        f = fname(n)
        boards[f] = {'x': x0 + c * 470, 'y': y, 'w': 390, 'h': 844, 'title': n.split('-')[0] + ' ' + n.split('-', 1)[1].replace('-', ' '), 'radius': 40}; order.append(f); new.append(f)
        open(os.path.join(P, f), 'w', encoding='utf8', newline='\n').write(fill(wrap(n, screens[n]), lambda k: blobs.get(k, 'MISSING')))
json.dump(index, open(os.path.join(P, 'canvas.json'), 'w', newline='\n'), indent=1)
faces = ''.join(f"@font-face{{font-family:Inter;font-weight:{w};src:url(fonts/Inter-{n}.ttf)}}" for w, n in ((200, 'Thin'), (300, 'Light'), (400, 'Regular'), (500, 'Medium'), (600, 'SemiBold'), (700, 'Bold'), (800, 'ExtraBold')))
for L in todo:   # local look: three screens to a sheet, the app's own Inter, so weight 200 draws as Thin as it will in Flutter
    for i in range(0, len(rows[L]), 3):
        body = ''.join(f'<div>{fill(screens[n].replace(chr(60)+"div style="+chr(34), chr(60)+"div style="+chr(34)+ROOT, 1), lambda k: k + ".jpg")}</div>' for n in rows[L][i:i+3])
        open(os.path.join(HERE, f'preview{L}{i//3}.html'), 'w', encoding='utf8').write(f'<meta charset=utf-8><style>{faces}body{{margin:20px;background:#5a1e1e}}</style><div style="display:flex;gap:24px">{body}</div>')
print(len(screens), 'screens;', 'new files:', ' '.join(new) or 'none')
