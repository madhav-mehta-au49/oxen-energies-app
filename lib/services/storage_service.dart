import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';

/// Uploads and reads files (site-visit photos, installation photos, payment
/// documents) through the `oxen-media` Cloudflare Worker backed by R2.
///
/// The bucket is private: every request carries the signed-in user's Firebase
/// ID token as a Bearer token. Stored values are R2 object keys (e.g.
/// `site-visits/<clientId>/172..._abcd.jpg`).
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  static const String baseUrl =
      'https://oxen-media.oxen-energies-website.workers.dev';

  /// Maximum size for a single file (5 MB).
  static const int maxBytes = 5 * 1024 * 1024;

  /// Maximum photos per site visit / installation.
  static const int maxPhotos = 5;

  final Map<String, Uint8List> _cache = {};

  Future<String?> _token() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return null;
    try {
      return await u.getIdToken();
    } catch (_) {
      return null;
    }
  }

  static String _contentTypeFor(String name, String fallback) {
    final n = name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
    return fallback;
  }

  /// Uploads [bytes] and returns the R2 object key.
  ///
  /// [folder] must be one of `site-visits`, `installations` or `payments`.
  /// Throws a [StorageException] with a user-friendly message on failure.
  Future<String> uploadBytes(
    Uint8List bytes,
    String name, {
    String folder = 'payments',
    String contentType = 'image/jpeg',
    String? clientId,
  }) async {
    if (bytes.isEmpty) throw StorageException('The selected file is empty.');
    if (bytes.length > maxBytes) {
      throw StorageException('File is too large. Maximum size is 5 MB.');
    }
    final token = await _token();
    if (token == null) {
      throw StorageException('Please sign in again to upload files.');
    }
    final type = _contentTypeFor(name, contentType);
    final uri = Uri.parse('$baseUrl/upload').replace(queryParameters: {
      'folder': folder,
      'clientId': clientId ?? 'misc',
    });

    final client = HttpClient();
    try {
      final req = await client.postUrl(uri);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set(HttpHeaders.contentTypeHeader, type);
      req.contentLength = bytes.length;
      req.add(bytes);
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) {
        throw StorageException(_errorFrom(body, resp.statusCode));
      }
      final json = jsonDecode(body) as Map<String, dynamic>;
      final key = json['key'] as String;
      _cache[key] = bytes;
      return key;
    } on StorageException {
      rethrow;
    } catch (e) {
      throw StorageException('Upload failed. Check your connection and try again.');
    } finally {
      client.close();
    }
  }

  static String _errorFrom(String body, int status) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['error'] is String) return j['error'] as String;
    } catch (_) {}
    if (status == 401) return 'Session expired. Please sign in again.';
    if (status == 413) return 'File is too large. Maximum size is 5 MB.';
    return 'Upload failed (error $status).';
  }

  static bool isManagedKey(String keyOrUrl) =>
      !(keyOrUrl.startsWith('http://') || keyOrUrl.startsWith('https://'));

  /// Builds the authenticated Worker URL for a stored R2 key. Legacy http(s)
  /// URLs (e.g. old Supabase links) are returned unchanged.
  String urlFor(String keyOrUrl) {
    if (!isManagedKey(keyOrUrl)) return keyOrUrl;
    final clean = keyOrUrl.startsWith('/') ? keyOrUrl.substring(1) : keyOrUrl;
    return '$baseUrl/file/$clean';
  }

  /// Downloads a file as bytes. Managed R2 keys are fetched with the auth
  /// token; legacy public URLs are fetched without it. Results are cached in
  /// memory for the session.
  Future<Uint8List?> fetchBytes(String keyOrUrl) async {
    if (keyOrUrl.isEmpty) return null;
    final cached = _cache[keyOrUrl];
    if (cached != null) return cached;

    final managed = isManagedKey(keyOrUrl);
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(urlFor(keyOrUrl)));
      if (managed) {
        final token = await _token();
        if (token == null) return null;
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      final resp = await req.close();
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in resp) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      if (_cache.length > 120) _cache.clear();
      _cache[keyOrUrl] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  /// Deletes an R2 object. Best-effort; legacy URLs are ignored.
  Future<void> deleteByKey(String keyOrUrl) async {
    if (!isManagedKey(keyOrUrl)) return;
    final token = await _token();
    if (token == null) return;
    final client = HttpClient();
    try {
      final req = await client.deleteUrl(Uri.parse(urlFor(keyOrUrl)));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final resp = await req.close();
      await resp.drain<void>();
      if (resp.statusCode == 200) _cache.remove(keyOrUrl);
    } catch (_) {
      // ignore
    } finally {
      client.close();
    }
  }
}

class StorageException implements Exception {
  final String message;
  StorageException(this.message);

  @override
  String toString() => message;
}
