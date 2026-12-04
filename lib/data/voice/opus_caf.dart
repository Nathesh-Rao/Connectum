import 'dart:math' as math;
import 'dart:typed_data';

/// Moves the Opus packets of a WebM or Ogg recording (what Chrome, Edge and
/// Firefox record) into a CoreAudio CAF file, which iOS can play. Nothing is
/// re-encoded. Only what a browser's recorder writes is understood: one Opus
/// track, no lacing. Anything else gives null. Pure; run it off the main
/// isolate.
class OpusCaf {
  OpusCaf._();

  static const _rate = 48000;

  static Uint8List? convert(Uint8List bytes) {
    try {
      final stream = _isOgg(bytes)
          ? _readOgg(bytes)
          : _isWebm(bytes)
          ? _readWebm(bytes)
          : null;
      if (stream == null || stream.packets.isEmpty) return null;
      return _writeCaf(stream);
    } on RangeError {
      return null;
    } on FormatException {
      return null;
    }
  }

  static bool _isOgg(Uint8List b) =>
      b.length > 4 && b[0] == 0x4F && b[1] == 0x67 && b[2] == 0x67;

  static bool _isWebm(Uint8List b) =>
      b.length > 4 &&
      b[0] == 0x1A &&
      b[1] == 0x45 &&
      b[2] == 0xDF &&
      b[3] == 0xA3;

  /// Samples at 48 kHz in one packet, from its TOC byte (RFC 6716, 3.1).
  static int samplesOf(Uint8List packet) {
    if (packet.isEmpty) return 0;
    final config = packet[0] >> 3;
    final int frame;
    if (config < 12) {
      frame = const [480, 960, 1920, 2880][config % 4];
    } else if (config < 16) {
      frame = const [480, 960][config % 2];
    } else {
      frame = const [120, 240, 480, 960][config % 4];
    }
    final count = switch (packet[0] & 3) {
      0 => 1,
      1 || 2 => 2,
      _ => packet.length > 1 ? packet[1] & 0x3F : 0,
    };
    return frame * count;
  }

  // ---- Ogg -----------------------------------------------------------------

  static _Opus? _readOgg(Uint8List b) {
    final data = ByteData.sublistView(b);
    final packets = <Uint8List>[];
    var pending = BytesBuilder();
    int? serial;
    var channels = 1;
    var preskip = 0;
    var granule = 0;
    var headers = 0;
    var at = 0;
    while (at + 27 <= b.length && _isOgg(Uint8List.sublistView(b, at))) {
      final pageGranule = data.getInt64(at + 6, Endian.little);
      final pageSerial = data.getUint32(at + 14, Endian.little);
      final segments = b[at + 26];
      var body = at + 27 + segments;
      if (body > b.length) break;
      var end = body;
      for (var i = 0; i < segments; i++) {
        end += b[at + 27 + i];
      }
      if (end > b.length) break;
      serial ??= pageSerial;
      if (pageSerial == serial) {
        for (var i = 0; i < segments; i++) {
          final size = b[at + 27 + i];
          pending.add(Uint8List.sublistView(b, body, body + size));
          body += size;
          if (size == 255) continue;
          final packet = pending.takeBytes();
          pending = BytesBuilder();
          if (headers == 0) {
            if (!_starts(packet, 'OpusHead') || packet.length < 19) return null;
            channels = packet[9];
            preskip = packet[10] | (packet[11] << 8);
            headers = 1;
          } else if (headers == 1) {
            headers = 2;
          } else if (packet.isNotEmpty) {
            packets.add(packet);
          }
        }
        if (pageGranule > 0) granule = pageGranule;
      }
      at = end;
    }
    return _Opus(packets, channels, preskip, granule);
  }

  static bool _starts(Uint8List b, String magic) {
    if (b.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (b[i] != magic.codeUnitAt(i)) return false;
    }
    return true;
  }

  // ---- WebM ----------------------------------------------------------------

  static const _segment = 0x18538067;
  static const _cluster = 0x1F43B675;
  static const _tracks = 0x1654AE6B;
  static const _trackEntry = 0xAE;
  static const _blockGroup = 0xA0;
  static const _trackNumber = 0xD7;
  static const _codecId = 0x86;
  static const _codecPrivate = 0x63A2;
  static const _simpleBlock = 0xA3;
  static const _block = 0xA1;

  /// Elements read into rather than over. A browser writes the segment and its
  /// clusters with an unknown size, which this never needs.
  static const _open = {_segment, _cluster, _tracks, _trackEntry, _blockGroup};

  static _Opus? _readWebm(Uint8List b) {
    final packets = <Uint8List>[];
    int? track;
    int? entry;
    var channels = 1;
    var preskip = 0;
    var isOpus = false;
    var at = 0;
    while (at < b.length) {
      final id = _vint(b, at, keepMarker: true);
      if (id == null) break;
      final size = _vint(b, at + id.length);
      if (size == null) break;
      final body = at + id.length + size.length;
      if (_open.contains(id.value)) {
        at = body;
        continue;
      }
      if (size.isUnknown) return null;
      final end = body + size.value;
      // A recording cut short keeps what is whole.
      if (end > b.length) break;
      switch (id.value) {
        case _trackNumber:
          entry = _uint(b, body, end);
        case _codecId:
          if (String.fromCharCodes(b, body, end) == 'A_OPUS') {
            isOpus = true;
            track = entry;
          }
        case _codecPrivate:
          final head = Uint8List.sublistView(b, body, end);
          if (_starts(head, 'OpusHead') && head.length >= 19) {
            channels = head[9];
            preskip = head[10] | (head[11] << 8);
          }
        case _simpleBlock || _block:
          final number = _vint(b, body);
          if (number == null || body + number.length + 3 > end) break;
          if (track != null && number.value != track) break;
          final flags = b[body + number.length + 2];
          if (flags & 0x06 != 0) return null;
          final from = body + number.length + 3;
          if (end > from) packets.add(Uint8List.sublistView(b, from, end));
      }
      at = end;
    }
    return isOpus ? _Opus(packets, channels, preskip, 0) : null;
  }

  static int _uint(Uint8List b, int from, int to) {
    var v = 0;
    for (var i = from; i < to; i++) {
      v = (v << 8) | b[i];
    }
    return v;
  }

  static _Vint? _vint(Uint8List b, int at, {bool keepMarker = false}) {
    if (at >= b.length || b[at] == 0) return null;
    var length = 1;
    var mask = 0x80;
    while (b[at] & mask == 0) {
      mask >>= 1;
      length++;
    }
    if (at + length > b.length) return null;
    var value = keepMarker ? b[at] : b[at] & (mask - 1);
    var isAllOnes = (b[at] & (mask - 1)) == mask - 1;
    for (var i = 1; i < length; i++) {
      value = (value << 8) | b[at + i];
      if (b[at + i] != 0xFF) isAllOnes = false;
    }
    return _Vint(value, length, !keepMarker && isAllOnes);
  }

  // ---- CAF -----------------------------------------------------------------

  static Uint8List _writeCaf(_Opus opus) {
    final frames = [for (final p in opus.packets) samplesOf(p)];
    if (frames.any((f) => f <= 0)) throw const FormatException('bad packet');
    final isUniform = frames.every((f) => f == frames.first);
    final total = frames.fold(0, (a, f) => a + f);
    // Ogg says where the sound ends; WebM does not.
    final end = opus.granule > 0 ? math.min(opus.granule, total) : total;
    final preskip = math.min(opus.preskip, end);
    final valid = end - preskip;

    final desc = ByteData(32)
      ..setFloat64(0, _rate.toDouble())
      ..setUint32(8, 0x6F707573) // 'opus'
      ..setUint32(12, 0)
      ..setUint32(16, 0)
      ..setUint32(20, isUniform ? frames.first : 0)
      ..setUint32(24, opus.channels)
      ..setUint32(28, 0);

    final table = BytesBuilder();
    for (var i = 0; i < opus.packets.length; i++) {
      _number(table, opus.packets[i].length);
      if (!isUniform) _number(table, frames[i]);
    }
    final head = ByteData(24)
      ..setInt64(0, opus.packets.length)
      ..setInt64(8, valid)
      ..setInt32(16, preskip)
      ..setInt32(20, total - end);

    final audio = BytesBuilder()..add(Uint8List(4));
    for (final p in opus.packets) {
      audio.add(p);
    }

    final out = BytesBuilder()
      ..add('caff'.codeUnits)
      ..add([0, 1, 0, 0]);
    void chunk(String type, List<int> body) {
      out
        ..add(type.codeUnits)
        ..add((ByteData(8)..setInt64(0, body.length)).buffer.asUint8List())
        ..add(body);
    }

    chunk('desc', desc.buffer.asUint8List());
    chunk('pakt', [...head.buffer.asUint8List(), ...table.takeBytes()]);
    chunk('data', audio.takeBytes());
    return out.takeBytes();
  }

  /// A CAF variable length number: seven bits a byte, most significant first.
  static void _number(BytesBuilder out, int value) {
    final bytes = <int>[value & 0x7F];
    for (var v = value >> 7; v > 0; v >>= 7) {
      bytes.add((v & 0x7F) | 0x80);
    }
    out.add(bytes.reversed.toList());
  }
}

class _Opus {
  const _Opus(this.packets, this.channels, this.preskip, this.granule);

  final List<Uint8List> packets;
  final int channels;
  final int preskip;
  final int granule;
}

class _Vint {
  const _Vint(this.value, this.length, this.isUnknown);

  final int value;
  final int length;
  final bool isUnknown;
}
