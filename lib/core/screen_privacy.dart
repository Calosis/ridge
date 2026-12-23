import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Where a UCT or Microsoft password is typed. Only decides whether the screen
/// is hidden from screenshots, never where a web view may go.
bool isPasswordAddress(String host) =>
    const {
      'login.live.com',
      'login.uct.ac.za',
      'adfs.uct.ac.za',
      'sso.uct.ac.za',
      'sts.uct.ac.za',
      'microsoftonline.com',
    }.contains(host) ||
    host.endsWith('.microsoftonline.com');

/// Keeps a page out of screenshots, screen recordings and the recent apps list.
///
/// Only pages where a password is typed ask for this, through [PrivateScreen].
/// The rest of Ridge can be captured like any other app. Android does the
/// hiding; other platforms have no channel for it and stay as they are.
class ScreenPrivacy {
  ScreenPrivacy();

  static final instance = ScreenPrivacy();
  static const channel = MethodChannel('ridge/privacy');

  /// Pages asking for it now. While one opens over another there are two.
  int _pages = 0;

  /// What Android was last told, and whether it is being told something.
  bool _applied = false;
  bool _telling = false;

  bool get wanted => _pages > 0;

  void enter() {
    _pages++;
    unawaited(_tell());
  }

  void leave() {
    assert(_pages > 0, 'leave() without enter()');
    if (_pages > 0) _pages--;
    unawaited(_tell());
  }

  /// One message at a time, so a slow answer can never undo a newer one.
  Future<void> _tell() async {
    if (_telling) return;
    _telling = true;
    try {
      var failures = 0;
      while (_applied != wanted && failures < 3) {
        final private = wanted;
        try {
          await channel.invokeMethod<void>('setPrivate', private);
          _applied = private;
        } on MissingPluginException {
          return;
        } on PlatformException {
          // Left on, the flag would block screenshots everywhere.
          failures++;
        }
      }
    } finally {
      _telling = false;
    }
  }

  ValueChanged<bool>? _opened;

  /// Runs [opened] whenever Ridge itself opens another screen: a file picker,
  /// the share sheet, the browser. False takes it back.
  void listen(ValueChanged<bool>? opened) {
    _opened = opened;
    channel.setMethodCallHandler(
      opened == null
          ? null
          : (call) async {
              if (call.method == 'openedOutside') openedOutside();
            },
    );
  }

  /// Android reports every screen by itself. Elsewhere, call this just before
  /// handing over to another app, and with false when that failed.
  void openedOutside([bool opened = true]) => _opened?.call(opened);
}

/// Wrap a page in this while a password can be typed on it.
///
/// [active] can follow the address of a web view, see [isPasswordAddress]. The
/// page is hidden from before it is drawn until it has left the screen, also
/// when it fails to build.
class PrivateScreen extends StatefulWidget {
  const PrivateScreen({super.key, this.active = true, required this.child});

  final bool active;
  final Widget child;

  @override
  State<PrivateScreen> createState() => _PrivateScreenState();
}

class _PrivateScreenState extends State<PrivateScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.active) ScreenPrivacy.instance.enter();
  }

  @override
  void didUpdateWidget(PrivateScreen old) {
    super.didUpdateWidget(old);
    if (old.active == widget.active) return;
    widget.active
        ? ScreenPrivacy.instance.enter()
        : ScreenPrivacy.instance.leave();
  }

  @override
  void dispose() {
    if (widget.active) ScreenPrivacy.instance.leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
