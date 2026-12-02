/// Formatos de imagem de disco e playlists aceitos pelo núcleo PCSX-ReARMed.
class SupportedFormats {
  SupportedFormats._();

  static const List<String> extensions = [
    'bin',
    'cue',
    'img',
    'mdf',
    'pbp',
    'toc',
    'cbn',
    'm3u',
    'ccd',
    'chd',
    'iso',
    'exe',
  ];

  /// Lista legível, ex.: ".cue, .bin, .chd".
  static String get displayList => extensions.map((e) => '.$e').join(', ');

  /// Extensão em minúsculas, sem ponto. Retorna '' se não houver.
  static String extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot == fileName.length - 1) return '';
    return fileName.substring(dot + 1).toLowerCase();
  }

  /// Nome do arquivo sem a extensão.
  static String baseNameOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0) return fileName;
    return fileName.substring(0, dot);
  }

  static bool isSupported(String extension) =>
      extensions.contains(extension.toLowerCase());
}
