import 'dart:collection';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

import 'image_utils.dart';
import 'logger.dart';

/// How the logo is adapted for a dark background (the iOS Dark icon and the
/// dark native splash) when no separate dark image is given.
enum DarkLogoStyle {
  /// Fix only what would be (nearly) invisible and leave the rest alone.
  auto,

  /// Turn the whole logo into a single-color silhouette: white on a dark
  /// background, black on a light one.
  white,

  /// Use the logo as it is.
  keep;

  /// Parses the `dark_logo_style` setting. `null` means [auto].
  static DarkLogoStyle parse(String? value) {
    if (value == null) return DarkLogoStyle.auto;
    final wanted = value.trim().toLowerCase();
    for (final style in DarkLogoStyle.values) {
      if (style.name == wanted) return style;
    }
    throw Exception(
      'Invalid "dark_logo_style": "$value". Use "auto", "white" or "keep".',
    );
  }
}

/// Makes a logo readable on a given dark (or any) background color.
class DarkLogo {
  DarkLogo._();

  /// Pixels with a contrast ratio below this against the canvas are fixed.
  static const double _minContrast = 2.5;

  /// Contrast ratio a lightened (or darkened) color is moved to.
  static const double _targetContrast = 3.0;

  /// A logo counts as mostly dark when more than this share of its visible
  /// pixels has a contrast ratio below 2:1 against the canvas.
  static const double _mostlyDarkShare = 0.5;

  /// Channels of a neutral (black, white, gray) pixel differ by at most this.
  static const int _neutralChroma = 24;

  /// Luminance at which black and white have the same contrast.
  static const double _crossover = 0.179;

  /// Returns [logo] adapted for [canvas] according to [style].
  ///
  /// The returned image is [logo] itself (the same instance) when nothing had
  /// to change, so callers can use `identical` to find out. [logo] is never
  /// modified.
  ///
  /// [logo] must be 8-bit RGBA (see [ImageUtils.loadAndValidateIcon]).
  static img.Image adapt(
    img.Image logo,
    img.ColorRgb8 canvas,
    DarkLogoStyle style,
  ) {
    switch (style) {
      case DarkLogoStyle.keep:
        return logo;
      case DarkLogoStyle.white:
        return _silhouette(logo, canvas);
      case DarkLogoStyle.auto:
        return _auto(logo, canvas);
    }
  }

  static img.Image _silhouette(img.Image logo, img.ColorRgb8 canvas) {
    if (!ImageUtils.hasTransparency(logo)) {
      Logger.warn(
        '"dark_logo_style: white" needs a logo with a transparent '
        'background. Using "auto" instead.',
      );
      return _auto(logo, canvas);
    }
    final value = _canvasLuminance(canvas) <= _crossover ? 255 : 0;
    final result = img.Image.from(logo);
    for (int y = 0; y < result.height; y++) {
      for (int x = 0; x < result.width; x++) {
        final alpha = result.getPixel(x, y).a;
        if (alpha > 0) {
          result.setPixelRgba(x, y, value, value, value, alpha);
        }
      }
    }
    return result;
  }

  static img.Image _auto(img.Image logo, img.ColorRgb8 canvas) {
    final share = ImageUtils.lowContrastShare(logo, canvas);
    if (share == null) return logo;

    final mostlyDark = share > _mostlyDarkShare;
    final canvasLuminance = _canvasLuminance(canvas);
    final lighten = canvasLuminance <= _crossover;

    final result = img.Image.from(logo);
    final cache = HashMap<int, int>();
    var changed = false;

    for (int y = 0; y < result.height; y++) {
      for (int x = 0; x < result.width; x++) {
        final pixel = result.getPixel(x, y);
        if (pixel.a == 0) continue;
        final r = pixel.r.toInt();
        final g = pixel.g.toInt();
        final b = pixel.b.toInt();
        final key = (r << 16) | (g << 8) | b;
        final fixed = cache[key] ??= _fixColor(
          r,
          g,
          b,
          canvasLuminance,
          lighten,
          mostlyDark,
        );
        if (fixed != key) {
          result.setPixelRgba(
            x,
            y,
            (fixed >> 16) & 0xFF,
            (fixed >> 8) & 0xFF,
            fixed & 0xFF,
            pixel.a,
          );
          changed = true;
        }
      }
    }
    return changed ? result : logo;
  }

  /// Returns the packed 0xRRGGBB color a pixel should have (the same value
  /// when it needs no change).
  static int _fixColor(
    int r,
    int g,
    int b,
    double canvasLuminance,
    bool lighten,
    bool mostlyDark,
  ) {
    final contrast = _contrast(
      ImageUtils.relativeLuminance(r, g, b),
      canvasLuminance,
    );
    final neutral =
        math.max(r, math.max(g, b)) - math.min(r, math.min(g, b)) <=
        _neutralChroma;

    if (neutral) {
      if (mostlyDark || contrast < _minContrast) {
        return ((255 - r) << 16) | ((255 - g) << 8) | (255 - b);
      }
      return (r << 16) | (g << 8) | b;
    }
    if (contrast < _minContrast) {
      return _shiftLightness(r, g, b, canvasLuminance, lighten);
    }
    return (r << 16) | (g << 8) | b;
  }

  /// Moves the lightness of a color (keeping hue and saturation) just far
  /// enough to reach [_targetContrast] against the canvas.
  static int _shiftLightness(
    int r,
    int g,
    int b,
    double canvasLuminance,
    bool lighten,
  ) {
    final hsl = _rgbToHsl(r, g, b);
    final hue = hsl[0];
    final saturation = hsl[1];
    final lightness = hsl[2];

    var near = lightness; // fails the target
    var far = lighten ? 1.0 : 0.0; // reaches it
    for (int i = 0; i < 18; i++) {
      final mid = (near + far) / 2;
      final rgb = _hslToRgb(hue, saturation, mid);
      final contrast = _contrast(
        ImageUtils.relativeLuminance(
          (rgb >> 16) & 0xFF,
          (rgb >> 8) & 0xFF,
          rgb & 0xFF,
        ),
        canvasLuminance,
      );
      if (contrast >= _targetContrast) {
        far = mid;
      } else {
        near = mid;
      }
    }
    return _hslToRgb(hue, saturation, far);
  }

  static double _canvasLuminance(img.ColorRgb8 canvas) =>
      ImageUtils.relativeLuminance(
        canvas.r.toInt(),
        canvas.g.toInt(),
        canvas.b.toInt(),
      );

  static double _contrast(double a, double b) {
    final lighter = math.max(a, b);
    final darker = math.min(a, b);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Returns [hue, saturation, lightness], each 0 to 1.
  static List<double> _rgbToHsl(int r, int g, int b) {
    final rf = r / 255;
    final gf = g / 255;
    final bf = b / 255;
    final maxC = math.max(rf, math.max(gf, bf));
    final minC = math.min(rf, math.min(gf, bf));
    final lightness = (maxC + minC) / 2;
    final delta = maxC - minC;
    if (delta == 0) return [0, 0, lightness];

    final saturation = lightness > 0.5
        ? delta / (2 - maxC - minC)
        : delta / (maxC + minC);
    double hue;
    if (maxC == rf) {
      hue = (gf - bf) / delta + (gf < bf ? 6 : 0);
    } else if (maxC == gf) {
      hue = (bf - rf) / delta + 2;
    } else {
      hue = (rf - gf) / delta + 4;
    }
    return [hue / 6, saturation, lightness];
  }

  /// Returns a packed 0xRRGGBB color.
  static int _hslToRgb(double h, double s, double l) {
    if (s == 0) {
      final v = (l * 255).round();
      return (v << 16) | (v << 8) | v;
    }
    final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    int channel(double t) {
      var tt = t;
      if (tt < 0) tt += 1;
      if (tt > 1) tt -= 1;
      double v;
      if (tt < 1 / 6) {
        v = p + (q - p) * 6 * tt;
      } else if (tt < 1 / 2) {
        v = q;
      } else if (tt < 2 / 3) {
        v = p + (q - p) * (2 / 3 - tt) * 6;
      } else {
        v = p;
      }
      return (v * 255).round().clamp(0, 255);
    }

    return (channel(h + 1 / 3) << 16) | (channel(h) << 8) | channel(h - 1 / 3);
  }
}
