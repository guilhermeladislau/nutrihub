import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Grava o arquivo de portabilidade LGPD no sistema de arquivos nativo.
Future<String> writeExportFile({
  required String fileName,
  required String content,
  Future<Object> Function()? directoryResolver,
}) async {
  final resolved = await (directoryResolver ?? getApplicationDocumentsDirectory)();
  if (resolved is! Directory) {
    throw StateError('O resolvedor de diretório precisa retornar Directory.');
  }
  final exportDir = Directory(p.join(resolved.path, 'nutrihub_exports'));
  if (!await exportDir.exists()) {
    await exportDir.create(recursive: true);
  }
  final file = File(p.join(exportDir.path, fileName));
  await file.writeAsString(content, flush: true);
  return file.path;
}
