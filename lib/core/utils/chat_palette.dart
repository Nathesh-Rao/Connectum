import 'package:flutter/widgets.dart';

import 'package:connectum/core/theme/theme.dart';
import 'avatar_palette.dart';

/// One text/background pair of a [ChatPalette] that must be readable.
class ChatContrastPair {
  const ChatContrastPair(this.name, this.foreground, this.background);

  final String name;
  final Color foreground;
  final Color background;
}

/// The colours of one chat, derived at runtime from the hue of the chat's
/// avatar ([AvatarPalette.hueOf]), so the chat screen matches the chat list.
/// Every role is a ready colour: widgets never compute or hardcode one.
/// Cached per hue; [ChatPaletteScope] provides one to a subtree, and any
/// other palette can be put there later (a user-selectable theme).
class ChatPalette {
  ChatPalette._(this.hue, AvatarHue? source)
    : avatar = source == null
          ? AvatarPalette.neutral
          : AvatarPalette.colorsOf(source) {
    final h = hue.hue;
    final sat = hue.foregroundSaturation.clamp(0.45, 0.85);
    final base = HSLColor.fromAHSL(1, h, 0.7, 0.5).toColor();
    surface = AppColors.surface;
    background = surface;
    soft = Color.alphaBlend(base.withValues(alpha: 0.14), surface);
    softStrong = Color.alphaBlend(base.withValues(alpha: 0.22), surface);
    selection = base.withValues(alpha: 0.18);

    var out = HSLColor.fromAHSL(1, h, sat.toDouble(), 0.40);
    Color outColor = out.toColor();
    for (var i = 0; i < 20; i++) {
      final lifted = Color.alphaBlend(
        AppColors.white.withValues(alpha: _liftAlpha),
        outColor,
      );
      if (contrast(AppColors.white, lifted) >= _min) break;
      out = out.withLightness((out.lightness - 0.02).clamp(0.05, 1.0));
      outColor = out.toColor();
    }
    outgoing = outColor;
    outgoingFlash = HSLColor.fromColor(outgoing)
        .withLightness(
          (HSLColor.fromColor(outgoing).lightness - 0.1).clamp(0.0, 1.0),
        )
        .toColor();
    onOutgoing = AppColors.white;
    onOutgoingSoft = AppColors.white.withValues(alpha: _liftAlpha);
    final lifted = Color.alphaBlend(onOutgoingSoft, outgoing);
    fileTileMine = _tile(AppColors.white, lifted);
    onOutgoingMeta = _lighten(outgoing, lifted);
    tickSent = onOutgoingMeta;
    tickRead = _brightAccent(h, outgoing);
    onOutgoingAccent = tickRead;
    tickFailed = AppTones.red.tintStrong;
    outgoingQuoteFill = Color.alphaBlend(
      AppColors.white.withValues(alpha: 0.14),
      outgoing,
    );

    incoming = Color.alphaBlend(
      base.withValues(alpha: _incomingAlpha),
      surface,
    );
    fileTileTheirs = _tile(AppColors.ink, softStrong);
    incomingBorder = Color.alphaBlend(base.withValues(alpha: 0.2), surface);
    var edge = HSLColor.fromAHSL(1, h, 0.7, 0.5);
    for (var i = 0; i < 40; i++) {
      if (contrast(edge.toColor(), surface) >= _edgeMinContrast) break;
      edge = edge.withLightness((edge.lightness - 0.02).clamp(0.0, 1.0));
    }
    incomingEdge = edge.toColor();
    onIncoming = AppColors.ink;
    waitingFill = base.withValues(alpha: 0.15);
    waitingBorder = base.withValues(alpha: 0.30);
    final waitingOn = Color.alphaBlend(waitingFill, surface);
    incomingMeta = _fit(
      _fit(AppColors.muted, softStrong, _min),
      waitingOn,
      _min,
    );
    accent = _fit(
      HSLColor.fromAHSL(1, h, sat.toDouble(), 0.42).toColor(),
      softStrong,
      _min,
    );
    onAccent = AppColors.white;
    strong = AvatarPalette.readable(avatar, softStrong).foreground;
    onSoft = _fit(AppColors.muted, softStrong, _min);
    waitingText = _fit(AppColors.muted, waitingOn, _min);
    waitingMeta = waitingText;
    waitingLink = _fit(accent, waitingOn, _min);

    chipFill = surface.withValues(alpha: 0.88);
    onChip = accent;
    mediaChipFill = AppColors.ink.withValues(alpha: 0.55);
    onMediaChip = AppColors.white;
  }

  static const double _incomingAlpha = 0.10;
  static const double _incomingEdgeMinContrast = 1.15;
  static const double _edgeMinContrast = 2.0;
  static const double _liftAlpha = 0.18;
  static const double _min = 4.5;

  /// The hue this palette is derived from: the avatar's own hue, or the brand
  /// blue for a chat whose name has no letters.
  final AvatarHue hue;

  /// The avatar colours of the same chat; the list shows exactly these.
  final AvatarColors avatar;

  late final Color surface;

  /// The chat's background: the plain surface (white), no tint.
  late final Color background;

  /// Soft accent: chips, quote fills, the notice, the received file card.
  late final Color soft;

  /// The stronger soft tint: a flash on a received bubble, the contrast base.
  late final Color softStrong;

  /// Selection band across a row (translucent).
  late final Color selection;

  /// Outgoing bubble: the strong variant of the hue, white text on it.
  late final Color outgoing;
  late final Color outgoingFlash;
  late final Color onOutgoing;
  late final Color onOutgoingMeta;

  /// A lighter translucent surface on [outgoing]: file cards, reply quotes.
  late final Color onOutgoingSoft;
  late final Color outgoingQuoteFill;

  /// Links, mentions and quote bars drawn on [outgoing].
  late final Color onOutgoingAccent;

  /// Ticks on [outgoing]: sent and delivered a light tone, read a bright
  /// accent tone.
  late final Color tickSent;
  late final Color tickRead;
  late final Color tickFailed;

  /// The leading tile of a file card: a translucent tone of the bubble's text
  /// colour (white on mine, ink on theirs), as strong as still reads 4.5:1
  /// for that text colour over the card it sits on.
  late final Color fileTileMine;
  late final Color fileTileTheirs;

  /// Received bubbles: the accent at 10 % over the surface (the tint the chat
  /// background used to have). Inner cards on it (quote block, file card) use
  /// the deeper [softStrong]. [incomingBorder] is the same hue at 20 %.
  late final Color incoming;
  late final Color incomingBorder;

  /// The edge of a card from the other side: the hue of [incoming] (and of
  /// [incomingBorder]), darkened until it reads at 2:1 or more on white.
  late final Color incomingEdge;
  late final Color onIncoming;
  late final Color incomingMeta;

  /// Strong accent: links, the send button, scroll-to-bottom, quote bars.
  late final Color accent;
  late final Color onAccent;

  /// The strong version of this hue as a person's colour: their name text in a
  /// group bubble and the header, border and tail of a card they sent. It is
  /// [AvatarPalette.readable] of the avatar colour over [softStrong], so it
  /// reads as text on every tint of this palette and carries [onOutgoing]
  /// (white) as the text on it at 4.5:1 or more.
  late final Color strong;

  /// Text on [soft] and [softStrong].
  late final Color onSoft;

  /// The slim "waiting for this message" bubble (translucent).
  late final Color waitingFill;
  late final Color waitingBorder;
  late final Color waitingText;

  /// The time of the waiting bubble: the same colour as [waitingText].
  late final Color waitingMeta;
  late final Color waitingLink;

  /// Date chips (translucent surface, palette text).
  late final Color chipFill;
  late final Color onChip;

  /// The time on a picture without a caption.
  late final Color mediaChipFill;
  late final Color onMediaChip;

  /// The colour of the text and the time for a bubble of this side.
  Color textFor({required bool isMine}) => isMine ? onOutgoing : onIncoming;
  Color metaFor({required bool isMine}) =>
      isMine ? onOutgoingMeta : incomingMeta;
  Color fileTileFor({required bool isMine}) =>
      isMine ? fileTileMine : fileTileTheirs;
  Color fillFor({required bool isMine}) => isMine ? outgoing : incoming;

  /// Whether a received bubble needs its hairline: the tint on white is
  /// subtle when the contrast of the two is under 1.15.
  bool get isIncomingBordered =>
      contrast(incoming, surface) < _incomingEdgeMinContrast;

  /// The hairline of a bubble of this side, or null (mine never has one).
  Color? edgeFor({required bool isMine}) =>
      isMine || !isIncomingBordered ? null : incomingBorder;

  /// The strong colour of a side: the chat accent on mine, [strong] of the
  /// sender's palette on theirs. The header, border and tail of a record card.
  Color strongFor({required bool isMine}) => isMine ? outgoing : strong;

  /// The border and tail of a card (record, form, request, unsupported): the
  /// chat accent on mine, [incomingEdge] (the received bubbles' hue) on theirs.
  Color recordBorderFor({required bool isMine}) =>
      isMine ? outgoing : incomingEdge;

  /// The hairlines inside a record card (dividers) and the tile behind its
  /// small icon: soft tints of this hue.
  Color get lineTint => incomingBorder;
  Color get tileTint => soft;

  /// The inner card of a bubble of this side (received file card, quote).
  Color innerFor({required bool isMine}) =>
      isMine ? onOutgoingSoft : softStrong;

  /// Every text or icon colour with the colour it sits on, for the contrast
  /// test. Translucent fills are measured over what they sit on.
  List<ChatContrastPair> get pairs {
    final lifted = Color.alphaBlend(onOutgoingSoft, outgoing);
    final waiting = Color.alphaBlend(waitingFill, surface);
    final chip = Color.alphaBlend(chipFill, surface);
    return [
      ChatContrastPair('on outgoing', onOutgoing, outgoing),
      ChatContrastPair('on outgoing flash', onOutgoing, outgoingFlash),
      ChatContrastPair('on outgoing, lifted', onOutgoing, lifted),
      ChatContrastPair('outgoing meta', onOutgoingMeta, outgoing),
      ChatContrastPair('outgoing meta, lifted', onOutgoingMeta, lifted),
      ChatContrastPair('tick sent', tickSent, outgoing),
      ChatContrastPair('tick read', tickRead, outgoing),
      ChatContrastPair(
        'on outgoing, quote fill',
        onOutgoing,
        outgoingQuoteFill,
      ),
      ChatContrastPair(
        'outgoing meta, quote fill',
        onOutgoingMeta,
        outgoingQuoteFill,
      ),
      ChatContrastPair('outgoing link', onOutgoingAccent, outgoing),
      ChatContrastPair('on incoming', onIncoming, incoming),
      ChatContrastPair('on incoming, soft', onIncoming, soft),
      ChatContrastPair('on incoming, flash', onIncoming, softStrong),
      ChatContrastPair(
        'file tile label, mine',
        onOutgoing,
        Color.alphaBlend(fileTileMine, lifted),
      ),
      ChatContrastPair(
        'file tile label, theirs',
        onIncoming,
        Color.alphaBlend(fileTileTheirs, softStrong),
      ),
      ChatContrastPair('incoming meta', incomingMeta, incoming),
      ChatContrastPair('incoming meta, soft', incomingMeta, soft),
      ChatContrastPair('incoming meta, inner', incomingMeta, softStrong),
      ChatContrastPair('on incoming, inner', onIncoming, softStrong),
      ChatContrastPair('accent on incoming', accent, incoming),
      ChatContrastPair('on soft, incoming', onSoft, incoming),
      ChatContrastPair('incoming meta, white', incomingMeta, surface),
      ChatContrastPair('waiting meta', waitingMeta, waiting),
      ChatContrastPair('accent on white', accent, surface),
      ChatContrastPair('accent on background', accent, background),
      ChatContrastPair('accent on soft', accent, soft),
      ChatContrastPair('accent on soft strong', accent, softStrong),
      ChatContrastPair('on accent', onAccent, accent),
      ChatContrastPair('strong on incoming', strong, incoming),
      ChatContrastPair('strong on soft', strong, soft),
      ChatContrastPair('strong on soft strong', strong, softStrong),
      ChatContrastPair('strong on white', strong, surface),
      ChatContrastPair('on strong', onOutgoing, strong),
      ChatContrastPair('on soft', onSoft, soft),
      ChatContrastPair('on soft strong', onSoft, softStrong),
      ChatContrastPair('waiting text', waitingText, waiting),
      ChatContrastPair('waiting link', waitingLink, waiting),
      ChatContrastPair('waiting on incoming meta', incomingMeta, waiting),
      ChatContrastPair('on chip', onChip, chip),
      ChatContrastPair('muted on background', incomingMeta, background),
      ChatContrastPair('media chip', onMediaChip, mediaChipFill),
    ];
  }

  /// [ink] at the strongest of a few alphas that keeps [ink] readable (4.5:1)
  /// as text on the tile over [card].
  static Color _tile(Color ink, Color card) {
    for (final a in const [0.16, 0.12, 0.08, 0.04]) {
      final tile = ink.withValues(alpha: a);
      if (contrast(ink, Color.alphaBlend(tile, card)) >= _min) return tile;
    }
    return ink.withValues(alpha: 0.0);
  }

  /// WCAG contrast ratio of two opaque colours.
  static double contrast(Color a, Color b) => AvatarPalette.contrast(a, b);

  /// [from] moved in lightness (darker) until it reads on [on].
  static Color _fit(Color from, Color on, double min) {
    var hsl = HSLColor.fromColor(from);
    var c = from;
    for (var i = 0; i < 40 && contrast(c, on) < min; i++) {
      hsl = hsl.withLightness((hsl.lightness - 0.02).clamp(0.0, 1.0));
      c = hsl.toColor();
    }
    return c;
  }

  /// A light tone of the bubble colour (towards white) that reads on [on].
  static Color _lighten(Color from, Color on) {
    for (var t = 0.78; t < 1; t += 0.02) {
      final c = Color.lerp(from, AppColors.white, t)!;
      if (contrast(c, on) >= _min) return c;
    }
    return AppColors.white;
  }

  /// A bright, saturated tone of [h] that reads on [on] (the "read" tick).
  static Color _brightAccent(double h, Color on) {
    var hsl = HSLColor.fromAHSL(1, h, 1, 0.66);
    var c = hsl.toColor();
    for (var i = 0; i < 20 && contrast(c, on) < _min; i++) {
      hsl = hsl.withLightness((hsl.lightness + 0.02).clamp(0.0, 0.97));
      c = hsl.toColor();
    }
    return c;
  }

  static final _cache = <int, ChatPalette>{};

  static ChatPalette _forIndex(int index) => _cache[index] ??= ChatPalette._(
    index < 0 ? AvatarPalette.hues[_neutralIndex] : AvatarPalette.hues[index],
    index < 0 ? null : AvatarPalette.hues[index],
  );

  /// The palette of the chat whose avatar is drawn from [name]: the same
  /// input the chat list uses, so the colours always match it.
  static ChatPalette forName(String name) =>
      _forIndex(AvatarPalette.indexOf(name));

  /// The palette of a person in a group: their bubbles take the soft tint of
  /// this palette and their name the [strong] colour. The same input as their
  /// avatar and name colour ([AvatarPalette.forPerson]), so all three agree.
  static ChatPalette forSender(String name) => forName(name);

  /// One palette per hue plus the neutral one, for tests and a future picker.
  static List<ChatPalette> get all => [
    for (var i = -1; i < AvatarPalette.hues.length; i++) _forIndex(i),
  ];

  /// The brand blue, used for a chat whose name has no letters.
  static const _neutralIndex = 3;

  static ChatPalette get neutral => forName('');

  /// The palette of the chat above [context], or the neutral blue one.
  static ChatPalette of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ChatPaletteScope>();
    return scope?.palette ?? neutral;
  }
}

/// Provides one [ChatPalette] to everything under a chat screen.
class ChatPaletteScope extends InheritedWidget {
  const ChatPaletteScope({
    super.key,
    required this.palette,
    required super.child,
  });

  final ChatPalette palette;

  @override
  bool updateShouldNotify(ChatPaletteScope oldWidget) =>
      palette != oldWidget.palette;
}
