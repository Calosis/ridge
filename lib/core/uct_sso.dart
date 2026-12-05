/// All institutional WebViews use the platform's default persistent cookie store.
/// Keep the browser identity consistent across portal and service redirects.
const uctBrowserUserAgent =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';

bool isUctSignInAddress(Uri uri) {
  if (uri.scheme != 'https' || uri.userInfo.isNotEmpty || uri.port != 443) {
    return false;
  }

  return const [
    'uct.ac.za',
    'microsoftonline.com',
    'microsoft.com',
    'live.com',
    'msauth.net',
    'msftauth.net',
  ].any((domain) => uri.host == domain || uri.host.endsWith('.$domain'));
}
