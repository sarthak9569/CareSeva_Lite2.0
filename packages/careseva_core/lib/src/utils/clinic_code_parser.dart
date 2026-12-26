/// Parses and validates CareSeva Lite clinic codes from raw input, QR payloads,
/// and deep links (`careseva://clinic/CS-XXXXXX` or `https://.../c/CS-XXXXXX`).
class ClinicCodeParser {
  const ClinicCodeParser._();

  static final RegExp _codeRegex =
      RegExp(r'CS-[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{6}');

  static String? extract(String rawInput) {
    final cleaned = rawInput.trim().toUpperCase();
    if (cleaned.isEmpty) return null;

    // Direct match
    final direct = _codeRegex.firstMatch(cleaned);
    if (direct != null) return direct.group(0);

    // Handle URI path segments
    final uri = Uri.tryParse(rawInput.trim());
    if (uri != null && uri.pathSegments.isNotEmpty) {
      for (final seg in uri.pathSegments.reversed) {
        final m = _codeRegex.firstMatch(seg.toUpperCase());
        if (m != null) return m.group(0);
      }
    }

    // Allow users who omit the "CS-" prefix
    final bare = RegExp(r'^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{6}$');
    if (bare.hasMatch(cleaned)) {
      return 'CS-$cleaned';
    }

    return null;
  }

  static bool isValid(String rawInput) => extract(rawInput) != null;

  static String deepLinkUri(String clinicCode) =>
      'careseva://clinic/${clinicCode.toUpperCase()}';
}

/// Parses secure walk-in queue ticket tracking tokens from QR codes or URLs
/// (`careseva://track/<token>` or `https://careseva.app/t/<token>`).
class TrackingTokenParser {
  const TrackingTokenParser._();

  static final RegExp _tokenRegex = RegExp(r'\b[a-f0-9]{32}\b');

  static String? extract(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final isTrackScheme =
          uri.scheme.toLowerCase() == 'careseva' &&
          uri.host.toLowerCase() == 'track';
      final hasTrackSegment =
          uri.pathSegments.any((s) => s.toLowerCase() == 't');
      if (isTrackScheme || hasTrackSegment) {
        for (final seg in uri.pathSegments.reversed) {
          final match = _tokenRegex.firstMatch(seg.toLowerCase());
          if (match != null) return match.group(0);
        }
      }
    }

    final exact = RegExp(r'^[a-f0-9]{32}$');
    final lower = trimmed.toLowerCase();
    if (exact.hasMatch(lower)) return lower;

    return null;
  }

  static bool isValid(String rawInput) => extract(rawInput) != null;

  static String buildTrackingUrl(String baseUrl, String token) {
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return '$cleanBase/${token.toLowerCase()}';
  }

  static String deepLinkUri(String token) =>
      'careseva://track/${token.toLowerCase()}';
}
