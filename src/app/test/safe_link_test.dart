import 'package:bousla_app/shared/safe_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only web pages and e-mail links are opened', () {
    expect(isSafeWebLink('https://www.youtube.com/watch?v=x'), isTrue);
    expect(isSafeWebLink(' http://example.edu/notes.pdf '), isTrue);
    expect(isSafeWebLink('javascript:alert(1)'), isFalse);
    expect(isSafeWebLink('JavaScript:alert(1)'), isFalse);
    expect(isSafeWebLink('data:text/html,<script>x</script>'), isFalse);
    expect(isSafeWebLink('file:///etc/passwd'), isFalse);
    expect(isSafeWebLink('https://'), isFalse);
    expect(isSafeWebLink('not a link'), isFalse);
    // The instructor's request to the admin.
    expect(isSafeWebLink('mailto:admin@example.com?subject=x'), isTrue);
    expect(isSafeWebLink('mailto:'), isFalse);
  });
}
