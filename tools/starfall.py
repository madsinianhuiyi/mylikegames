"""Build Starfall, an original game for a vertical 8080 arcade board.
Only the four socket names and the machine identifier are board-specific.
Run python3 tools/starfall.py to rebuild the bundled game.
"""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

code = bytearray()
labels = {}
fixups = []


def emit(*data):
    code.extend(data)


def label(name):
    labels[name] = len(code)


def op(command, address):
    emit(command)
    if isinstance(address, str):
        fixups.append((len(code), address))
        address = 0
    emit(address & 255, address >> 8)


def call(name):
    op(0xcd, name)


def store(address, value):
    emit(0x3e, value)
    op(0x32, address)


def point(x, row):
    return 0x2400 + x * 32 + row


FONT = dict(S="9,21,21,21,18", T="16,16,31,16,16", A="15,20,20,20,15",
            R="31,20,22,21,8", F="31,20,20,16,16", L="31,1,1,1,1",
            C="14,17,17,17,10", O="14,17,17,17,14", I="17,17,31,17,17",
            N="31,8,4,2,31", P="31,20,20,20,8", Y="16,8,7,8,16",
            W="30,1,6,1,30", E="31,21,21,21,17", V="28,2,1,2,28",
            G="14,17,21,21,6", M="31,8,4,8,31")


def text(line, row, scale=1):
    x = 112 - (len(line)*6-1)*scale//2
    for char in line:
        if char != ' ':
            for i, bits in enumerate(map(int, FONT[char].split(','))):
                mask = sum(((1 << scale)-1) << (j*scale) for j in range(5) if bits & 1 << j)
                for a in range(scale):
                    for y in range((scale*5+7)//8):
                        op(0x21, point(x+i*scale+a, row+y))
                        emit(0x36, mask >> (8*y) & 255)
        x += 6*scale


X, SX, SY, TICK, SCORE, LIFE, SEED = range(0x2000, 0x2007)
emit(0xf3)
op(0x31, 0x23ff)
label('title')
call('clear')
text('STARFALL', 21, 3)
for i in range(32):
    op(0x21, point(5 + (i*71)%212, 3 + (i*13)%16))
    emit(0x36, (1 << (i % 8)))
text('COIN', 9, 2)
label('coin')
emit(0xdb, 1, 0xe6, 1)
op(0xc2, 'coin')
call('clear')
text('START', 19, 3)
label('start')
emit(0xdb, 1, 0xe6, 4)
op(0xca, 'start')
call('clear')
store(X, 99)
store(SX, 109)
store(SY, 27)
store(TICK, 0)
store(SCORE, 5)
store(LIFE, 3)
store(SEED, 71)
for x in range(5, 220, 7):
    op(0x21, point(x, 1))
    emit(0x36, 1)
for x in (188, 198, 208):
    op(0x21, point(x, 30))
    emit(0x06, 6, 0x0e, 0x7e)
    call('bar')
label('frame')
emit(0x0e, 0)
call('paddle')
emit(0xdb, 1, 0xe6, 32)
op(0xca, 'right')
op(0x3a, X)
emit(0xfe, 4)
op(0xda, 'right')
emit(0xd6, 3)
op(0x32, X)
label('right')
emit(0xdb, 1, 0xe6, 64)
op(0xca, 'draw')
op(0x3a, X)
emit(0xfe, 194)
op(0xd2, 'draw')
emit(0xc6, 3)
op(0x32, X)
label('draw')
emit(0x0e, 0x3c)
call('paddle')
op(0x21, TICK)
emit(0x34, 0x7e, 0xfe, 4)
op(0xda, 'wait')
emit(0x36, 0)
call('pos')
emit(0x06, 7, 0x0e, 0)
call('bar')
op(0x21, SY)
emit(0x35, 0x7e, 0xfe, 2)
op(0xc2, 'star')
op(0x3a, SX)
emit(0xc6, 6, 0x47)
op(0x3a, X)
emit(0x4f, 0x78, 0x91, 0xfe, 31)
op(0xd2, 'miss')
op(0x3a, SCORE)
emit(0x57, 0xc6, 9)
op(0x32, SCORE)
emit(0x7a)
call('mark')
emit(0x06, 6, 0x0e, 0x3c)
call('bar')
op(0x3a, SCORE)
emit(0xfe, 149)
op(0xda, 'new')
call('clear')
text('WIN', 15, 3)
op(0xc3, 'again')
label('miss')
op(0x21, LIFE)
emit(0x35)
op(0xca, 'end')
emit(0x7e, 0x87, 0x47, 0x87, 0x87, 0x80, 0xc6, 188)
call('mark')
emit(0x06, 6, 0x0e, 0)
call('bar')
label('new')
store(SY, 27)
op(0x3a, SEED)
emit(0x47, 0x87, 0x87, 0x80, 0xc6, 37)
op(0x32, SEED)
emit(0xfe, 205)
op(0xda, 'place')
emit(0xd6, 100)
label('place')
emit(0xc6, 5)
op(0x32, SX)
label('star')
call('pos')
op(0x11, 32)
for v in [0x18, 0x1c, 0x3e, 0xff, 0x3e, 0x1c, 0x18]:
    emit(0x36, v, 0x19)
label('wait')
call('delay')
op(0xc3, 'frame')
label('end')
call('clear')
text('GAME OVER', 15, 3)
label('again')
emit(0x16, 120)
label('pause')
call('delay')
emit(0x15)
op(0xc2, 'pause')
op(0xc3, 'title')
label('delay')
op(1, 1210)
label('spin')
emit(0x0b, 0x78, 0xb1)
op(0xc2, 'spin')
emit(0xc9)
label('clear')
op(0x21, 0x2400)
label('blank')
emit(0x36, 0, 0x23, 0x7c, 0xfe, 0x40)
op(0xc2, 'blank')
emit(0xc9)
label('pos')
op(0x3a, SY)
emit(0x5f, 0x16, 0x24)
op(0x3a, SX)
op(0xc3, 'calc')
label('mark')
op(0x11, 0x241e)
label('calc')
emit(0x6f, 0x26, 0, *([0x29]*5), 0x19, 0xc9)
label('paddle')
op(0x3a, X)
op(0x11, 0x2402)
call('calc')
emit(0x06, 25)
label('bar')
op(0x11, 32)
label('line')
emit(0x71, 0x19, 0x05)
op(0xc2, 'line')
emit(0xc9)
for offset, name in fixups:
    code[offset:offset+2] = labels[name].to_bytes(2, 'little')
assert len(code) <= 8192
rom = code.ljust(8192, b'\xff')
with ZipFile(Path(__file__).resolve().parents[1]/'fc/assets/retro/starfall.zip', 'w') as archive:
    for index, socket in enumerate('hgfe'):
        archive.writestr(ZipInfo('invaders.'+socket), rom[index*2048:(index+1)*2048], ZIP_DEFLATED)
