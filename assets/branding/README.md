# Icon and start screen

The icon is the sun going down behind Devil's Peak and Table Mountain, cut from paper. The outline comes from Ridge's own trace of the mountain, `lib/ui/landscape/mountain_trace.dart`, and isn't stretched any further.

`tools/generate_ridge_branding.py` holds the drawing and the colours. If you change something there, make everything again from the root of the project. You need Python 3 and ImageMagick.

```sh
python3 tools/generate_ridge_branding.py
flutter test test/app_icon_test.dart
```

It draws the pictures in this folder, as SVG and PNG, and every size that Android and the iPhone need:

| Picture | Where you see it |
| --- | --- |
| `ridge-icon` | iPhone, and the picture of Ridge anywhere else |
| `ridge-icon-dark`, `ridge-icon-tinted` | iPhone from iOS 18. The phone puts its own colour on the grey one |
| `ridge-background`, `ridge-foreground` | Android. The sky is behind and the mountain in front, because some phones move the two against each other |
| `ridge-monochrome` | Android's icons in the colours of the wallpaper |
| `ridge-splash`, `ridge-splash-dark` | The start screen by day and at night |
| `ridge-mark` | The same round mark, shown by Ridge itself when a start takes longer than about a second |

The small mark for notifications, `ic_notification.xml`, comes from the same script.

On Android everything is lossless WebP, and there is one start picture for each density, by day and at night and for every version.

Don't run `flutter_launcher_icons` or `flutter_native_splash:create` afterwards. They would add their own PNGs beside these pictures, and then Android can't be built. Their two settings files stay, and name the same pictures.
