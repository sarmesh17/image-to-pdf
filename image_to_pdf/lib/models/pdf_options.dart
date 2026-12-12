/// Page size for every page of the generated PDF.
enum PageSizeOption {
  /// A4 paper (210 x 297 mm). Landscape images get a landscape page.
  a4('A4'),

  /// US Letter (8.5 x 11 in). Landscape images get a landscape page.
  letter('Letter'),

  /// Page is shaped exactly like the image, so nothing is letterboxed.
  fit('Fit image');

  const PageSizeOption(this.label);
  final String label;
}

/// Settings the user picks before converting.
class PdfOptions {
  const PdfOptions({this.pageSize = PageSizeOption.a4, this.withMargin = true});

  final PageSizeOption pageSize;

  /// Adds a white border around each image.
  final bool withMargin;

  PdfOptions copyWith({PageSizeOption? pageSize, bool? withMargin}) {
    return PdfOptions(
      pageSize: pageSize ?? this.pageSize,
      withMargin: withMargin ?? this.withMargin,
    );
  }
}
