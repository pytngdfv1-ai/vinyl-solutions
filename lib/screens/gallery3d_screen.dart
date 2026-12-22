import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/gallery3d.dart';
import '../widgets/sprite_object.dart';

String _mb(int b) => b < 1024 * 1024 ? '${(b / 1024).round()} KB' : '${(b / 1048576).toStringAsFixed(1)} MB';

/// Decodifica una hoja de cuadros del disco (con un pequeño caché para no leer dos veces).
class _Sheets {
  static final Map<String, ui.Image> _c = {};
  static Future<ui.Image?> load(File f, {int? width}) async {
    final k = '${f.path}|${width ?? 0}';
    final hit = _c.remove(k);
    if (hit != null) {
      _c[k] = hit;
      return hit;
    }
    try {
      final codec = await ui.instantiateImageCodec(await f.readAsBytes(), targetWidth: width);
      final im = (await codec.getNextFrame()).image;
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

/// Un álbum o tema suelto: sus versiones (LP, 7", cassette), cerrado ↔ abierto. Todo desde el teléfono.
class Gallery3dViewer extends StatefulWidget {
  const Gallery3dViewer({super.key, required this.item});
  final GalItem item;

  @override
  State<Gallery3dViewer> createState() => _Gallery3dViewerState();
}

class _Gallery3dViewerState extends State<Gallery3dViewer> {
  String? _obj;
  bool _open = false;
  ui.Image? _img;
  static const _names = {'lp': 'LP 12"', '7': 'Vinilo 7"', 'cassette': 'Cassette'};

  GalItem get it => widget.item;

  @override
  void initState() {
    super.initState();
    _obj = it.objetos.isEmpty ? null : it.objetos.first;
    _show();
  }

  Future<void> _show() async {
    final o = _obj;
    final f = o == null ? null : it.file(o, _open);
    final im = f == null ? null : await _Sheets.load(f);
    if (mounted) setState(() => _img = im);
  }

  String get _verbo => _obj == 'cassette' ? (_open ? 'Cerrar estuche' : 'Abrir estuche y sacar cassette') : (_open ? 'Guardar el disco' : 'Sacar el disco');

  @override
  Widget build(BuildContext context) {
    final objs = it.objetos;
    return Scaffold(
      appBar: AppBar(title: Text(it.album, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(children: [
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(it.artista, style: const TextStyle(color: Colors.white60))),
        Expanded(
          child: Center(
            child: _img == null
                ? const Text('Este objeto aún no se descargó.')
                : SpriteObject(
                    image: _img!,
                    frames: it.cuadros,
                    cols: it.columnas,
                    onTap: () {
                      setState(() => _open = !_open);
                      _show();
                    },
                  ),
          ),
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
            onPressed: _obj == null
                ? null
                : () {
                    setState(() => _open = !_open);
                    _show();
                  },
          ),
        ),
        if (it.traseraGenerada)
          const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('Contraportada generada con la lista de temas', style: TextStyle(color: Colors.white54, fontSize: 12))),
        const SizedBox(height: 8),
      ]),
    );
  }
}
