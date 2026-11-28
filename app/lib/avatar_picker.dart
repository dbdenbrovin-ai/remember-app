import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/sheets.dart';
import 'theme.dart';
import 'widgets/common.dart';

/// Квадратная центральная обрезка + 512px + JPEG ~85%
Uint8List _process(Uint8List bytes) {
  final src = img.decodeImage(bytes);
  if (src == null) throw 'Не удалось прочитать изображение';
  final o = img.bakeOrientation(src);
  final side = o.width < o.height ? o.width : o.height;
  final cropped = img.copyCrop(o, x: (o.width - side) ~/ 2, y: (o.height - side) ~/ 2, width: side, height: side);
  final out = side > 512 ? img.copyResize(cropped, width: 512, height: 512, interpolation: img.Interpolation.cubic) : cropped;
  return Uint8List.fromList(img.encodeJpg(out, quality: 85));
}

/// Меню «Фото профиля»: галерея / камера / удалить / цвет и значок
Future<void> showAvatarMenu(BuildContext context, {VoidCallback? onEditPreset}) async {
  final s = context.storeRead;
  final hasPhoto = s.me?.avatarUrl != null;
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        sheetHandle(c),
        Text('Фото профиля', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.ink)),
        const SizedBox(height: 6),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined, color: RC.primary),
          title: const Text('Выбрать из галереи', style: TextStyle(fontWeight: FontWeight.w700)),
          onTap: () => Navigator.pop(c, 'gallery'),
        ),
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined, color: RC.primary),
          title: const Text('Сделать фото', style: TextStyle(fontWeight: FontWeight.w700)),
          onTap: () => Navigator.pop(c, 'camera'),
        ),
        if (onEditPreset != null)
          ListTile(
            leading: const Icon(Icons.palette_outlined, color: RC.primary),
            title: const Text('Цвет и значок', style: TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => Navigator.pop(c, 'preset'),
          ),
        if (hasPhoto)
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: RC.danger),
            title: const Text('Удалить фото', style: TextStyle(fontWeight: FontWeight.w700, color: RC.danger)),
            onTap: () => Navigator.pop(c, 'remove'),
          ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'preset') {
    onEditPreset?.call();
    return;
  }
  if (choice == 'remove') {
    final err = await s.removeAvatar();
    if (context.mounted) context.toast(err ?? 'Фото удалено');
    return;
  }
  try {
    final x = await ImagePicker().pickImage(
      source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
      preferredCameraDevice: CameraDevice.front,
    );
    if (x == null || !context.mounted) return;
    context.toast('Загружаем фото…');
    final jpeg = await compute(_process, await x.readAsBytes());
    final err = await s.uploadAvatar(jpeg);
    if (context.mounted) context.toast(err ?? 'Аватарка обновлена ✨');
  } catch (e) {
    if (context.mounted) context.toast('Не удалось выбрать фото: $e');
  }
}
