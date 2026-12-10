import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Network image that works on every platform.
///
/// Two web-specific problems are handled here:
///
/// 1. `CachedNetworkImage` depends on `flutter_cache_manager` (dart:io file
///    system), which is unsupported on Flutter web — it silently renders its
///    error widget there.
///
/// 2. Profile image URLs stored in Firestore are bare Storage object URLs
///    (`.../o/<path>` with no `?alt=media&token=...`). Storage rules require
///    authentication, so a plain GET gets a 403. On web these are fetched as
///    authenticated bytes via the Storage SDK (`getData`) and painted with
///    Image.memory — this bypasses both the missing-token 403 and the
///    engine's HTML-decode paint path that silently drops cross-origin
///    frames. Requires the bucket CORS config to allow the app origin
///    (standard FlutterFire web requirement).
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    required this.imageUrl,
    super.key,
    this.width,
    this.height,
    this.fit,
    this.placeholder,
    this.errorWidget,
  });

  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Widget? placeholder;
  final Widget? errorWidget;

  static final Map<String, Future<ImageProvider<Object>>> _providers = {};

  /// Storage object URLs are fetched as authenticated bytes (Image.memory);
  /// everything else resolves to a plain NetworkImage.
  Future<ImageProvider<Object>> _webImageProvider(String url) {
    return _providers.putIfAbsent(url, () async {
      final uri = Uri.parse(url);
      final segments = uri.pathSegments;
      final isStorageObjectUrl =
          uri.host == 'firebasestorage.googleapis.com' &&
          segments.length >= 5 &&
          segments[segments.length - 2] == 'o';
      if (!isStorageObjectUrl) {
        return NetworkImage(url);
      }
      final objectPath = Uri.decodeComponent(segments.last);
      final bytes = await FirebaseStorage.instance.ref(objectPath).getData();
      if (bytes == null) {
        throw StateError('Storage object $objectPath is empty');
      }
      return MemoryImage(bytes);
    });
  }

  Widget _image(ImageProvider<Object> provider) {
    return Image(
      image: provider,
      width: width,
      height: height,
      fit: fit,
      frameBuilder: (context, child, frame, wasSync) {
        if (wasSync || frame != null) {
          return child;
        }
        return placeholder ?? const SizedBox.shrink();
      },
      errorBuilder: (context, error, stackTrace) =>
          errorWidget ?? const SizedBox.shrink(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return FutureBuilder<ImageProvider<Object>>(
        future: _webImageProvider(imageUrl),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return errorWidget ?? const SizedBox.shrink();
          }
          final provider = snapshot.data;
          if (provider == null) {
            return placeholder ?? const SizedBox.shrink();
          }
          return _image(provider);
        },
      );
    }
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: fit,
      placeholder: (context, url) => placeholder ?? const SizedBox.shrink(),
      errorWidget: (context, url, error) => errorWidget ?? const SizedBox.shrink(),
    );
  }
}
