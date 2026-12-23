/// The number of a course, as Amathuba's own addresses have it.
///
/// The graph calls the same course by an opaque id. A type of its own keeps the
/// two apart: this one can only come from the address of the course's home page.
extension type const OrgUnit._(String number) {
  static OrgUnit? ofHome(String? homeUrl) {
    final uri = Uri.tryParse(homeUrl ?? '');
    if (uri?.scheme != 'https' || uri?.host != 'amathuba.uct.ac.za') {
      return null;
    }

    final number =
        RegExp(r'^/d2l/home/(\d+)/?$').firstMatch(uri!.path)?[1] ??
        uri.queryParameters['ou'];
    return number != null && RegExp(r'^\d+$').hasMatch(number)
        ? OrgUnit._(number)
        : null;
  }
}
