import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nutrihub/core/errors/app_exception.dart';
import 'package:nutrihub/core/theme/app_colors.dart';
import 'package:nutrihub/core/theme/app_theme.dart';
import 'package:nutrihub/features/body_tracking/data/photo_backup.dart';
import 'package:nutrihub/features/body_tracking/data/photo_source.dart';
import 'package:nutrihub/features/body_tracking/domain/body_models.dart';
import 'package:nutrihub/features/body_tracking/presentation/controllers/body_providers.dart';
import 'package:nutrihub/shared/time/local_day.dart';
import 'package:nutrihub/shared/widgets/concourse_panel.dart';

String _shortDate(DateTime day) {
  final d = day.day.toString().padLeft(2, '0');
  final m = day.month.toString().padLeft(2, '0');
  return '$d/$m/${day.year}';
}

/// Imagem carregada do SQLite sob demanda.
class ProgressPhotoImage extends ConsumerWidget {
  const ProgressPhotoImage({
    required this.photoId,
    this.fit = BoxFit.cover,
    super.key,
  });

  final String photoId;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = ConcourseThemeTokens.of(context);
    final bytes = ref.watch(photoBytesProvider(photoId)).value;
    return ColoredBox(
      color: tokens.recessedCell,
      child: bytes == null
          ? const Center(child: Icon(Icons.image_outlined))
          : Image.memory(
              bytes,
              fit: fit,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  const Center(child: Icon(Icons.broken_image_outlined)),
            ),
    );
  }
}

class ProgressPhotosPanel extends ConsumerWidget {
  const ProgressPhotosPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = ref.watch(progressPhotosProvider).value ?? const [];
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final backupAvailable = ref.watch(photoBackupGatewayProvider).isAvailable;
    final backupOn = ref.watch(photoBackupEnabledProvider).value ?? false;
    final days = {for (final p in photos) LocalDay.key(p.day)}.length;

    return ConcoursePanel(
      key: const Key('progress_photos_panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConcourseSectionHeader(
            title: 'Fotos de progresso',
            subtitle: 'Privadas: ficam só neste aparelho.',
            trailing: IconButton(
              key: const Key('add_photo_button'),
              tooltip: 'Adicionar foto',
              onPressed: () => unawaited(_addPhoto(context, ref)),
              icon: const Icon(Icons.add_a_photo_outlined),
            ),
          ),
          const SizedBox(height: 10),
          if (photos.isEmpty)
            Text(
              'Tire fotos de frente, perfil e costas a cada 2–4 semanas, com a '
              'mesma luz e distância. A comparação mostra o que a balança não '
              'mostra.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else ...[
            SizedBox(
              height: 132,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final photo = photos[photos.length - 1 - i];
                  return _PhotoThumb(photo: photo);
                },
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('compare_photos_button'),
              onPressed: days < 2
                  ? null
                  : () => unawaited(
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PhotoCompareScreen(),
                        ),
                      ),
                    ),
              icon: const Icon(Icons.compare_rounded),
              label: Text(
                days < 2
                    ? 'Comparar (precisa de 2 datas)'
                    : 'Comparar antes e depois',
              ),
            ),
          ],
          if (backupAvailable)
            SwitchListTile(
              key: const Key('photo_backup_switch'),
              contentPadding: EdgeInsets.zero,
              value: backupOn,
              title: const Text('Backup privado na nuvem'),
              subtitle: const Text(
                'Cópia criptografada em trânsito num bucket só seu, '
                'acessível por link temporário.',
              ),
              onChanged: (value) async {
                final sent = await ref
                    .read(bodyActionsProvider)
                    .setPhotoBackup(enabled: value);
                if (context.mounted && value && sent > 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$sent fotos enviadas')),
                  );
                }
              },
            ),
        ],
      ),
    );
  }

  Future<void> _addPhoto(BuildContext context, WidgetRef ref) async {
    final today = ref.read(bodyActionsProvider).today;
    final choice = await showModalBottomSheet<(PhotoPose, bool, DateTime)>(
      context: context,
      showDragHandle: true,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _PoseGuideSheet(
        supportsCamera: ref.read(photoSourceProvider).supportsCamera,
        today: today,
      ),
    );
    if (choice == null) {
      return;
    }
    final (pose, fromCamera, day) = choice;
    final bytes = await ref
        .read(photoSourceProvider)
        .pick(fromCamera: fromCamera);
    if (bytes == null) {
      return;
    }
    try {
      final actions = ref.read(bodyActionsProvider);
      await actions.addPhoto(day: day, pose: pose, bytes: bytes);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Foto de ${pose.label.toLowerCase()} salva'),
            ),
          );
      }
    } on AppException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _PhotoThumb extends ConsumerWidget {
  const _PhotoThumb({required this.photo});

  final ProgressPhoto photo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      key: Key('photo_thumb_${photo.id}'),
      onTap: () => unawaited(_open(context, ref)),
      child: SizedBox(
        width: 88,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 88,
                  child: ProgressPhotoImage(photoId: photo.id),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              photo.pose.label,
              style: textTheme.labelMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(_shortDate(photo.day), style: textTheme.labelSmall),
          ],
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 3 / 4,
              child: ProgressPhotoImage(photoId: photo.id, fit: BoxFit.contain),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${photo.pose.label} · ${_shortDate(photo.day)}',
                    ),
                  ),
                  TextButton(
                    key: const Key('photo_delete_button'),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('Apagar'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('Fechar'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (delete ?? false) {
      await ref.read(bodyActionsProvider).deletePhoto(photo.id);
    }
  }
}

/// Guia de pose antes de abrir a camera/galeria.
class _PoseGuideSheet extends StatefulWidget {
  const _PoseGuideSheet({required this.supportsCamera, required this.today});

  final bool supportsCamera;
  final DateTime today;

  @override
  State<_PoseGuideSheet> createState() => _PoseGuideSheetState();
}

class _PoseGuideSheetState extends State<_PoseGuideSheet> {
  PhotoPose _pose = PhotoPose.front;
  late DateTime _day = widget.today;

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: widget.today,
      helpText: 'Data da foto',
    );
    if (picked != null && mounted) {
      setState(() => _day = LocalDay.of(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ConcourseThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          key: const Key('pose_guide_sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Qual pose?',
              style: AppTextStyles.condensedHeader(context, fontSize: 22),
            ),
            const SizedBox(height: 12),
            SegmentedButton<PhotoPose>(
              segments: [
                for (final pose in PhotoPose.values)
                  ButtonSegment(
                    value: pose,
                    label: Text(pose.label, key: Key('pose_${pose.key}')),
                  ),
              ],
              selected: {_pose},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _pose = s.first),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.recessedCell,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.ruleColor),
              ),
              child: Row(
                children: [
                  Icon(switch (_pose) {
                    PhotoPose.front => Icons.accessibility_new_rounded,
                    PhotoPose.side => Icons.directions_walk_rounded,
                    PhotoPose.back => Icons.person_outline_rounded,
                  }, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${_pose.guide}\nMesma hora do dia, luz de frente, '
                      'celular na altura do umbigo a ~2 m.',
                      key: const Key('pose_guide_text'),
                      style: textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Fotos antigas da galeria entram com a data em que foram tiradas.
            ListTile(
              key: const Key('photo_date_tile'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: const Text('Data da foto'),
              subtitle: Text(
                LocalDay.isSameDay(_day, widget.today)
                    ? 'Hoje'
                    : _shortDate(_day),
                key: const Key('photo_date_label'),
              ),
              trailing: TextButton(
                key: const Key('photo_date_change'),
                onPressed: () => unawaited(_pickDay()),
                child: const Text('Alterar'),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (widget.supportsCamera) ...[
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('photo_from_camera'),
                      onPressed: () =>
                          Navigator.of(context).pop((_pose, true, _day)),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Câmera'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('photo_from_gallery'),
                    onPressed: () =>
                        Navigator.of(context).pop((_pose, false, _day)),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Galeria'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Antes e depois lado a lado, mesma pose, datas escolhidas.
class PhotoCompareScreen extends ConsumerStatefulWidget {
  const PhotoCompareScreen({super.key});

  @override
  ConsumerState<PhotoCompareScreen> createState() => _PhotoCompareScreenState();
}

class _PhotoCompareScreenState extends ConsumerState<PhotoCompareScreen> {
  PhotoPose? _pose;
  String? _beforeKey;
  String? _afterKey;

  @override
  Widget build(BuildContext context) {
    final photos = ref.watch(progressPhotosProvider).value ?? const [];
    final poses = PhotoPose.values
        .where((pose) => photos.any((p) => p.pose == pose))
        .toList();
    final pose = _pose != null && poses.contains(_pose)
        ? _pose!
        : poses.firstOrNull;
    final ofPose = [
      for (final p in photos)
        if (p.pose == pose) p,
    ];
    final dayKeys = <String>[
      for (final p in ofPose)
        if (!ofPose
            .take(ofPose.indexOf(p))
            .any((q) => LocalDay.isSameDay(q.day, p.day)))
          LocalDay.key(p.day),
    ];
    final before = dayKeys.contains(_beforeKey)
        ? _beforeKey
        : dayKeys.firstOrNull;
    final after = dayKeys.contains(_afterKey) ? _afterKey : dayKeys.lastOrNull;
    ProgressPhoto? photoFor(String? key) =>
        ofPose.lastWhereOrNull((p) => LocalDay.key(p.day) == key);
    final daysApart = before == null || after == null
        ? null
        : LocalDay.parse(after).difference(LocalDay.parse(before)).inDays.abs();

    return Scaffold(
      appBar: AppBar(title: const Text('Antes e depois')),
      body: SafeArea(
        child: pose == null
            ? const Center(child: Text('Nenhuma foto ainda.'))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  key: const Key('photo_compare_screen'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<PhotoPose>(
                      segments: [
                        for (final p in poses)
                          ButtonSegment(value: p, label: Text(p.label)),
                      ],
                      selected: {pose},
                      showSelectedIcon: false,
                      onSelectionChanged: (s) =>
                          setState(() => _pose = s.first),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _CompareSide(
                            label: 'Antes',
                            keyPrefix: 'compare_before',
                            dayKeys: dayKeys,
                            selected: before,
                            photo: photoFor(before),
                            onSelected: (k) => setState(() => _beforeKey = k),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CompareSide(
                            label: 'Depois',
                            keyPrefix: 'compare_after',
                            dayKeys: dayKeys,
                            selected: after,
                            photo: photoFor(after),
                            onSelected: (k) => setState(() => _afterKey = k),
                          ),
                        ),
                      ],
                    ),
                    if (daysApart != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        '$daysApart dias entre as fotos',
                        key: const Key('compare_days_apart'),
                        textAlign: TextAlign.center,
                        style: AppTextStyles.tabularNumber(
                          context,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

class _CompareSide extends StatelessWidget {
  const _CompareSide({
    required this.label,
    required this.keyPrefix,
    required this.dayKeys,
    required this.selected,
    required this.photo,
    required this.onSelected,
  });

  final String label;
  final String keyPrefix;
  final List<String> dayKeys;
  final String? selected;
  final ProgressPhoto? photo;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label.toUpperCase(),
          style: AppTextStyles.condensedHeader(context, fontSize: 14),
        ),
        const SizedBox(height: 6),
        AspectRatio(
          aspectRatio: 3 / 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: photo == null
                ? const SizedBox.shrink()
                : ProgressPhotoImage(
                    key: Key('${keyPrefix}_image_${photo!.id}'),
                    photoId: photo!.id,
                  ),
          ),
        ),
        const SizedBox(height: 6),
        DropdownButton<String>(
          key: Key('${keyPrefix}_date'),
          isExpanded: true,
          value: selected,
          items: [
            for (final k in dayKeys)
              DropdownMenuItem(
                value: k,
                child: Text(_shortDate(LocalDay.parse(k))),
              ),
          ],
          onChanged: (k) {
            if (k != null) {
              onSelected(k);
            }
          },
        ),
      ],
    );
  }
}

extension<T> on List<T> {
  T? lastWhereOrNull(bool Function(T) test) {
    for (var i = length - 1; i >= 0; i--) {
      if (test(this[i])) {
        return this[i];
      }
    }
    return null;
  }
}
