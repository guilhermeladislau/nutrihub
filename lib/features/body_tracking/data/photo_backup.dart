import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nutrihub/core/config/supabase_config.dart';
import 'package:nutrihub/core/database/app_database.dart';
import 'package:nutrihub/core/sync/sync_remote_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Backup opcional das fotos num bucket privado do Supabase.
abstract interface class PhotoBackupGateway {
  bool get isAvailable;

  /// Envia a imagem e grava os metadados. Devolve o caminho no bucket.
  Future<String> upload({
    required String userId,
    required String photoId,
    required String localDate,
    required String pose,
    required Uint8List bytes,
    required String mimeType,
  });

  Future<void> delete({required String photoId, required String remotePath});
}

final class NoPhotoBackup implements PhotoBackupGateway {
  const NoPhotoBackup();

  @override
  bool get isAvailable => false;

  @override
  Future<String> upload({
    required String userId,
    required String photoId,
    required String localDate,
    required String pose,
    required Uint8List bytes,
    required String mimeType,
  }) {
    throw UnsupportedError('Backup de fotos indisponível.');
  }

  @override
  Future<void> delete({
    required String photoId,
    required String remotePath,
  }) async {}
}

final class SupabasePhotoBackup implements PhotoBackupGateway {
  SupabasePhotoBackup({this._client});

  static const bucket = 'progress-photos';

  final SupabaseClient? _client;

  SupabaseClient get _resolved => _client ?? Supabase.instance.client;

  @override
  bool get isAvailable => true;

  @override
  Future<String> upload({
    required String userId,
    required String photoId,
    required String localDate,
    required String pose,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    // A pasta precisa ser o uid autenticado (politica do bucket).
    final uid = _resolved.auth.currentUser?.id ?? userId;
    final path = '$uid/$photoId.jpg';
    await _resolved.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: true),
        );
    await _resolved.from('progress_photos').upsert({
      'id': photoId,
      'user_id': uid,
      'local_date': localDate,
      'pose': pose,
      'storage_path': path,
    });
    return path;
  }

  @override
  Future<void> delete({
    required String photoId,
    required String remotePath,
  }) async {
    await _resolved.storage.from(bucket).remove([remotePath]);
    await _resolved.from('progress_photos').delete().eq('id', photoId);
  }
}

final photoBackupGatewayProvider = Provider<PhotoBackupGateway>((ref) {
  final SupabaseConfig config = ref.watch(supabaseConfigProvider);
  return config.isConfigured ? SupabasePhotoBackup() : const NoPhotoBackup();
});

/// Preferencia local por usuario (desligado por padrao).
final class PhotoBackupPreference {
  PhotoBackupPreference({required this._db});

  final AppDatabase _db;

  static String _key(String userId) => 'photo_cloud_backup:$userId';

  Stream<bool> watch(String userId) {
    return (_db.select(_db.appMetadataEntries)
          ..where((t) => t.key.equals(_key(userId))))
        .watchSingleOrNull()
        .map((row) => row?.value == 'on');
  }

  Future<void> set(String userId, {required bool enabled}) {
    return _db
        .into(_db.appMetadataEntries)
        .insertOnConflictUpdate(
          AppMetadataEntriesCompanion.insert(
            key: _key(userId),
            value: enabled ? 'on' : 'off',
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }
}

final photoBackupPreferenceProvider = Provider<PhotoBackupPreference>((ref) {
  return PhotoBackupPreference(db: ref.watch(appDatabaseProvider));
});
