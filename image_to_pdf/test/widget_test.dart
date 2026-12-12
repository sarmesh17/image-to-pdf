import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/models/pdf_options.dart';

void main() {
  test('PdfOptions.copyWith keeps unchanged fields', () {
    const options = PdfOptions(
      pageSize: PageSizeOption.letter,
      withMargin: false,
    );
    final changed = options.copyWith(pageSize: PageSizeOption.fit);
    expect(changed.pageSize, PageSizeOption.fit);
    expect(changed.withMargin, isFalse);
  });
}
