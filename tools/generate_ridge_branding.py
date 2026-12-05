from pathlib import Path
import argparse
import re
import subprocess
out=Path('assets/branding')
out.mkdir(parents=True, exist_ok=True)
path='M0 86 L22 82 L48 76 L70 68 L88 56 L100 44 L109 30 L115 19 L119 14 L123 18 L130 28 L140 38 L152 45 L163 47 L174 44 L186 37 L198 31 L212 28.5 L246 27.5 L282 27 L318 27.6 L334 29 L344 33 L354 41 L366 50 L382 58 L400 63'
def make(name,size,bg,color):
    # All artwork fits inside Android's circular safe area.
    svg=f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 1024 1024">'
    if bg: svg+=f'<path fill="{bg}" d="M0 0H1024V1024H0Z"/>'
    svg+=f'<g transform="translate(242 430) scale(1.35)"><path d="{path}" fill="none" stroke="{color}" stroke-width="18" stroke-linecap="round" stroke-linejoin="round"/></g>'
    svg+='</svg>'
    (out/f'{name}.svg').write_text(svg)
    subprocess.run(['magick','-background','none',str(out/f'{name}.svg'),'-depth','8','PNG32:' + str(out/f'{name}.png')],check=True)
make('ridge-icon',1024,'#0B2A4A','#F4EFE7')
make('ridge-foreground',1024,None,'#F4EFE7')
make('ridge-monochrome',1024,None,'#FFFFFF')
make('ridge-splash',1152,None,'#0B2A4A')
make('ridge-splash-dark',1152,None,'#F4EFE7')

# Run after flutter_native_splash:create to avoid repeated bitmap resampling.
# Keep package-generated resource names, dimensions and platform configuration.
parser = argparse.ArgumentParser(description="Render Ridge SVG branding with ImageMagick.")
parser.add_argument("--native-splash", action="store_true",
                    help="Render existing native splash PNGs directly from SVG at each density.")
args = parser.parse_args()
if args.native_splash:
    resources = Path("android/app/src/main/res")
    targets = list(resources.glob("drawable*/splash.png"))
    targets += list(resources.glob("drawable*/android12splash.png"))
    targets += list(Path("ios/Runner/Assets.xcassets/LaunchImage.imageset").glob("*.png"))
    for target in targets:
        dark = "night" in str(target) or "Dark" in target.name
        source = out / ("ridge-splash-dark.svg" if dark else "ridge-splash.svg")
        dimensions = subprocess.check_output(
            ["magick", "identify", "-format", "%w %h", str(target)], text=True)
        width, height = map(int, dimensions.split())
        svg = source.read_text()
        svg = re.sub(r'width="\d+" height="\d+"',
                     f'width="{width}" height="{height}"', svg, count=1)
        subprocess.run(
            ["magick", "-background", "none", "svg:-", "-depth", "8", "PNG32:" + str(target)],
            input=svg, text=True, check=True)
    print(f"Rendered {len(targets)} native splash images directly from SVG.")
