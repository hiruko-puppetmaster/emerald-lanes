"""Tiny pure-Python RGBA pixel canvas + PNG writer (no third-party deps)."""
import struct
import zlib


def hexc(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def mix(c1, c2, t):
    return tuple(int(round(c1[i] + (c2[i] - c1[i]) * t)) for i in range(4))


class Img:
    def __init__(self, w, h, fill=None):
        self.w = w
        self.h = h
        self.p = [list(fill) if fill else (0, 0, 0, 0)] * 0  # placeholder
        row = fill if fill else (0, 0, 0, 0)
        self.p = [[row] * w for _ in range(h)]

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.p[y][x]
        return (0, 0, 0, 0)

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[y][x] = c if len(c) == 4 else (c[0], c[1], c[2], 255)

    def rect(self, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.set(xx, yy, c)

    def blit(self, src, ox, oy):
        for y in range(src.h):
            for x in range(src.w):
                c = src.p[y][x]
                if c[3] > 0:
                    self.set(ox + x, oy + y, c)

    def flipped_h(self):
        out = Img(self.w, self.h)
        for y in range(self.h):
            for x in range(self.w):
                out.p[y][self.w - 1 - x] = self.p[y][x]
        return out

    def crop(self, x, y, w, h):
        out = Img(w, h)
        for yy in range(h):
            for xx in range(w):
                out.p[yy][xx] = self.get(x + xx, y + yy)
        return out

    def scaled(self, k):
        out = Img(self.w * k, self.h * k)
        for y in range(self.h):
            for x in range(self.w):
                c = self.p[y][x]
                if c[3] > 0:
                    for yy in range(k):
                        for xx in range(k):
                            out.p[y * k + yy][x * k + xx] = c
        return out

    def to_white(self, alpha=255):
        out = Img(self.w, self.h)
        for y in range(self.h):
            for x in range(self.w):
                c = self.p[y][x]
                if c[3] > 0:
                    out.p[y][x] = (255, 255, 255, alpha)
        return out

    def save(self, path, rgb=False):
        raw = bytearray()
        for row in self.p:
            raw.append(0)
            if rgb:
                for (r, g, b, a) in row:
                    raw += bytes((r, g, b))
            else:
                for (r, g, b, a) in row:
                    raw += bytes((r, g, b, a))
        def chunk(tag, data):
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        png = b"\x89PNG\r\n\x1a\n"
        png += chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 2 if rgb else 6, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        png += chunk(b"IEND", b"")
        with open(path, "wb") as f:
            f.write(png)


def from_ascii(rows, pal, w=24, h=24, transparent=". "):
    img = Img(w, h)
    for y, row in enumerate(rows[:h]):
        row = row.rstrip("\n")
        if len(row) > w:
            raise ValueError("row %d too wide (%d>%d): %r" % (y, len(row), w, row))
        for x, ch in enumerate(row):
            if ch in transparent:
                continue
            if ch not in pal:
                raise KeyError("char %r not in palette (row %d)" % (ch, y))
            img.p[y][x] = pal[ch] if len(pal[ch]) == 4 else (pal[ch][0], pal[ch][1], pal[ch][2], 255)
    return img


def outline(img, col, diagonal=False):
    """Add a 1px outline around opaque pixels (in place)."""
    src = [row[:] for row in img.p]
    dirs = [(-1, 0), (1, 0), (0, -1), (0, 1)]
    if diagonal:
        dirs += [(-1, -1), (1, -1), (-1, 1), (1, 1)]
    for y in range(img.h):
        for x in range(img.w):
            if src[y][x][3] == 0:
                for dx, dy in dirs:
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < img.w and 0 <= ny < img.h and src[ny][nx][3] > 0:
                        img.p[y][x] = col
                        break
    return img


def recolor(img, mapping):
    out = Img(img.w, img.h)
    for y in range(img.h):
        for x in range(img.w):
            c = img.p[y][x]
            out.p[y][x] = mapping.get(c, c)
    return out


def pal_swap(pal, swaps):
    p = dict(pal)
    p.update(swaps)
    return p
