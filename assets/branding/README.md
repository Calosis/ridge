Ridge uses the Devil’s Peak / Table Mountain path from the reference design,
with peak navy (#0B2A4A), cream (#F4EFE7), and night canvas (#0B1018).

Regenerate from the project root (Python 3 and ImageMagick required):

    python3 tools/generate_ridge_branding.py
    dart run flutter_launcher_icons
    dart run flutter_native_splash:create
    python3 tools/generate_ridge_branding.py --native-splash

The last command renders each generated native splash PNG directly from SVG
at its existing platform density. This avoids the splash package's intermediate
bitmap resizing while retaining its generated configuration and safe areas.
Repeat the last command whenever the splash package regenerates resources.
