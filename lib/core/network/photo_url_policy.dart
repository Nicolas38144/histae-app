/// Private photos use HTTPS unless a debug development build names a local
/// HTTP storage origin. Storage URLs are signed for their original host.
class PhotoUrlPolicy {
  const PhotoUrlPolicy({this.developmentOrigin});

  final Uri? developmentOrigin;

  Uri? parse(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.authority.contains('@') ||
        uri.hasFragment) {
      return null;
    }
    if (uri.scheme == 'https' ||
        (uri.scheme == 'http' && uri.origin == developmentOrigin?.origin)) {
      return uri;
    }
    return null;
  }
}
