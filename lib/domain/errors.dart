/// Failures the UI can show; each has one plain sentence and never carries bill text.
sealed class RasidError implements Exception {
  const RasidError();
  String get sentence;

  @override
  String toString() => sentence;
}

class OcrFailed extends RasidError {
  const OcrFailed(this.path, this.cause);
  final String path, cause;
  @override
  String get sentence => 'We could not read the text in this image.';
}

class ImageUnreadable extends RasidError {
  const ImageUnreadable(this.path);
  final String path;
  @override
  String get sentence => 'This image could not be opened.';
}

class StorageFailed extends RasidError {
  const StorageFailed(this.op, this.cause);
  final String op;
  final Object cause;
  @override
  String get sentence => 'Saving failed. Your data was not changed.';
}

class MigrationFailed extends RasidError {
  const MigrationFailed(this.from, this.to, this.cause);
  final int from, to;
  final Object cause;
  @override
  String get sentence =>
      'This data file cannot be opened by this version of Rasid.';
}

class ImportRejected extends RasidError {
  const ImportRejected(this.why);
  final String why;
  @override
  String get sentence => 'This file is not a usable Rasid backup: $why';
}

class ExportFailed extends RasidError {
  const ExportFailed(this.cause);
  final Object cause;
  @override
  String get sentence => 'The backup could not be written.';
}
