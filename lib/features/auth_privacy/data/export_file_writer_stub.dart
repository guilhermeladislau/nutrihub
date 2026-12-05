/// Fallback para gravação de arquivo de portabilidade LGPD.
Future<String> writeExportFile({
  required String fileName,
  required String content,
  Future<Object> Function()? directoryResolver,
}) {
  throw UnsupportedError('Exportação em arquivo não suportada nesta plataforma.');
}
