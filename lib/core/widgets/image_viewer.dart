import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/storage_service.dart';

/// Full-screen, zoomable image viewer for an uploaded file (R2 key or legacy
/// public URL), loaded with the signed-in user's Firebase token when needed.
class ImageViewerScreen extends StatefulWidget {
  final String url;
  final String? title;

  const ImageViewerScreen({super.key, required this.url, this.title});

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late Future<Uint8List?> _future;

  @override
  void initState() {
    super.initState();
    _future = StorageService.instance.fetchBytes(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(widget.title ?? 'Preview',
            style: const TextStyle(
                fontFamily: 'Outfit',
                fontSize: 16,
                fontWeight: FontWeight.w600)),
      ),
      body: FutureBuilder<Uint8List?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.white));
          }
          final bytes = snap.data;
          if (bytes == null || bytes.isEmpty) {
            return const Center(
              child: Icon(Icons.broken_image_outlined,
                  color: Colors.white54, size: 48),
            );
          }
          return Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 6,
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
          );
        },
      ),
    );
  }
}
