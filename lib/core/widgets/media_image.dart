import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/storage_service.dart';

/// Displays an image stored in private R2 (or a legacy public URL) by fetching
/// bytes through [StorageService] with the signed-in user's Firebase token.
class MediaImage extends StatefulWidget {
  final String source;
  final BoxFit fit;
  final double? width;
  final double? height;
  final IconData errorIcon;

  const MediaImage({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.errorIcon = Icons.broken_image_outlined,
  });

  @override
  State<MediaImage> createState() => _MediaImageState();
}

class _MediaImageState extends State<MediaImage> {
  late Future<Uint8List?> _future;

  @override
  void initState() {
    super.initState();
    _future = StorageService.instance.fetchBytes(widget.source);
  }

  @override
  void didUpdateWidget(covariant MediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _future = StorageService.instance.fetchBytes(widget.source);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Container(
            width: widget.width,
            height: widget.height,
            color: const Color(0xFFDBEAFE),
            alignment: Alignment.center,
            child: const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final bytes = snap.data;
        if (bytes == null || bytes.isEmpty) {
          return Container(
            width: widget.width,
            height: widget.height,
            color: const Color(0xFFDBEAFE),
            alignment: Alignment.center,
            child: Icon(widget.errorIcon,
                size: 20,
                color: const Color(0xFF1D4ED8).withValues(alpha: 0.5)),
          );
        }
        return Image.memory(
          bytes,
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
          gaplessPlayback: true,
        );
      },
    );
  }
}
