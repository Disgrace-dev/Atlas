import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The source is intentionally limited to the wallpaper. Never capture the
/// screen, which may contain a private conversation or a partially open menu.
class WallpaperScope extends InheritedWidget {
  const WallpaperScope({
    super.key,
    required this.decoration,
    required super.child,
  });
  final BoxDecoration? decoration;
  @override
  bool updateShouldNotify(WallpaperScope old) => decoration != old.decoration;
}

class RegionBlur extends SingleChildRenderObjectWidget {
  const RegionBlur({
    super.key,
    required this.sigma,
    required this.cacheWallpaper,
    required super.child,
  });
  final double sigma;
  final bool cacheWallpaper;
  @override
  RenderRegionBlur createRenderObject(BuildContext context) =>
      RenderRegionBlur()..configure(context, sigma, cacheWallpaper);
  @override
  void updateRenderObject(
    BuildContext context,
    RenderRegionBlur renderObject,
  ) => renderObject.configure(context, sigma, cacheWallpaper);
}

typedef _Geometry = ({Size canvas, Rect region});

/// Cache only controls sitting directly on a stationary wallpaper. Live
/// surfaces, including bottom sheets, always sample the actual underlay.
class RenderRegionBlur extends RenderBackdropFilter {
  RenderRegionBlur()
    : super(
        enabled: false,
        filterConfig: const ImageFilterConfig.blur(bounded: true),
      );
  double _sigma = 0, _ratio = 1;
  BoxDecoration? _source;
  Element? _root;
  ScrollPosition? _scroll;
  BoxPainter? _painter;
  _Geometry? _bounds;
  ui.Image? _image;
  Timer? _settle;
  int _generation = 0;
  bool get hasCache => _image != null;
  void configure(BuildContext context, double sigma, bool cache) {
    final canCache = cache && sigma > 0 && TickerMode.valuesOf(context).enabled;
    final wallpaper = canCache
        ? context.dependOnInheritedWidgetOfExactType<WallpaperScope>()
        : null;
    final source = wallpaper?.decoration;
    final root = source == null
        ? null
        : context.getElementForInheritedWidgetOfExactType<WallpaperScope>();
    final scroll = root == null ? null : Scrollable.maybeOf(context)?.position;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (scroll != _scroll) {
      if (attached) _scroll?.removeListener(_moved);
      _scroll = scroll;
      if (attached) _scroll?.addListener(_moved);
    }
    if (source != _source ||
        root != _root ||
        sigma != _sigma ||
        ratio != _ratio) {
      _reset();
      _painter?.dispose();
      _painter = null;
      _source = source;
      _root = root;
      _ratio = ratio;
      _sigma = sigma;
      enabled = sigma > 0;
      filterConfig = ImageFilterConfig.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        bounded: true,
      );
      markNeedsPaint();
    }
  }

  void _reset() {
    _generation++;
    _settle?.cancel();
    _settle = null;
    _image?.dispose();
    _image = null;
    _bounds = null;
  }

  void _moved() {
    _reset();
    if (attached) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scroll?.addListener(_moved);
  }

  @override
  void detach() {
    _scroll?.removeListener(_moved);
    _reset();
    _painter?.dispose();
    _painter = null;
    super.detach();
  }

  @override
  void dispose() {
    _reset();
    _painter?.dispose();
    super.dispose();
  }

  _Geometry? _geometry() {
    if (_source == null || size.isEmpty) return null;
    final root = _root?.findRenderObject();
    if (root is! RenderBox || !root.attached || !root.hasSize) return null;
    final matrix = getTransformTo(root);
    final origin = MatrixUtils.getAsTranslation(matrix);
    if (origin == null) return null;
    final region = origin & size;
    if (!(Offset.zero & root.size).contains(region.center) ||
        region.left < 0 ||
        region.top < 0 ||
        region.right > root.size.width ||
        region.bottom > root.size.height) {
      return null;
    }
    // Large regions keep using the live bounded filter instead of retaining a large texture.
    if (size.width * size.height * _ratio * _ratio > 1500000) return null;
    return (canvas: root.size, region: region);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final geometry = _geometry();
    if (_bounds != geometry) {
      _reset();
      _bounds = geometry;
      if (geometry != null) {
        final ticket = _generation;
        // The scene and studio switchers settle in up to 410 ms. Keep the
        // live filter through the transition and through scroll/keyboard motion.
        _settle = Timer(
          const Duration(milliseconds: 450),
          () => _rasterize(geometry, ticket),
        );
      }
    }
    final cached = _image;
    if (cached == null || child == null) {
      super.paint(context, offset);
      return;
    }
    layer = null;
    context.canvas.drawImageRect(
      cached,
      Rect.fromLTWH(0, 0, cached.width.toDouble(), cached.height.toDouble()),
      offset & size,
      Paint()..filterQuality = FilterQuality.low,
    );
    context.paintChild(child!, offset);
  }

  Future<void> _rasterize(_Geometry geometry, int ticket) async {
    if (!attached || ticket != _generation || _source == null) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final region = geometry.region;
    final width = (region.width * _ratio).ceil(),
        height = (region.height * _ratio).ceil();
    final target = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    canvas.clipRect(target);
    final blur = _sigma * _ratio;
    canvas.saveLayer(
      target,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          bounds: target,
        ),
    );
    canvas.scale(width / region.width, height / region.height);
    _painter ??= _source!.createBoxPainter(_moved);
    _painter!.paint(
      canvas,
      -region.topLeft,
      ImageConfiguration(
        size: geometry.canvas,
        devicePixelRatio: _ratio,
        textDirection: TextDirection.ltr,
      ),
    );
    canvas.restore();
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(width, height);
      if (!attached || ticket != _generation) {
        image.dispose();
        return;
      }
      _image = image;
      markNeedsPaint();
    } catch (_) {
      // The original live filter remains in use if the renderer cannot allocate a texture.
    } finally {
      picture.dispose();
    }
  }
}
