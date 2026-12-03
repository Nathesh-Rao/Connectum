import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

/// A baseline JPEG encoder (4:4:4, standard tables), because the engine can
/// only write PNG and the photo editor must send a photo-sized file. The
/// result carries no EXIF, no position and no camera name: only the pixels.
class JpegEncoder {
  JpegEncoder._();

  /// Encodes [rgba] (four bytes per pixel, row after row; alpha is ignored)
  /// as a JPEG of [quality] 1 to 100. Slow for a big picture: use
  /// [encodeInBackground] from the UI.
  static Uint8List encode(
    Uint8List rgba,
    int width,
    int height, {
    int quality = 85,
  }) {
    if (width < 1 || height < 1 || rgba.length < width * height * 4) {
      throw ArgumentError('The pixels do not fit the size.');
    }
    return _Writer(width, height, quality.clamp(1, 100)).write(rgba);
  }

  /// [encode] on another isolate, so the screen keeps moving. The pixels are
  /// handed over, not copied.
  static Future<Uint8List> encodeInBackground(
    Uint8List rgba,
    int width,
    int height, {
    int quality = 85,
  }) async {
    final handed = TransferableTypedData.fromList([rgba]);
    final out = await Isolate.run(() {
      final bytes = handed.materialize().asUint8List();
      return TransferableTypedData.fromList([
        encode(bytes, width, height, quality: quality),
      ]);
    });
    return out.materialize().asUint8List();
  }

  // The standard tables of ITU T.81 annex K.
  static const _lumaQuant = <int>[
    16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55, //
    14, 13, 16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62,
    18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104, 113, 92,
    49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99,
  ];

  static const _chromaQuant = <int>[
    17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99, //
    24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
    99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
  ];

  static const _zigzag = <int>[
    0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, //
    12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
    35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
    58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63,
  ];

  static const _dcLumaBits = <int>[
    0,
    1,
    5,
    1,
    1,
    1,
    1,
    1,
    1,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ];
  static const _dcChromaBits = <int>[
    0,
    3,
    1,
    1,
    1,
    1,
    1,
    1,
    1,
    1,
    1,
    0,
    0,
    0,
    0,
    0,
  ];
  static const _dcValues = <int>[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];

  static const _acLumaBits = <int>[
    0,
    2,
    1,
    3,
    3,
    2,
    4,
    3,
    5,
    5,
    4,
    4,
    0,
    0,
    1,
    0x7d,
  ];
  static const _acChromaBits = <int>[
    0,
    2,
    1,
    2,
    4,
    4,
    3,
    4,
    7,
    5,
    4,
    4,
    0,
    1,
    2,
    0x77,
  ];

  static List<int> _span(int first, int last) => [
    for (var v = first; v <= last; v++) v,
  ];

  static final _acLumaValues = <int>[
    0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12, 0x21, 0x31, 0x41, //
    0x06, 0x13, 0x51, 0x61, 0x07, 0x22, 0x71, 0x14, 0x32, 0x81, 0x91,
    0xa1, 0x08, 0x23, 0x42, 0xb1, 0xc1, 0x15, 0x52, 0xd1, 0xf0, 0x24,
    0x33, 0x62, 0x72, 0x82, 0x09, 0x0a,
    ..._span(0x16, 0x1a), ..._span(0x25, 0x2a), ..._span(0x34, 0x3a),
    ..._span(0x43, 0x4a), ..._span(0x53, 0x5a), ..._span(0x63, 0x6a),
    ..._span(0x73, 0x7a), ..._span(0x83, 0x8a), ..._span(0x92, 0x9a),
    ..._span(0xa2, 0xaa), ..._span(0xb2, 0xba), ..._span(0xc2, 0xca),
    ..._span(0xd2, 0xda), ..._span(0xe1, 0xea), ..._span(0xf1, 0xfa),
  ];

  static final _acChromaValues = <int>[
    0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21, 0x31, 0x06, 0x12, //
    0x41, 0x51, 0x07, 0x61, 0x71, 0x13, 0x22, 0x32, 0x81, 0x08, 0x14,
    0x42, 0x91, 0xa1, 0xb1, 0xc1, 0x09, 0x23, 0x33, 0x52, 0xf0, 0x15,
    0x62, 0x72, 0xd1, 0x0a, 0x16, 0x24, 0x34, 0xe1, 0x25, 0xf1, 0x17,
    0x18, 0x19, 0x1a, 0x26, 0x27, 0x28, 0x29, 0x2a,
    ..._span(0x35, 0x3a), ..._span(0x43, 0x4a), ..._span(0x53, 0x5a),
    ..._span(0x63, 0x6a), ..._span(0x73, 0x7a), ..._span(0x82, 0x8a),
    ..._span(0x92, 0x9a), ..._span(0xa2, 0xaa), ..._span(0xb2, 0xba),
    ..._span(0xc2, 0xca), ..._span(0xd2, 0xda), ..._span(0xe2, 0xea),
    ..._span(0xf2, 0xfa),
  ];

  /// The number of values the tables hold, for the self-check in the tests.
  static List<int> get tableSizes => [
    _acLumaValues.length,
    _acLumaBits.fold(0, (a, b) => a + b),
    _acChromaValues.length,
    _acChromaBits.fold(0, (a, b) => a + b),
  ];
}

/// A Huffman table as the code and length of each symbol.
class _Huffman {
  _Huffman(this.bits, this.values)
    : code = List<int>.filled(256, 0),
      size = List<int>.filled(256, 0) {
    var next = 0;
    var k = 0;
    for (var len = 1; len <= 16; len++) {
      for (var i = 0; i < bits[len - 1]; i++) {
        code[values[k]] = next;
        size[values[k]] = len;
        next++;
        k++;
      }
      next <<= 1;
    }
  }

  final List<int> bits;
  final List<int> values;
  final List<int> code;
  final List<int> size;
}

class _Writer {
  _Writer(this.width, this.height, this.quality)
    : _luma = _scaled(JpegEncoder._lumaQuant, quality),
      _chroma = _scaled(JpegEncoder._chromaQuant, quality);

  final int width;
  final int height;
  final int quality;
  final List<int> _luma; // in zigzag order
  final List<int> _chroma;

  static final _dcLuma = _Huffman(
    JpegEncoder._dcLumaBits,
    JpegEncoder._dcValues,
  );
  static final _dcChroma = _Huffman(
    JpegEncoder._dcChromaBits,
    JpegEncoder._dcValues,
  );
  static final _acLuma = _Huffman(
    JpegEncoder._acLumaBits,
    JpegEncoder._acLumaValues,
  );
  static final _acChroma = _Huffman(
    JpegEncoder._acChromaBits,
    JpegEncoder._acChromaValues,
  );

  /// cos((2x + 1) u pi / 16), with the scale of the orthonormal transform.
  static final Float64List _cos = () {
    final t = Float64List(64);
    for (var u = 0; u < 8; u++) {
      final cu = u == 0 ? math.sqrt(1 / 8) : math.sqrt(2 / 8);
      for (var x = 0; x < 8; x++) {
        t[u * 8 + x] = cu * math.cos((2 * x + 1) * u * math.pi / 16);
      }
    }
    return t;
  }();

  static List<int> _scaled(List<int> base, int quality) {
    final scale = quality < 50 ? 5000 ~/ quality : 200 - quality * 2;
    final out = List<int>.filled(64, 1);
    for (var i = 0; i < 64; i++) {
      out[i] = ((base[JpegEncoder._zigzag[i]] * scale + 50) ~/ 100).clamp(
        1,
        255,
      );
    }
    return out;
  }

  final _out = BytesBuilder(copy: false);
  int _bitBuffer = 0;
  int _bitCount = 0;
  final _bytes = <int>[];

  Uint8List write(Uint8List rgba) {
    _marker(0xD8);
    _app0();
    _quantTable(0, _luma);
    _quantTable(1, _chroma);
    _frame();
    _huffmanTable(0x00, _dcLuma);
    _huffmanTable(0x10, _acLuma);
    _huffmanTable(0x01, _dcChroma);
    _huffmanTable(0x11, _acChroma);
    _scanHeader();
    _scan(rgba);
    _marker(0xD9);
    _flushBytes();
    return _out.takeBytes();
  }

  void _put(int b) {
    _bytes.add(b);
    if (_bytes.length >= 1 << 16) _flushBytes();
  }

  void _flushBytes() {
    if (_bytes.isEmpty) return;
    _out.add(Uint8List.fromList(_bytes));
    _bytes.clear();
  }

  void _word(int v) {
    _put((v >> 8) & 0xFF);
    _put(v & 0xFF);
  }

  void _marker(int m) {
    _put(0xFF);
    _put(m);
  }

  void _app0() {
    _marker(0xE0);
    _word(16);
    for (final c in 'JFIF'.codeUnits) {
      _put(c);
    }
    _put(0);
    _put(1);
    _put(1);
    _put(0);
    _word(1);
    _word(1);
    _put(0);
    _put(0);
  }

  void _quantTable(int id, List<int> table) {
    _marker(0xDB);
    _word(67);
    _put(id);
    for (final q in table) {
      _put(q);
    }
  }

  void _frame() {
    _marker(0xC0);
    _word(17);
    _put(8);
    _word(height);
    _word(width);
    _put(3);
    _put(1);
    _put(0x11);
    _put(0);
    _put(2);
    _put(0x11);
    _put(1);
    _put(3);
    _put(0x11);
    _put(1);
  }

  void _huffmanTable(int id, _Huffman h) {
    _marker(0xC4);
    _word(19 + h.values.length);
    _put(id);
    for (final b in h.bits) {
      _put(b);
    }
    for (final v in h.values) {
      _put(v);
    }
  }

  void _scanHeader() {
    _marker(0xDA);
    _word(12);
    _put(3);
    _put(1);
    _put(0x00);
    _put(2);
    _put(0x11);
    _put(3);
    _put(0x11);
    _put(0);
    _put(63);
    _put(0);
  }

  void _bits(int value, int length) {
    if (length == 0) return;
    _bitBuffer = (_bitBuffer << length) | (value & ((1 << length) - 1));
    _bitCount += length;
    while (_bitCount >= 8) {
      final b = (_bitBuffer >> (_bitCount - 8)) & 0xFF;
      _put(b);
      if (b == 0xFF) _put(0);
      _bitCount -= 8;
    }
    _bitBuffer &= (1 << _bitCount) - 1;
  }

  void _finishBits() {
    if (_bitCount > 0) _bits(0x7F, 8 - _bitCount);
  }

  void _scan(Uint8List rgba) {
    final blocksX = (width + 7) >> 3;
    final blocksY = (height + 7) >> 3;
    final planes = [
      Float64List(64),
      Float64List(64),
      Float64List(64),
    ]; // Y, Cb, Cr of one block, level shifted
    final tmp = Float64List(64);
    final zz = List<int>.filled(64, 0);
    var prevY = 0, prevCb = 0, prevCr = 0;
    for (var by = 0; by < blocksY; by++) {
      for (var bx = 0; bx < blocksX; bx++) {
        for (var y = 0; y < 8; y++) {
          final sy = math.min(by * 8 + y, height - 1);
          for (var x = 0; x < 8; x++) {
            final sx = math.min(bx * 8 + x, width - 1);
            final i = (sy * width + sx) * 4;
            final r = rgba[i].toDouble();
            final g = rgba[i + 1].toDouble();
            final b = rgba[i + 2].toDouble();
            final o = y * 8 + x;
            planes[0][o] = 0.299 * r + 0.587 * g + 0.114 * b - 128;
            planes[1][o] = -0.168736 * r - 0.331264 * g + 0.5 * b;
            planes[2][o] = 0.5 * r - 0.418688 * g - 0.081312 * b;
          }
        }
        prevY = _block(planes[0], tmp, zz, _luma, prevY, _dcLuma, _acLuma);
        prevCb = _block(
          planes[1],
          tmp,
          zz,
          _chroma,
          prevCb,
          _dcChroma,
          _acChroma,
        );
        prevCr = _block(
          planes[2],
          tmp,
          zz,
          _chroma,
          prevCr,
          _dcChroma,
          _acChroma,
        );
      }
    }
    _finishBits();
  }

  /// Transforms, quantises and writes one block; returns its DC value.
  int _block(
    Float64List block,
    Float64List tmp,
    List<int> zz,
    List<int> quant,
    int prevDc,
    _Huffman dc,
    _Huffman ac,
  ) {
    final c = _cos;
    // Rows, then columns.
    for (var y = 0; y < 8; y++) {
      for (var u = 0; u < 8; u++) {
        var sum = 0.0;
        for (var x = 0; x < 8; x++) {
          sum += block[y * 8 + x] * c[u * 8 + x];
        }
        tmp[y * 8 + u] = sum;
      }
    }
    for (var u = 0; u < 8; u++) {
      for (var v = 0; v < 8; v++) {
        var sum = 0.0;
        for (var y = 0; y < 8; y++) {
          sum += tmp[y * 8 + u] * c[v * 8 + y];
        }
        block[v * 8 + u] = sum;
      }
    }
    for (var i = 0; i < 64; i++) {
      final v = block[JpegEncoder._zigzag[i]] / quant[i];
      zz[i] = v.round();
    }
    final diff = zz[0] - prevDc;
    final dcSize = _category(diff);
    _bits(dc.code[dcSize], dc.size[dcSize]);
    if (dcSize > 0) _bits(diff < 0 ? diff - 1 : diff, dcSize);
    var run = 0;
    for (var i = 1; i < 64; i++) {
      final v = zz[i];
      if (v == 0) {
        run++;
        continue;
      }
      while (run > 15) {
        _bits(ac.code[0xF0], ac.size[0xF0]);
        run -= 16;
      }
      final s = _category(v);
      final sym = (run << 4) | s;
      _bits(ac.code[sym], ac.size[sym]);
      _bits(v < 0 ? v - 1 : v, s);
      run = 0;
    }
    if (run > 0) _bits(ac.code[0], ac.size[0]);
    return zz[0];
  }

  static int _category(int v) {
    var a = v.abs();
    var n = 0;
    while (a != 0) {
      n++;
      a >>= 1;
    }
    return n;
  }
}
