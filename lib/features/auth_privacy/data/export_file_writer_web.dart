/// Representação em memória do arquivo LGPD gerado no ambiente Web.
Future<String> writeExportFile({
  required String fileName,
  required String content,
  Future<Object> Function()? directoryResolver,
}) async {
  return 'web://nutrihub_exports/$fileName';
}
