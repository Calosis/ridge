# Icon and splash screen

The line in Ridge's icon is Devil's Peak and Table Mountain. It is cream (`#F4EFE7`) on navy (`#0B2A4A`).

`tools/generate_ridge_branding.py` holds the shape and the colours. If you change it there, make all the pictures again from the root of the project. You need Python 3 and ImageMagick.

```sh
python3 tools/generate_ridge_branding.py
dart run flutter_launcher_icons
dart run flutter_native_splash:create
python3 tools/generate_ridge_branding.py --native-splash
```

The last command draws the splash screens once more in every size, because the package before it scales them down and makes the line soft.
