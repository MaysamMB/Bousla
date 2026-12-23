import 'package:web/web.dart' as web;

import 'safe_link.dart';

void openLink(String url) {
  if (!isSafeWebLink(url)) return;
  web.window.open(url.trim(), '_blank', 'noopener,noreferrer');
}
