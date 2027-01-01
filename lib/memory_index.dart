import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'memory.dart';
import 'guard.dart';

typedef Embed = Future<List<List<double>>> Function(List<String> input);
const embedModel = 'nvidia/nemotron-3.5-embed-8b:free';

// Each vector has its own scale. Cosine similarity cancels the scale factors.
Int8List quantize(List<double> v) {
  if (v.isEmpty || v.length > 16384 || v.any((x) => !x.isFinite)) {
    throw const FormatException();
  }
  final peak = v.fold<double>(0, (a, x) => math.max(a, x.abs()));
  if (peak == 0) throw const FormatException();
  return Int8List.fromList([for (final x in v) (x / peak * 127).round()]);
}

double similarity(Int8List a, Int8List b) {
  if (a.length != b.length || a.isEmpty) return 0;
  int ab = 0, aa = 0, bb = 0;
  for (var i = 0; i < a.length; i++) {
    ab += a[i] * b[i];
    aa += a[i] * a[i];
    bb += b[i] * b[i];
  }
  return aa == 0 || bb == 0 ? 0 : ab / math.sqrt(aa * bb);
}

class MemoryIndex {
  MemoryIndex(this.read, this.write);
  final Future<String?> Function() read;
  final Future<void> Function(String?) write;
  static const storageKey = 'atlas.vectors.v1';
  final _vectors = <String, Int8List>{};
  Map<String, String> _entries = {};
  int _generation = 0;
  Future<void> _disk = Future.value();
  Future<void>? _loaded;
  DateTime? _retry;
  bool _indexing = false;
  bool _hasStored = false;
  Embed? _next;
  bool _closed = false;
  Timer? _timer;
  static String _id(String s) =>
      sha256.convert(utf8.encode('$embedModel\n$s')).toString();
  static Map<String, String> entries(Memory m) {
    return {
      if (m.enabled && m.continuity)
        for (final text in [
          ...m.ordered.where(Memory.current),
          ...m.conversations,
        ])
          if (!unsafeMemory(text)) _id(text): text,
    };
  }

  Future<void> _load() async {
    try {
      final json = await read();
      if (json == null || _closed) return;
      _hasStored = true;
      final values = jsonDecode(json) as Map;
      for (final e in values.entries) {
        final bytes = base64Decode(e.value);
        if (bytes.isNotEmpty && bytes.length <= 16384) {
          _vectors[e.key] = Int8List.view(
            bytes.buffer,
            bytes.offsetInBytes,
            bytes.length,
          );
        }
      }
    } catch (_) {
      _vectors.clear();
    }
  }

  Future<void> _save() {
    // Writes stay ordered even if a delete happens while storage is busy.
    final payload = _vectors.isEmpty
        ? null
        : jsonEncode({
            for (final e in _vectors.entries)
              e.key: base64Encode(e.value.buffer.asUint8List()),
          });
    return _disk = _disk
        .then((_) async {
          await write(payload);
          _hasStored = payload != null;
        })
        .catchError((_) {
          /* The source records remain authoritative. */
        });
  }

  Future<void> sync(Memory m, Embed? embed, {bool immediate = false}) async {
    if (_closed) return;
    final generation = ++_generation;
    _timer?.cancel();
    _next = null;
    _entries = entries(m);
    await (_loaded ??= _load());
    if (generation != _generation) return;
    final old = _vectors.length;
    _vectors.removeWhere((k, v) => !_entries.containsKey(k));
    if (old != _vectors.length || _entries.isEmpty && _hasStored) {
      await _save();
    }
    if (generation != _generation || _entries.isEmpty || embed == null) return;
    if (immediate) {
      await fill(embed);
      return;
    }
    _timer = Timer(
      const Duration(milliseconds: 450),
      () => unawaited(fill(embed)),
    );
  }

  Future<void> fill(Embed embed) async {
    if (_indexing) {
      _next = embed;
      return;
    }
    if (_closed || (_retry?.isAfter(DateTime.now()) ?? false)) {
      return;
    }
    _indexing = true;
    final generation = _generation;
    try {
      while (generation == _generation) {
        final keys = _entries.keys
            .where((k) => !_vectors.containsKey(k))
            .take(12)
            .toList();
        if (keys.isEmpty) return;
        final vectors = await embed([for (final k in keys) _entries[k]!])
            .timeout(const Duration(seconds: 18));
        if (generation != _generation) return;
        if (vectors.length != keys.length) throw const FormatException();
        final packed = vectors.map(quantize).toList();
        if (packed.any((v) => v.length != packed.first.length)) {
          throw const FormatException();
        }
        if (_vectors.isNotEmpty &&
            _vectors.values.first.length != packed.first.length) {
          _vectors.clear();
        }
        for (final (i, k) in keys.indexed) {
          _vectors[k] = packed[i];
        }
        await _save();
      }
    } catch (_) {
      if (generation == _generation) {
        _retry = DateTime.now().add(const Duration(minutes: 2));
      }
    } finally {
      _indexing = false;
      final queued = _next;
      _next = null;
      if (queued != null && !_closed) {
        unawaited(fill(queued));
      }
    }
  }

  bool related(String a, String b) {
    final x = _vectors[_id(a)], y = _vectors[_id(b)];
    return x != null && y != null && similarity(x, y) >= .90;
  }

  Future<List<String>> search(String query, Embed embed) async {
    final generation = _generation;
    if (_closed ||
        query.trim().isEmpty ||
        _entries.isEmpty ||
        unsafeMemory(query)) {
      return [];
    }
    if (_vectors.isEmpty) return [];
    try {
      final q = quantize(
        (await embed([query]).timeout(const Duration(milliseconds: 1250)))
            .single,
      );
      if (generation != _generation) return [];
      final ranked = <(double, String)>[];
      for (final e in _entries.entries) {
        final v = _vectors[e.key];
        if (v == null || !Memory.current(e.value)) continue;
        final score = similarity(q, v);
        if (score > .38) ranked.add((score, e.value));
      }
      ranked.sort((a, b) => b.$1.compareTo(a.$1));
      return ranked.take(4).map((e) => e.$2).toList();
    } catch (_) {
      return [];
    }
  }

  void dispose() {
    _closed = true;
    _generation++;
    _timer?.cancel();
    _entries.clear();
    _vectors.clear();
  }
}
