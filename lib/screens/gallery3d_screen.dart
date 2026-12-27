import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/gallery3d.dart';

String _mb(int b) => b < 1024 * 1024 ? '${(b / 1024).round()} KB' : '${(b / 1048576).toStringAsFixed(1)} MB';

/// Decodifica una hoja de cuadros del disco (con un pequeño caché para no leer dos veces).
class _Sheets {
  static final Map<String, ui.Image> _c = {};
  static Future<ui.Image?> load(File f, {int? width, bool cache = true}) async {
    final k = '${f.path}|${width ?? 0}';
    final hit = cache ? _c.remove(k) : null;
    if (hit != null) {
      _c[k] = hit;
      return hit;
    }
    try {
      final codec = await ui.instantiateImageCodec(await f.readAsBytes(), targetWidth: width);
      final im = (await codec.getNextFrame()).image;
      if (!cache) return im;
      _c[k] = im;
      while (_c.length > 40) {
        _c.remove(_c.keys.first)?.dispose();
      }
      return im;
    } catch (_) {
      return null;
    }
  }
}

/// Galería 3D: todo lo que el agente 3D generó, guardado en el teléfono. Cada álbum o tema suelto en sus versiones.
class Gallery3dScreen extends StatefulWidget {
  const Gallery3dScreen({super.key});

  @override
  State<Gallery3dScreen> createState() => _Gallery3dScreenState();
}

class _Gallery3dScreenState extends State<Gallery3dScreen> {
  List<GalItem> _all = [];
  bool _loading = true;
  int _bytes = 0;
  String _q = '';
  int _filtro = 0; // 0 todos · 1 álbumes · 2 sueltos

  @override
  void initState() {
    super.initState();
    Gallery3d.version.addListener(_load);
    Gallery3d.loadPrefs();
    _load();
  }

  @override
  void dispose() {
    Gallery3d.version.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final it = await Gallery3d.items();
    final b = await Gallery3d.bytesUsed();
    if (mounted) {
      setState(() {
        _all = it;
        _bytes = b;
        _loading = false;
      });
    }
  }

  Future<void> _borrar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar las descargas 3D?'),
        content: const Text('Se liberan los archivos del teléfono. Se pueden volver a descargar cuando quieras.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Borrar')),
        ],
      ),
    );
    if (ok == true) await Gallery3d.clear();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = [
      for (final e in _all)
        if ((_filtro == 0 || (_filtro == 1) != e.suelto) && (q.isEmpty || '${e.artista} ${e.album}'.toLowerCase().contains(q))) e
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Galería 3D')),
      body: Column(children: [
        Card(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ValueListenableBuilder<String>(
                valueListenable: Gallery3d.status,
                builder: (_, s, __) => Text('${_all.length} en el teléfono · ${_mb(_bytes)}${s.isEmpty ? '' : '\n$s'}', style: const TextStyle(fontSize: 13)),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: Gallery3d.running,
                builder: (_, run, __) => run ? const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator(minHeight: 2)) : const SizedBox.shrink(),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: Gallery3d.auto,
                builder: (_, on, __) => SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Actualizar al abrir la app'),
                  value: on,
                  onChanged: Gallery3d.setAuto,
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: Gallery3d.wifiOnly,
                builder: (_, on, __) => SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Descargar solo con Wi-Fi'),
                  value: on,
                  onChanged: Gallery3d.setWifiOnly,
                ),
              ),
              Wrap(spacing: 8, children: [
                ValueListenableBuilder<bool>(
                  valueListenable: Gallery3d.running,
                  builder: (_, run, __) => TextButton.icon(
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Sincronizar ahora'),
                    onPressed: run ? null : () => Gallery3d.sync(manual: true),
                  ),
                ),
                TextButton.icon(icon: const Icon(Icons.delete_outline, size: 18), label: const Text('Borrar descargas'), onPressed: _all.isEmpty ? null : _borrar),
              ]),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar', isDense: true, border: OutlineInputBorder()),
                onChanged: (t) => setState(() => _q = t),
              ),
            ),
            const SizedBox(width: 8),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: 0, label: Text('Todo')), ButtonSegment(value: 1, label: Text('Álbumes')), ButtonSegment(value: 2, label: Text('Sueltos'))],
              selected: {_filtro},
              onSelectionChanged: (s) => setState(() => _filtro = s.first),
            ),
          ]),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _all.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Text('Todavía no hay nada descargado.\nToca «Sincronizar ahora» (el agente 3D debe haber generado objetos).', textAlign: TextAlign.center)),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .78),
                      itemCount: list.length,
                      itemBuilder: (_, i) => _Card(item: list[i]),
                    ),
        ),
      ]),
    );
  }
}

class _Card extends StatefulWidget {
  const _Card({required this.item});
  final GalItem item;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  ui.Image? _im;

  @override
  void initState() {
    super.initState();
    final o = widget.item.objetos;
    final f = o.isEmpty ? null : widget.item.file(o.first, false);
    if (f != null) {
      _Sheets.load(f, width: 800).then((im) {
        if (mounted) setState(() => _im = im);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(settings: const RouteSettings(name: 'sin-zoom'), builder: (_) => Gallery3dViewer(item: it))),
      child: Ink(
        decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(10)),
        child: Column(children: [
          Expanded(
            child: _im == null
                ? const Center(child: Icon(Icons.album, color: Colors.white24, size: 48))
                : CustomPaint(painter: _Frame0(_im!, it.cuadros, it.columnas), size: Size.infinite),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
            child: Column(children: [
              Text(it.album, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              Text(it.suelto ? '${it.artista} · suelto' : it.artista, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white60)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Frame0 extends CustomPainter {
  _Frame0(this.img, this.frames, this.cols);
  final ui.Image img;
  final int frames, cols;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = (frames / cols).ceil();
    final fw = img.width / cols, fh = img.height / rows;
    final s = size.shortestSide;
    final dst = Rect.fromCenter(center: size.center(Offset.zero), width: s, height: s);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, fw, fh), dst, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(covariant _Frame0 old) => old.img != img;
}

/// Zoom y desplazamiento compartidos entre el visor y sus botones.
class _ZoomCtl {
  final ValueNotifier<double> scale = ValueNotifier(1);
  Offset offset = Offset.zero;
  static const max = 6.0;
  void set(double v) {
    scale.value = v.clamp(1.0, max);
    if (scale.value <= 1.0) offset = Offset.zero;
  }
  void reset() {
    offset = Offset.zero;
    scale.value = 1;
  }
}

/// Objeto girable con súper zoom: un dedo gira, dos dedos acercan y mueven, doble toque alterna el zoom.
class _ZoomSprite extends StatefulWidget {
  const _ZoomSprite({required this.image, required this.frames, required this.cols, required this.ctl, this.onTap});
  final ui.Image image;
  final int frames, cols;
  final _ZoomCtl ctl;
  final VoidCallback? onTap;

  @override
  State<_ZoomSprite> createState() => _ZoomSpriteState();
}

class _ZoomSpriteState extends State<_ZoomSprite> {
  static double _turn = 0; // vuelta completa 0..1 (igual entre hoja normal y HD)
  Timer? _auto;
  bool _drag = false;
  double _base = 1;
  Offset _lastFocal = Offset.zero;
  double _side = 300;

  @override
  void initState() {
    super.initState();
    widget.ctl.scale.addListener(_r);
    _auto = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (!_drag && widget.ctl.scale.value <= 1.0 && mounted) setState(() => _turn = (_turn + 0.0075) % 1);
    });
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.ctl.scale.removeListener(_r);
    _auto?.cancel();
    super.dispose();
  }

  void _clampOffset() {
    final lim = (widget.ctl.scale.value - 1) * _side / 2;
    widget.ctl.offset = Offset(widget.ctl.offset.dx.clamp(-lim, lim), widget.ctl.offset.dy.clamp(-lim, lim));
  }

  @override
  Widget build(BuildContext context) {
    final ctl = widget.ctl;
    return LayoutBuilder(builder: (_, c) {
      _side = c.biggest.shortestSide;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTap: () => ctl.set(ctl.scale.value > 1.2 ? 1 : 2.5),
        onScaleStart: (d) {
          _drag = true;
          _base = ctl.scale.value;
          _lastFocal = d.focalPoint;
        },
        onScaleUpdate: (d) {
          if (d.pointerCount >= 2) {
            ctl.scale.value = (_base * d.scale).clamp(1.0, _ZoomCtl.max);
            ctl.offset += d.focalPoint - _lastFocal;
            _clampOffset();
            setState(() {});
          } else {
            setState(() => _turn = (_turn - (d.focalPoint.dx - _lastFocal.dx) / 900) % 1);
          }
          _lastFocal = d.focalPoint;
        },
        onScaleEnd: (_) {
          _drag = false;
          if (ctl.scale.value <= 1.02) ctl.reset();
        },
        child: ClipRect(child: SizedBox.expand(child: CustomPaint(painter: _ZoomPainter(widget.image, widget.frames, widget.cols, _turn, ctl.scale.value, ctl.offset)))),
      );
    });
  }
}

class _ZoomPainter extends CustomPainter {
  _ZoomPainter(this.img, this.frames, this.cols, this.turn, this.scale, this.offset);
  final ui.Image img;
  final int frames, cols;
  final double turn, scale;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    final rows = (frames / cols).ceil();
    final fw = img.width / cols, fh = img.height / rows;
    final i = (turn * frames).floor() % frames;
    final src = Rect.fromLTWH((i % cols) * fw, (i ~/ cols) * fh, fw, fh);
    final side = size.shortestSide * scale;
    final dst = Rect.fromCenter(center: size.center(Offset.zero) + offset, width: side, height: side);
    canvas.drawImageRect(img, src, dst, Paint()..filterQuality = FilterQuality.high);
  }

  @override
  bool shouldRepaint(covariant _ZoomPainter old) => true;
}

/// Un álbum o tema suelto: sus versiones (LP, 7", cassette), cerrado ↔ abierto, con súper zoom (HD bajo demanda).
class Gallery3dViewer extends StatefulWidget {
  const Gallery3dViewer({super.key, required this.item});
  final GalItem item;

  @override
  State<Gallery3dViewer> createState() => _Gallery3dViewerState();
}

class _Gallery3dViewerState extends State<Gallery3dViewer> {
  String? _obj;
  bool _open = false;
  ui.Image? _img; // hoja normal
  ui.Image? _hd; // hoja HD del objeto/estado actual
  bool _hdLoading = false;
  String _hdMsg = '';
  final _zc = _ZoomCtl();
  static const _names = {'lp': 'LP 12"', '7': 'Vinilo 7"', 'cassette': 'Cassette'};

  GalItem get it => widget.item;

  @override
  void initState() {
    super.initState();
    _obj = it.objetos.isEmpty ? null : it.objetos.first;
    _zc.scale.addListener(_onZoom);
    _show();
  }

  @override
  void dispose() {
    _zc.scale.removeListener(_onZoom);
    _hd?.dispose();
    super.dispose();
  }

  void _onZoom() {
    if (_zc.scale.value > 1.25 && _hd == null && !_hdLoading) _loadHd();
    if (mounted) setState(() {});
  }

  Future<void> _show() async {
    final o = _obj;
    final f = o == null ? null : it.file(o, _open);
    final im = f == null ? null : await _Sheets.load(f);
    _hd?.dispose();
    _hd = null;
    _hdMsg = '';
    if (mounted) setState(() => _img = im);
    if (_zc.scale.value > 1.25) _loadHd();
  }

  Future<void> _loadHd() async {
    final o = _obj;
    if (o == null || _hdLoading) return;
    if (!it.tieneHd(o)) {
      setState(() => _hdMsg = 'Todavía no hay versión HD de este objeto (el agente 3D la genera de a poco).');
      return;
    }
    final open = _open;
    setState(() {
      _hdLoading = true;
      _hdMsg = 'Cargando HD…';
    });
    final f = it.hdFile(o, open) ?? await Gallery3d.fetchHd(it, o, open);
    ui.Image? im;
    if (f != null) im = await _Sheets.load(f, cache: false);
    if (!mounted) {
      im?.dispose();
      return;
    }
    if (o == _obj && open == _open) {
      _hd?.dispose();
      setState(() {
        _hd = im;
        _hdMsg = im == null ? 'No se pudo bajar la versión HD (¿sin conexión?).' : '';
      });
    } else {
      im?.dispose();
    }
    setState(() => _hdLoading = false);
  }

  String get _verbo => _obj == 'cassette' ? (_open ? 'Cerrar estuche' : 'Abrir estuche y sacar cassette') : (_open ? 'Guardar el disco' : 'Sacar el disco');

  void _toggle() {
    setState(() => _open = !_open);
    _show();
  }

  @override
  Widget build(BuildContext context) {
    final objs = it.objetos;
    final img = _hd ?? _img;
    final frames = _hd != null ? it.hdCuadros : it.cuadros;
    final cols = _hd != null ? it.hdColumnas : it.columnas;
    return Scaffold(
      appBar: AppBar(title: Text(it.album, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(children: [
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(it.artista, style: const TextStyle(color: Colors.white60))),
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: img == null
                  ? const Center(child: Text('Este objeto aún no se descargó.'))
                  : _ZoomSprite(image: img, frames: frames, cols: cols, ctl: _zc, onTap: _zc.scale.value > 1.05 ? null : _toggle),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: Column(children: [
                IconButton.filledTonal(icon: const Icon(Icons.add), tooltip: 'Acercar', onPressed: () => _zc.set(_zc.scale.value * 1.6)),
                const SizedBox(height: 6),
                IconButton.filledTonal(icon: const Icon(Icons.remove), tooltip: 'Alejar', onPressed: () => _zc.set(_zc.scale.value / 1.6)),
                const SizedBox(height: 6),
                IconButton.filledTonal(icon: const Icon(Icons.fit_screen), tooltip: 'Ver completo', onPressed: _zc.reset),
              ]),
            ),
            if (_zc.scale.value > 1.05)
              Positioned(
                left: 12,
                top: 12,
                child: Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: _hdLoading ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.hd, size: 18),
                  label: Text('x${_zc.scale.value.toStringAsFixed(1)}${_hd != null ? ' · HD' : ''}'),
                ),
              ),
            if (_hdMsg.isNotEmpty && _zc.scale.value > 1.05)
              Positioned(left: 12, right: 64, bottom: 8, child: Text(_hdMsg, style: const TextStyle(color: Colors.white70, fontSize: 12))),
          ]),
        ),
        if (objs.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<String>(
              segments: [for (final o in objs) ButtonSegment(value: o, label: Text(_names[o] ?? o))],
              selected: {if (_obj != null) _obj!},
              onSelectionChanged: (s) {
                setState(() {
                  _obj = s.first;
                  _open = false;
                  _img = null;
                });
                _show();
              },
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: FilledButton.icon(
            icon: Icon(_open ? Icons.inventory_2_outlined : Icons.unarchive_outlined),
            label: Text(_verbo),
            onPressed: _obj == null ? null : _toggle,
          ),
        ),
        const Padding(padding: EdgeInsets.only(bottom: 2), child: Text('Pellizca para acercar · doble toque = zoom', style: TextStyle(color: Colors.white38, fontSize: 11))),
        if (it.traseraGenerada)
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Contraportada generada con la lista de temas', style: TextStyle(color: Colors.white54, fontSize: 12))),
        const SizedBox(height: 6),
      ]),
    );
  }
}
