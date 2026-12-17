import re
from fontTools.ttLib import TTFont, TTCollection
from fontTools import subset
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.ttLib.tables._g_l_y_f import table__g_l_y_f
from fontTools.ttLib import newTable
import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT=os.path.join(ROOT,'addon','ForeverMobile','fuentes')+os.sep
ADD=os.path.join(ROOT,'addon','ForeverMobile')+os.sep

def rename(font, fam):
    for rec in font['name'].names:
        if rec.nameID in (1,4,16,21): rec.string = fam
        elif rec.nameID == 6: rec.string = fam.replace(' ','')
        elif rec.nameID == 3: rec.string = fam + ' subset'

def do_subset(font, text, unicodes):
    opt = subset.Options(); opt.layout_features=['*']; opt.name_IDs=['*']; opt.notdef_outline=True
    opt.glyph_names=False; opt.hinting=False; opt.desubroutinize=True
    s = subset.Subsetter(opt); s.populate(text=text, unicodes=unicodes); s.subset(font)

def cff_to_ttf(font):
    gs = font.getGlyphSet(); order = font.getGlyphOrder()
    glyf = newTable('glyf'); glyf.glyphOrder = order; glyf.glyphs = {}
    for name in order:
        pen = TTGlyphPen(gs); gs[name].draw(Cu2QuPen(pen, 1.0, reverse_direction=True)); glyf.glyphs[name] = pen.glyph()
    font['glyf'] = glyf; font['loca'] = newTable('loca')
    font['maxp'] = newTable('maxp'); m = font['maxp']; m.tableVersion = 0x00010000
    for a in ('maxZones','maxTwilightPoints','maxStorage','maxFunctionDefs','maxInstructionDefs','maxStackElements','maxSizeOfInstructions','maxComponentElements'):
        setattr(m, a, 0)
    m.maxZones = 1; m.numGlyphs = len(order)
    del font['CFF ']
    if 'VORG' in font: del font['VORG']
    font['head'].glyphDataFormat = 0; font['head'].indexToLocFormat = 0
    font.sfntVersion = '\x00\x01\x00\x00'
    p = font['post']; p.formatType = 3.0; p.extraNames=[]; p.mapping={}
    for a in ('maxMemType42','minMemType42','maxMemType1','minMemType1'): setattr(p, a, 0)
    glyf.compile(font); font['maxp'].recalc(font)

basic = list(range(0x20,0x7f)) + list(range(0xa0,0x180)) + list(range(0x2000,0x2070)) + [0x20ac, 0x2026]
# Cirílico
f = TTFont('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf')
do_subset(f, '', basic + list(range(0x400,0x530)))
rename(f, 'FM Cirilico'); f.save(OUT+'cirilico.ttf')
# Chino: todos los caracteres de la traducción + nombres de idioma
zh = open(ADD+'Locales/zh.lua',encoding='utf-8').read() + open(ADD+'Locale.lua',encoding='utf-8').read() + open(ADD+'Musica.lua',encoding='utf-8').read()
chars = ''.join(sorted(set(c for c in zh if ord(c) > 0x2e80)))
print('caracteres CJK', len(chars))
coll = TTCollection('/usr/share/fonts/opentype/noto/NotoSansCJK-Medium.ttc')
f = None
for ft in coll.fonts:
    nm = ft['name'].getDebugName(1)
    if 'SC' in nm and 'Mono' not in nm: f = ft; break
print('base', f['name'].getDebugName(4))
do_subset(f, chars, basic + list(range(0x3000,0x3040)) + list(range(0xff00,0xff70)))
cff_to_ttf(f)
rename(f, 'FM Chino'); f.save(OUT+'chino.ttf')
