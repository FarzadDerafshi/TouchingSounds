import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The web app's colours (app/static/index.html), dark and light.
class Tc extends ThemeExtension<Tc> {
  final bool dark;
  final Color bg, bgGrad, surface, surface2, hover, border, text, dim, faint;
  final Color accent, accentHi, accentLo, accentSoft, onAccent, green, red, heart;
  const Tc({
    required this.dark, required this.bg, required this.bgGrad, required this.surface,
    required this.surface2, required this.hover, required this.border, required this.text,
    required this.dim, required this.faint, required this.accent, required this.accentHi,
    required this.accentLo, required this.accentSoft, required this.onAccent,
    required this.green, required this.red, required this.heart,
  });

  static const night = Tc(
    dark: true, bg: Color(0xFF10141B), bgGrad: Color(0xFF181928), surface: Color(0xFF1E242E),
    surface2: Color(0xFF282E38), hover: Color(0xFF323843), border: Color(0x8C3C434D),
    text: Color(0xFFF0F2F4), dim: Color(0xFF9DA5B1), faint: Color(0xFF7B828E),
    accent: Color(0xFFED914C), accentHi: Color(0xFFFEA668), accentLo: Color(0xFFCF6F19),
    accentSoft: Color(0x29ED914C), onAccent: Color(0xFF0F0A07), green: Color(0xFF58C66E),
    red: Color(0xFFF05653), heart: Color(0xFFFA5570),
  );
  static const day = Tc(
    dark: false, bg: Color(0xFFF3F2ED), bgGrad: Color(0xFFEBE8DF), surface: Color(0xFFFCFCFA),
    surface2: Color(0xFFF0EEEA), hover: Color(0xFFE3E1DB), border: Color(0xFFD0CEC7),
    text: Color(0xFF171B20), dim: Color(0xFF474D58), faint: Color(0xFF6E747C),
    accent: Color(0xFFC85D00), accentHi: Color(0xFFBB5000), accentLo: Color(0xFFB13F00),
    accentSoft: Color(0x1FC85D00), onAccent: Color(0xFFFFFBF9), green: Color(0xFF2F9E48),
    red: Color(0xFFD93A3A), heart: Color(0xFFDA2751),
  );

  @override
  Tc copyWith() => this;
  @override
  Tc lerp(Tc? other, double t) => t < .5 ? this : other ?? this;
}

extension TcContext on BuildContext {
  Tc get c => Theme.of(this).extension<Tc>()!;
}

ThemeData buildTheme(Tc c) {
  final scheme = ColorScheme.fromSeed(
    seedColor: c.accent, brightness: c.dark ? Brightness.dark : Brightness.light,
  ).copyWith(
    primary: c.accent, onPrimary: c.onAccent, surface: c.surface, onSurface: c.text,
    onSurfaceVariant: c.dim, outline: c.border, error: c.red,
    surfaceContainerHigh: c.surface, surfaceContainerHighest: c.surface2,
    primaryContainer: c.accentSoft, onPrimaryContainer: c.accentHi,
  );
  final line = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c.border));
  return ThemeData(
    useMaterial3: true, colorScheme: scheme, extensions: [c],
    scaffoldBackgroundColor: c.bg, canvasColor: c.surface,
    splashColor: c.accentSoft, highlightColor: c.accentSoft,
    dividerColor: c.border,
    sliderTheme: SliderThemeData(
      trackHeight: 6, activeTrackColor: c.accent, inactiveTrackColor: c.surface2,
      thumbColor: c.text, overlayColor: c.accentSoft,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accent : c.border),
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: c.surface, hintStyle: TextStyle(color: c.faint),
      border: line, enabledBorder: line,
      focusedBorder: line.copyWith(borderSide: BorderSide(color: c.accent, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}

SystemUiOverlayStyle barsFor(Tc c) =>
    (c.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    );

/// The web app's own line icons.
const _paths = {
  'note': '<path fill="#fff" stroke="none" d="M9 18V5l12-2v13h-1.5V5.2L10.500 6.800V18z"/><circle fill="#fff" stroke="none" cx="6.500" cy="18" r="3.500"/><circle fill="#fff" stroke="none" cx="17.500" cy="16" r="3.500"/>',
  'radio': '<path d="M4.900 19.100a10 10 0 0 1 0-14.200M7.800 16.200a6 6 0 0 1 0-8.400M16.200 7.800a6 6 0 0 1 0 8.400M19.100 4.900a10 10 0 0 1 0 14.200"/><circle cx="12" cy="12" r="2"/>',
  'search': '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.500-3.500"/>',
  'heart': '<path d="M19 14c1.500-1.500 3-3.200 3-5.500A5.500 5.500 0 0 0 16.500 3c-1.800 0-3 .5-4.500 2-1.500-1.500-2.700-2-4.500-2A5.500 5.500 0 0 0 2 8.500c0 2.300 1.500 4 3 5.500l7 7Z"/>',
  'clock': '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  'play': '<path fill="#fff" stroke="none" d="M8 5v14l11-7z"/>',
  'pause': '<rect fill="#fff" stroke="none" x="6" y="5" width="4" height="14" rx="1"/><rect fill="#fff" stroke="none" x="14" y="5" width="4" height="14" rx="1"/>',
  'stop': '<rect fill="#fff" stroke="none" x="6" y="6" width="12" height="12" rx="1.500"/>',
  'prev': '<path fill="#fff" stroke="none" d="M6 6h2v12H6zM20 6L9 12l11 6z"/>',
  'next': '<path fill="#fff" stroke="none" d="M16 6h2v12h-2zM4 6l11 6-11 6z"/>',
  'pin': '<rect x="3" y="3" width="7" height="7" rx="1.500"/><rect x="14" y="3" width="7" height="7" rx="1.500"/><rect x="3" y="14" width="7" height="7" rx="1.500"/><path d="M17.500 14v7M14 17.500h7"/>',
  'speaker': '<rect x="5" y="2" width="14" height="20" rx="3"/><circle cx="12" cy="14" r="4"/><circle cx="12" cy="6.500" r="1"/>',
  'phone': '<rect x="6" y="2.500" width="12" height="19" rx="2.500"/><path d="M11 18h2"/>',
  'down': '<path d="m6 9 6 6 6-6"/>',
  'power': '<path d="M12 3v8"/><path d="M6.400 6.600a8 8 0 1 0 11.200 0"/>',
  'sleep': '<path d="M20 14.500A8 8 0 1 1 9.500 4a6.500 6.500 0 0 0 10.500 10.500z"/><path d="M15 4h4l-4 4h4"/>',
  'alarm': '<circle cx="12" cy="13" r="8"/><path d="M12 9v4l2.500 2M5 3 2 6M22 6l-3-3M6.400 19.600 5 21M17.600 19.600 19 21"/>',
  'volume': '<path d="M11 5 6 9H2v6h4l5 4z"/><path d="M15.500 8.500a5 5 0 0 1 0 7"/>',
  'muted': '<path d="M11 5 6 9H2v6h4l5 4z"/><path d="M23 9l-6 6M17 9l6 6"/>',
  'sun': '<path d="M12 3v2M12 19v2M4.200 4.200l1.400 1.400M18.400 18.400l1.400 1.400M3 12h2M19 12h2M4.200 19.800l1.400-1.400M18.400 5.600l1.400-1.400"/><circle cx="12" cy="12" r="4"/>',
  'moon': '<path d="M21 12.790A9 9 0 1 1 11.210 3 7 7 0 0 0 21 12.790z"/>',
  'auto': '<circle cx="12" cy="12" r="9"/><path d="M12 3a9 9 0 0 0 0 18z" fill="#fff"/>',
  'close': '<path d="M6 6l12 12M18 6L6 18"/>',
  'back': '<path d="M15 5l-7 7 7 7"/>',
  'check': '<path d="M5 12.500l4.500 4.500L19 7.500"/>',
  'plus': '<path d="M12 5v14M5 12h14"/>',
  'share': '<path d="M12 3v13M7 8l5-5 5 5"/><path d="M5 13v6a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-6"/>',
  'chat': '<path d="M4 20l1.300-4A8.500 8.500 0 1 1 8.500 19z"/>',
  'cable': '<rect x="7" y="2" width="10" height="7" rx="1.500"/><path d="M10 5h4M12 9v5a4 4 0 0 1-4 4H5M5 15v6"/>',
  'buttons': '<rect x="3" y="7" width="18" height="10" rx="3"/><circle cx="8" cy="12" r="1.600"/><circle cx="12" cy="12" r="1.600"/><circle cx="16" cy="12" r="1.600"/>',
  'lock': '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  'warn': '<path d="M12 4l9 16H3z"/><path d="M12 10v4M12 17v.5"/>',
  'eye': '<path d="M2 12s3.500-7 10-7 10 7 10 7-3.500 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
  'info': '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8v.5"/>',
};

class TsIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;
  final bool filled;
  const TsIcon(this.name, {super.key, this.size = 20, this.color, this.filled = false});

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="${filled ? '#fff' : 'none'}" '
        'stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${_paths[name]}</svg>',
        width: size, height: size,
        colorFilter: ColorFilter.mode(color ?? context.c.text, BlendMode.srcIn),
      );
}
