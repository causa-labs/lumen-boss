"""Turns tools/icono.png (1024 px, full bleed) into every icon the app needs. Needs only Pillow.

    python tools/iconos.py            -> iconos/*.png (for the page) and the Android icons under movil/android
    python tools/iconos.py --muestra  -> also entregas/icono-muestra.png, a preview sheet

Android crops the adaptive icon to a circle of two thirds of the canvas, which would cut the filters' corners:
there the drawing goes in its own layer, shrunk to ACHICAR, over the sky alone.
tools/icono-un-color.png (light drawing on dark) becomes the themed icon of Android 13+. Both PNGs come from
"Black frames, smoked glass".
"""
import sys
from pathlib import Path

from PIL import Image, ImageChops

RAIZ = Path(__file__).resolve().parent.parent
ORIGEN = RAIZ / "tools" / "icono.png"
UN_COLOR = RAIZ / "tools" / "icono-un-color.png"
ACHICAR = 0.8
ANDROID = RAIZ / "movil" / "android" / "app" / "src" / "main" / "res"


def silueta() -> Image.Image:
    """The one-colour drawing as white with alpha: how light each pixel is between the two tones of the PNG."""
    gris = Image.open(UN_COLOR).convert("L")
    bajo, alto = gris.getextrema()
    alfa = gris.point(lambda v: round((v - bajo) * 255 / (alto - bajo)))
    blanco = Image.new("RGBA", gris.size, (255, 255, 255, 0))
    blanco.putalpha(alfa)
    return blanco


def achicar(capa: Image.Image) -> Image.Image:
    """The layer at ACHICAR of its size, centred on a transparent canvas of the same size."""
    n = round(capa.width * ACHICAR)
    lienzo = Image.new("RGBA", capa.size, (0, 0, 0, 0))
    lienzo.paste(capa.resize((n, n), Image.LANCZOS), ((capa.width - n) // 2,) * 2)
    return lienzo


def separar(full: Image.Image) -> tuple[Image.Image, Image.Image]:
    """The sky (a vertical gradient, read from the first column) and the drawing alone."""
    cielo = full.crop((0, 0, 1, full.height)).resize(full.size)
    bandas = ImageChops.difference(full, cielo).split()
    mayor = ImageChops.lighter(ImageChops.lighter(bandas[0], bandas[1]), bandas[2])
    dibujo = full.convert("RGBA")
    dibujo.putalpha(mayor.point(lambda v: 255 if v > 6 else 0))
    return cielo, dibujo


def guardar(img: Image.Image, destino: Path, lado: int) -> None:
    destino.parent.mkdir(parents=True, exist_ok=True)
    img.resize((lado, lado), Image.LANCZOS).save(destino, optimize=True)
    print("Escrito", destino.relative_to(RAIZ))


def main() -> None:
    full = Image.open(ORIGEN).convert("RGB")
    cielo, dibujo = separar(full)
    frente = achicar(dibujo)

    web = RAIZ / "iconos"
    guardar(full, web / "icono-192.png", 192)
    guardar(full, web / "icono-512.png", 512)
    guardar(full, web / "icono-512-mascara.png", 512)

    # Windows: one .ico with every size the taskbar and the Explorer ask for.
    ico = RAIZ / "movil" / "app" / "windows" / "runner" / "resources" / "app_icon.ico"
    if ico.parent.is_dir():
        full.resize((256, 256), Image.LANCZOS).save(ico, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

    # Android: plain icons for old launchers, and the adaptive icon (API 26+) in mipmap-anydpi-v26.
    for carpeta, lado in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)]:
        guardar(full, ANDROID / f"mipmap-{carpeta}" / "ic_launcher.png", lado)
    guardar(cielo, ANDROID / "drawable-xxxhdpi" / "ic_cielo.png", 432)
    guardar(frente, ANDROID / "drawable-xxxhdpi" / "ic_frente.png", 432)
    guardar(achicar(silueta()), ANDROID / "drawable-xxxhdpi" / "ic_un_color.png", 432)
    adaptivo = ANDROID / "mipmap-anydpi-v26" / "ic_launcher.xml"
    adaptivo.parent.mkdir(parents=True, exist_ok=True)
    adaptivo.write_text('<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                        '    <background android:drawable="@drawable/ic_cielo"/>\n    <foreground android:drawable="@drawable/ic_frente"/>\n'
                        '    <monochrome android:drawable="@drawable/ic_un_color"/>\n</adaptive-icon>\n',
                        encoding="utf-8")
    print("Escrito", adaptivo.relative_to(RAIZ))

    if "--muestra" in sys.argv:
        hoja = Image.new("RGB", (1080, 760), "#1b1b1d")
        grande = full.resize((560, 560), Image.LANCZOS)
        redondo = Image.new("L", (560, 560), 0)
        from PIL import ImageDraw
        ImageDraw.Draw(redondo).rounded_rectangle((0, 0, 559, 559), radius=126, fill=255)
        hoja.paste(grande, (70, 100), redondo)
        y = 100
        for lado in (192, 96, 56):
            chico = Image.alpha_composite(cielo.convert("RGBA"), frente).resize((int(lado / 0.66), int(lado / 0.66)), Image.LANCZOS)   # what the launcher crops
            c = (chico.width - lado) // 2
            chico = chico.crop((c, c, c + lado, c + lado))
            circulo = Image.new("L", (lado, lado), 0)
            ImageDraw.Draw(circulo).ellipse((0, 0, lado - 1, lado - 1), fill=255)
            hoja.paste(chico, (760, y), circulo)
            y += lado + 60
        destino = RAIZ / "entregas" / "icono-muestra.png"
        hoja.save(destino)
        print("Escrito", destino.relative_to(RAIZ))


if __name__ == "__main__":
    main()
