import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/sheets.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets/common.dart';

/// Подготовка: применяем EXIF-поворот, уменьшаем до 2048px, перекодируем.
/// Возвращает JPEG без поворота + размеры, чтобы экран обрезки и итог совпадали.
(Uint8List, int, int) _normalize(Uint8List bytes) {
  final src = img.decodeImage(bytes);
  if (src == null) throw 'Не удалось прочитать изображение';
  var o = img.bakeOrientation(src);
  final longest = o.width > o.height ? o.width : o.height;
  if (longest > 2048) {
    o = o.width >= o.height ? img.copyResize(o, width: 2048) : img.copyResize(o, height: 2048);
  }
  return (Uint8List.fromList(img.encodeJpg(o, quality: 95)), o.width, o.height);
}

/// Вырезаем выбранный квадрат → 512px → JPEG ~85%
Uint8List _cropTo512((Uint8List, int, int, int, int) a) {
  final (bytes, x, y, w, h) = a;
  final src = img.decodeImage(bytes)!;
  final side = w < h ? w : h;
  final cx = x.clamp(0, src.width - 1), cy = y.clamp(0, src.height - 1);
  final cw = side.clamp(1, src.width - cx), ch = side.clamp(1, src.height - cy);
  final s2 = cw < ch ? cw : ch;
  final cropped = img.copyCrop(src, x: cx, y: cy, width: s2, height: s2);
  final out = s2 > 512 ? img.copyResize(cropped, width: 512, height: 512, interpolation: img.Interpolation.cubic) : cropped;
  return Uint8List.fromList(img.encodeJpg(out, quality: 85));
}

/// Экран обрезки: щипок — масштаб, перетаскивание — сдвиг, круг — будущий аватар.
class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({super.key, required this.bytes, required this.width, required this.height});
  final Uint8List bytes;
  final int width, height;
  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final _ctl = TransformationController();
  double? _side;
  bool _busy = false;
  double _zoom = 1;

  double _k(double side) => side / (widget.width < widget.height ? widget.width : widget.height);

  void _init(double side) {
    if (_side == side) return;
    _side = side;
    final k = _k(side);
    final cw = widget.width * k, ch = widget.height * k;
    _ctl.value = Matrix4.identity()..translateByDouble(-(cw - side) / 2, -(ch - side) / 2, 0, 1);
  }

  void _setZoom(double z) {
    final side = _side;
    if (side == null) return;
    final m = _ctl.value.clone();
    final cur = m.getMaxScaleOnAxis();
    final f = z / cur;
    // масштаб вокруг центра круга
    final c = Offset(side / 2, side / 2);
    final next = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(f, f, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1)
      ..multiply(m);
    _ctl.value = _clamp(next);
    setState(() => _zoom = z);
  }

  Matrix4 _clamp(Matrix4 m) {
    final side = _side!;
    final k = _k(side);
    final s = m.getMaxScaleOnAxis();
    final cw = widget.width * k * s, ch = widget.height * k * s;
    final t = m.getTranslation();
    final tx = t.x.clamp(side - cw, 0.0), ty = t.y.clamp(side - ch, 0.0);
    return Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
  }

  Future<void> _done() async {
    final side = _side!;
    setState(() => _busy = true);
    final inv = Matrix4.inverted(_ctl.value);
    final tl = MatrixUtils.transformPoint(inv, Offset.zero);
    final br = MatrixUtils.transformPoint(inv, Offset(side, side));
    final f = 1 / _k(side);
    final x = (tl.dx * f).round(), y = (tl.dy * f).round();
    final w = ((br.dx - tl.dx) * f).round(), h = ((br.dy - tl.dy) * f).round();
    try {
      final jpeg = await compute(_cropTo512, (widget.bytes, x, y, w, h));
      if (mounted) Navigator.pop(context, jpeg);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        context.toast('Не удалось обрезать фото: $e');
      }
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E0C1A),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    child: const Text(
                      'Отмена',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  const Expanded(
                    child: Text(
                      'Фото профиля',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
                    ),
                  ),
                  const SizedBox(width: 80),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Сведите или разведите пальцы, чтобы приблизить, и перетащите фото',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontWeight: FontWeight.w600),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final side = (box.maxWidth < box.maxHeight ? box.maxWidth : box.maxHeight) - 40;
                  _init(side);
                  final k = _k(side);
                  return ClipRect(
                    child: Center(
                      child: SizedBox(
                        width: side,
                        height: side,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            InteractiveViewer(
                              transformationController: _ctl,
                              constrained: false,
                              minScale: 1,
                              maxScale: 6,
                              boundaryMargin: EdgeInsets.zero,
                              clipBehavior: Clip.none,
                              onInteractionUpdate: (_) {
                                final z = _ctl.value.getMaxScaleOnAxis();
                                if ((z - _zoom).abs() > 0.01) setState(() => _zoom = z);
                              },
                              child: SizedBox(
                                width: widget.width * k,
                                height: widget.height * k,
                                child: Image.memory(widget.bytes, fit: BoxFit.fill, gaplessPlayback: true),
                              ),
                            ),
                            Positioned(
                              left: -side,
                              top: -side,
                              width: side * 3,
                              height: side * 3,
                              child: IgnorePointer(child: CustomPaint(painter: _CircleMask(side))),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Row(
                children: [
                  const Icon(Icons.photo_size_select_small_rounded, color: Colors.white70, size: 20),
                  Expanded(
                    child: Slider(
                      value: _zoom.clamp(1.0, 6.0),
                      min: 1,
                      max: 6,
                      activeColor: const Color(0xFF8FA2FF),
                      onChanged: _busy ? null : _setZoom,
                    ),
                  ),
                  const Icon(Icons.photo_size_select_large_rounded, color: Colors.white70, size: 24),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 6, 24, 18),
              child: _busy
                  ? const SizedBox(
                      height: 54,
                      child: Center(child: CircularProgressIndicator(color: Colors.white)),
                    )
                  : GradientButton(label: 'Готово', onPressed: _done),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleMask extends CustomPainter {
  _CircleMask(this.side);
  final double side;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = side / 2;
    final outer = Path()..addRect(Offset.zero & size);
    final hole = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, hole),
      Paint()..color = const Color(0xFF0E0C1A).withValues(alpha: 0.72),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.9),
    );
    // тонкая квадратная рамка — что попадёт в файл
    canvas.drawRect(
      Rect.fromCircle(center: c, radius: r),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.18),
    );
  }

  @override
  bool shouldRepaint(_CircleMask old) => old.side != side;
}

/// Меню «Фото профиля»: галерея / камера / удалить / цвет и значок
Future<void> showAvatarMenu(BuildContext context, {VoidCallback? onEditPreset}) async {
  final s = context.storeRead;
  final hasPhoto = s.me?.avatarUrl != null;
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          sheetHandle(c),
          Text(
            'Фото профиля',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.ink),
          ),
          const SizedBox(height: 6),
          if (hasPhoto)
            ListTile(
              leading: const Icon(Icons.zoom_in_rounded, color: RC.primary),
              title: const Text('Посмотреть фото', style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () => Navigator.pop(c, 'view'),
            ),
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
              title: const Text(
                'Удалить фото',
                style: TextStyle(fontWeight: FontWeight.w700, color: RC.danger),
              ),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'preset') {
    onEditPreset?.call();
    return;
  }
  if (choice == 'view') {
    await showAvatarViewer(context, s.me!);
    return;
  }
  if (choice == 'remove') {
    final err = await s.removeAvatar();
    if (context.mounted) context.toast(err ?? 'Фото удалено');
    return;
  }
  if (!s.online && !s.demo) {
    context.toast(AppStore.offlineText('сменить фото'));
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
    final (norm, w, h) = await compute(_normalize, await x.readAsBytes());
    if (!context.mounted) return;
    final jpeg = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AvatarCropScreen(bytes: norm, width: w, height: h),
      ),
    );
    if (jpeg == null || !context.mounted) return;
    context.toast('Загружаем фото…');
    final err = await s.uploadAvatar(jpeg);
    if (context.mounted) context.toast(err ?? 'Аватарка обновлена ✨');
  } catch (e) {
    if (context.mounted) context.toast('Не удалось выбрать фото: $e');
  }
}
