"""Arka planı temizlenmiş bir grup görselini ayrı figürlere böler (geliştirme aracı).

Kullanım:
    python tools/split_sprite.py art/clean/komsu_aile.png art/clean anne baba cocuk -

Birbirine değmeyen her figür ayrı bir PNG olur. Figürler soldan sağa sıralanır ve
verilen adlarla `<kaynak adı>_<ad>.png` olarak yazılır; ad yerine "-" yazılan figür
atlanır. Yalnızca Pillow kullanır, ağ kullanmaz.
"""
import pathlib
import sys
from collections import deque

from PIL import Image

SOLID = 128  # figürün gövdesi sayılan en düşük alfa
MIN_PIXELS = 2000  # bundan küçük adacıklar lekedir, en yakın figüre de katılmaz
EDGE = 6  # yarı saydam kenar pikselleri en fazla bu kadar uzaktaki figüre verilir
PAD = 8


def label(alpha: bytes, w: int, h: int) -> tuple[list[int], list[int]]:
    """4-komşuluklu bağlı bileşenler. (piksel -> etiket, etiket -> piksel sayısı)."""
    labels = [0] * (w * h)
    sizes = [0]
    for start in range(w * h):
        if alpha[start] < SOLID or labels[start]:
            continue
        current = len(sizes)
        sizes.append(0)
        labels[start] = current
        queue = deque([start])
        while queue:
            p = queue.popleft()
            sizes[current] += 1
            x = p % w
            for n in (p - w, p + w, p - 1 if x else -1, p + 1 if x < w - 1 else -1):
                if 0 <= n < w * h and not labels[n] and alpha[n] >= SOLID:
                    labels[n] = current
                    queue.append(n)
    return labels, sizes


def grow(labels: list[int], alpha: bytes, w: int, h: int, keep: set[int]) -> None:
    """Yarı saydam kenar piksellerini en yakın figüre verir (EDGE adım)."""
    frontier = [p for p, l in enumerate(labels) if l in keep]
    for _ in range(EDGE):
        nxt = []
        for p in frontier:
            x = p % w
            for n in (p - w, p + w, p - 1 if x else -1, p + 1 if x < w - 1 else -1):
                if 0 <= n < w * h and not labels[n] and alpha[n] > 0:
                    labels[n] = labels[p]
                    nxt.append(n)
        frontier = nxt


def main() -> int:
    if len(sys.argv) < 4:
        print(__doc__)
        return 2
    src = pathlib.Path(sys.argv[1])
    out_dir = pathlib.Path(sys.argv[2])
    names = sys.argv[3:]
    image = Image.open(src).convert("RGBA")
    w, h = image.size
    alpha = image.getchannel("A").tobytes()
    labels, sizes = label(alpha, w, h)
    big = [l for l in range(1, len(sizes)) if sizes[l] >= MIN_PIXELS]
    grow(labels, alpha, w, h, set(big))

    boxes = {}
    for p, l in enumerate(labels):
        if l in boxes:
            b = boxes[l]
            x, y = p % w, p // w
            b[0], b[1], b[2], b[3] = min(b[0], x), min(b[1], y), max(b[2], x), max(b[3], y)
        elif sizes[l] >= MIN_PIXELS and l:
            boxes[l] = [p % w, p // w, p % w, p // w]
    order = sorted(boxes, key=lambda l: boxes[l][0])
    if len(order) != len(names):
        print(f"{len(order)} figür bulundu ama {len(names)} ad verildi: {[boxes[l] for l in order]}")
        return 1

    pixels = image.load()
    out_dir.mkdir(parents=True, exist_ok=True)
    for l, name in zip(order, names):
        if name == "-":
            continue
        x0, y0, x1, y1 = boxes[l]
        part = Image.new("RGBA", (x1 - x0 + 1 + 2 * PAD, y1 - y0 + 1 + 2 * PAD), (0, 0, 0, 0))
        target = part.load()
        for y in range(y0, y1 + 1):
            row = y * w
            for x in range(x0, x1 + 1):
                if labels[row + x] == l:
                    target[x - x0 + PAD, y - y0 + PAD] = pixels[x, y]
        path = out_dir / f"{src.stem}_{name}.png"
        part.save(path, "PNG")
        print(f"Yazıldı: {path} {part.size}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
