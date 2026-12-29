"""Makes the Android themes and icons from the iPhone app's, so the two always match. Run from the repo's top folder."""
import glob, os, re
import xml.etree.ElementTree as ET

res = 'android/app/src/main/res/drawable/'
N = '{http://www.w3.org/2000/svg}'
KEEP = {'stroke': 'none', 'fill': 'black', 'stroke-width': '1', 'stroke-linecap': 'butt', 'stroke-linejoin': 'miter', 'fill-rule': 'nonzero'}
f = lambda v: ('%.3f' % float(v)).rstrip('0').rstrip('.')

def path(el):
    g = lambda k, d=0: float(el.get(k, d))
    t = el.tag.replace(N, '')
    if t == 'path': return el.get('d')
    if t in ('circle', 'ellipse'):
        rx = g('r') if t == 'circle' else g('rx'); ry = g('r') if t == 'circle' else g('ry')
        return f"M{f(g('cx')-rx)},{f(g('cy'))}a{f(rx)},{f(ry)} 0 1,0 {f(2*rx)},0a{f(rx)},{f(ry)} 0 1,0 {f(-2*rx)},0z"
    if t == 'rect':
        x, y, w, h = g('x'), g('y'), g('width'), g('height'); rx = g('rx', el.get('ry', 0)); ry = g('ry', rx)
        if not rx: return f'M{f(x)},{f(y)}h{f(w)}v{f(h)}h{f(-w)}z'
        a = lambda dx, dy: f'a{f(rx)},{f(ry)} 0 0,1 {f(dx)},{f(dy)}'
        return f'M{f(x+rx)},{f(y)}h{f(w-2*rx)}{a(rx,ry)}v{f(h-2*ry)}{a(-rx,ry)}h{f(2*rx-w)}{a(-rx,-ry)}v{f(2*ry-h)}{a(rx,-ry)}z'
    raise ValueError(t)

def walk(el, style, out, depth=1):
    style = {**style, **{k: el.get(k) for k in KEEP if el.get(k)}}
    pad = '    ' * depth
    t = el.get('transform')
    if t:
        m = re.fullmatch(r'rotate\(([^)]+)\)', t.strip()); assert m, t
        n = [float(x) for x in re.split(r'[ ,]+', m[1].strip())] + [0, 0]
        out.append(f'{pad}<group android:rotation="{f(n[0])}" android:pivotX="{f(n[1])}" android:pivotY="{f(n[2])}">')
    if el.tag in (N + 'svg', N + 'g'):
        for c in el: walk(c, style, out, depth + 1 if t else depth)
    else:
        a = [f'android:pathData="{path(el)}"']
        if style['fill'] != 'none':
            a.append('android:fillColor="#000000"')
            if style['fill-rule'] == 'evenodd': a.append('android:fillType="evenOdd"')
        if style['stroke'] != 'none':
            a += ['android:strokeColor="#000000"', f'android:strokeWidth="{style["stroke-width"]}"',
                  f'android:strokeLineCap="{style["stroke-linecap"]}"', f'android:strokeLineJoin="{style["stroke-linejoin"]}"']
        out.append(f'{pad}<path {" ".join(a)} />')
    if t: out.append(pad + '</group>')

names = []
for file in sorted(glob.glob('Shared/Assets.xcassets/icon-*.imageset/*.svg')):
    name = os.path.basename(file)[:-4]; root = ET.parse(file).getroot()
    x, y, w, h = root.get('viewBox').split(); assert x == y == '0'
    out = []; walk(root, KEEP, out)
    open(res + 'icon_' + name.replace('-', '_') + '.xml', 'w').write(
        f'<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" '
        f'android:viewportWidth="{w}" android:viewportHeight="{h}">\n' + '\n'.join(out) + '\n</vector>\n')
    names.append(name)

swift = open('Shared/Theme.swift').read()
water = {k: re.search(k + r'\s*=\s*Color\(hex: (0x\w+)\)', swift)[1] for k in ('waterOnLight', 'waterOnDark')}
def colour(v):
    v = v.strip()
    if v == '.clear': return 'Color.Transparent'
    if v == '.white': return 'Color.White'
    if v == '.black': return 'Color.Black'
    if v in water: v = f'Color(hex: {water[v]})'
    return 'Color(0xFF%s)' % re.fullmatch(r'Color\(hex: 0x(\w{6})\)', v)[1]
themes = []
for name, body in re.findall(r'static let (\w+) = Theme\((.*?)\n?\)\n\n?(?=    ///|    static|\}|    //)', swift, re.S):
    body = re.sub(r'\s+', ' ', body); body = body + ')' if body.count('(') > body.count(')') else body
    args = []
    for k, v in re.findall(r'(\w+): (\[.*?\]|Color\(hex: \w+\)|[.\w]+)(?:,|$|\))', body):
        if v.startswith('['): v = 'listOf(' + ', '.join(colour(c) for c in re.findall(r'Color\(hex: \w+\)|\.\w+', v)) + ')'
        elif v in ('true', 'false'): pass
        else: v = colour(v)
        args.append(f'{k} = {v}')
    themes.append(f'    val {name} = Theme(\n        ' + ',\n        '.join(args) + ',\n    )')
open('android/app/src/main/java/com/hanson/trackr/Themes.kt', 'w').write(
    '// Made by tools/from_ios.py from the iPhone app. Change the colours there.\npackage com.hanson.trackr\n\n'
    'import androidx.compose.ui.graphics.Color\n\nobject Themes {\n' + '\n\n'.join(themes) + '\n}\n')
print(len(names), 'icons,', len(themes), 'themes')
