import 'package:flutter/widgets.dart';

// Inter variable. Use the optical size axis to tighten display lettering
// independently of the size and system scaling used for layout.
abstract final class AtlasType {
  static const display = TextStyle(
    fontSize: 32,
    height: 42 / 32,
    letterSpacing: -1.32,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('opsz', 28), FontVariation('wght', 705)],
  );
  static const title = TextStyle(
    fontSize: 19,
    height: 24 / 19,
    letterSpacing: -.55,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('opsz', 21)],
  );
  static const section = TextStyle(
    fontSize: 17,
    height: 22 / 17,
    letterSpacing: -.43,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('opsz', 19)],
  );
  static const card = TextStyle(
    fontSize: 16,
    height: 23 / 16,
    letterSpacing: -.45,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('opsz', 21)],
  );
  static const detail = TextStyle(
    fontSize: 13,
    height: 19 / 13,
    letterSpacing: -.32,
    fontVariations: [FontVariation('opsz', 17)],
  );
  static const caption = TextStyle(
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: -.18,
    fontVariations: [FontVariation('opsz', 17)],
  );
  static const action = TextStyle(
    fontSize: 15,
    height: 20 / 15,
    letterSpacing: -.51,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('opsz', 20)],
  );
  static const body = TextStyle(
    fontSize: 16,
    height: 22 / 16,
    letterSpacing: -.36,
  );
  static const message = TextStyle(
    fontSize: 17,
    height: 24 / 17,
    letterSpacing: -.4,
  );
  static const prose = TextStyle(
    fontSize: 15,
    height: 21 / 15,
    letterSpacing: -.28,
  );
}
