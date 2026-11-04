"""Download Google Material Symbols and convert them to WoW-ready TGA icons.

Usage (Python with PyMuPDF and Pillow):
    python dev\\tools\\icons.py <AddonMediaDir> <name> [<name> ...]
e.g.
    python dev\\tools\\icons.py EverCore\\Media\\Icons close search

Each icon is saved as <name>.svg (original) and <name>.tga: white, antialiased
32x32, straight alpha, uncompressed 32-bit BGRA with a top-left origin, so
addons can tint it with SetVertexColor. Record new names in SOURCES.txt.
"""
import os
import sys
import urllib.request

import pymupdf as fitz
from PIL import Image

SIZE = 32
URL = ("https://raw.githubusercontent.com/google/material-design-icons/master/"
       "symbols/web/{0}/materialsymbolsoutlined/{0}_24px.svg")


def fetch(name):
    with urllib.request.urlopen(URL.format(name), timeout=30) as response:
        return response.read()


def rasterize(svg):
    doc = fitz.open(stream=svg, filetype="svg")
    page = doc[0]
    zoom = SIZE / max(page.rect.width, page.rect.height)
    pix = page.get_pixmap(matrix=fitz.Matrix(zoom, zoom), alpha=True)
    image = Image.frombytes("RGBA", (pix.width, pix.height), pix.samples)
    if image.size != (SIZE, SIZE):
        image = image.resize((SIZE, SIZE), Image.LANCZOS)
    alpha = image.getchannel("A")
    white = Image.new("RGBA", image.size, (255, 255, 255, 0))
    white.putalpha(alpha)
    return white


def write_tga(image, path):
    header = bytearray(18)
    header[2] = 2                      # uncompressed true-colour
    header[12:14] = SIZE.to_bytes(2, "little")
    header[14:16] = SIZE.to_bytes(2, "little")
    header[16] = 32                    # bits per pixel
    header[17] = 0x28                  # 8 alpha bits, top-left origin
    r, g, b, a = image.split()
    body = Image.merge("RGBA", (b, g, r, a)).tobytes()
    with open(path, "wb") as handle:
        handle.write(bytes(header) + body)


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 1
    out = argv[1]
    os.makedirs(out, exist_ok=True)
    for name in argv[2:]:
        svg = fetch(name)
        with open(os.path.join(out, name + ".svg"), "wb") as handle:
            handle.write(svg)
        write_tga(rasterize(svg), os.path.join(out, name + ".tga"))
        print("wrote", name)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
