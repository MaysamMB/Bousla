/// Only web pages and e-mail may be opened from the app: a link with another
/// scheme (`javascript:`, `data:`, `file:`…) could run code in the page or
/// open something else, whoever saved it.
bool isSafeWebLink(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return false;
  return switch (uri.scheme) {
    'https' || 'http' => uri.host.isNotEmpty,
    'mailto' => uri.path.contains('@'),
    _ => false,
  };
}
