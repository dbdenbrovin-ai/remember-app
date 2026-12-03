// Выбор фото: аватар (с обрезкой) и картинки для чатов/обоев.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../avatar_picker.dart' show AvatarCropScreen;
import '../../models.dart' show newId;
import 'common.dart';

(Uint8List, int, int) _prepare((Uint8List, int) a) {
  final src = img.decodeImage(a.$1);
  if (src == null) throw 'bad image';
  var o = img.bakeOrientation(src);
  final longest = o.width > o.height ? o.width : o.height;
  if (longest > a.$2) o = o.width >= o.height ? img.copyResize(o, width: a.$2) : img.copyResize(o, height: a.$2);
  return (Uint8List.fromList(img.encodeJpg(o, quality: 86)), o.width, o.height);
}

Future<ImageSource?> _askSource(BuildContext context) => showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(tr('Выбрать из галереи', 'Choose from gallery')), onTap: () => Navigator.pop(c, ImageSource.gallery)),
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(tr('Сделать фото', 'Take photo')), onTap: () => Navigator.pop(c, ImageSource.camera)),
          const SizedBox(height: 8),
        ]),
      ),
    );

/// Фото для отправки: (jpeg, ширина, высота) или null.
Future<(Uint8List, int, int)?> pickPhoto(BuildContext context, {bool ask = true, int maxSide = 1600}) async {
  final source = ask ? await _askSource(context) : ImageSource.gallery;
  if (source == null) return null;
  final x = await ImagePicker().pickImage(source: source);
  if (x == null) return null;
  final bytes = await x.readAsBytes();
  return compute(_prepare, (bytes, maxSide));
}

/// Аватар: выбор + круглая обрезка (тот же экран, что в Remember!).
Future<Uint8List?> pickAvatar(BuildContext context) async {
  final r = await pickPhoto(context, maxSide: 2048);
  if (r == null || !context.mounted) return null;
  return Navigator.of(context).push<Uint8List>(MaterialPageRoute(builder: (_) => AvatarCropScreen(bytes: r.$1, width: r.$2, height: r.$3)));
}

/// Своё фото на обои: сохраняем копию в папку приложения (кеш галереи могут очистить).
Future<String?> pickWallpaperFile(BuildContext context) async {
  final r = await pickPhoto(context, ask: false, maxSide: 2400);
  if (r == null) return null;
  final dir = await getApplicationDocumentsDirectory();
  final f = File('${dir.path}/remsg_wallpaper_${newId()}.jpg');
  await f.writeAsBytes(r.$1);
  return f.path;
}
