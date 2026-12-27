"""Pixels of a screenshot converted to BMP by `sips -s format bmp`, and PNG crops of it for looking at."""
import struct
import zlib


class Bitmap:
    def __init__(self, path):
        data = open(path, 'rb').read()
        self.offset = struct.unpack_from('<I', data, 10)[0]
        width, signed_height, _, bits = struct.unpack_from('<iiHH', data, 18)
        self.width, self.height = width, abs(signed_height)
        self.bottom_up = signed_height > 0
        self.bytes_per_pixel = bits // 8
        self.row_bytes = (width * bits + 31) // 32 * 4
        self.data = data

    def pixel(self, x, y):
        """(red, green, blue) at a pixel, clamped to the picture."""
        x = max(0, min(self.width - 1, x))
        y = max(0, min(self.height - 1, y))
        row = self.height - 1 - y if self.bottom_up else y
        index = self.offset + row * self.row_bytes + x * self.bytes_per_pixel
        blue, green, red = self.data[index], self.data[index + 1], self.data[index + 2]
        return red, green, blue

    def write_png(self, path, left, top, right, bottom, zoom=1):
        """The pixels from (left, top) up to (right, bottom), each drawn zoom × zoom."""
        rows = []
        for y in range(top, bottom):
            line = bytearray()
            for x in range(left, right):
                line += bytes(self.pixel(x, y)) * zoom
            rows.extend([b'\x00' + bytes(line)] * zoom)
        width, height = (right - left) * zoom, (bottom - top) * zoom

        def chunk(kind, body):
            return struct.pack('>I', len(body)) + kind + body + struct.pack('>I', zlib.crc32(kind + body) & 0xffffffff)
        with open(path, 'wb') as png:
            png.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 2, 0, 0, 0)) +
                      chunk(b'IDAT', zlib.compress(b''.join(rows), 6)) + chunk(b'IEND', b''))


def hex_colour(colour):
    return '#%02X%02X%02X' % tuple(colour)


def distance(first, second):
    return sum(abs(a - b) for a, b in zip(first, second))
