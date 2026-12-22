import 'package:flutter/services.dart';

/// A PDF or image copied into the user-visible Documents/LifeHub folder.
class Attachment {
  const Attachment({
    required this.name,
    required this.mime,
    required this.path,
    this.size = 0,
  });

  final String name;
  final String mime;
  final String path;
  final int size;

  bool get isPdf =>
      mime == 'application/pdf' || name.toLowerCase().endsWith('.pdf');
  bool get isImage => mime.startsWith('image/');
  bool get isPrivate => path.contains('/vault_files/');

  Map<String, Object?> toJson() => {
    'name': name,
    'mime': mime,
    'path': path,
    'size': size,
  };

  factory Attachment.fromJson(Map<String, dynamic> data) => Attachment(
    name: data['name'] as String,
    mime: data['mime'] as String? ?? 'application/octet-stream',
    path: data['path'] as String,
    size: (data['size'] as num?)?.toInt() ?? 0,
  );
}

/// Bridge to the native Android document picker and Documents/LifeHub storage.
class Attachments {
  static const channel = MethodChannel('lifehub/attachments');
  static const folderLabel = 'Documents/LifeHub';

  /// Opens the system picker for PDFs and images and copies the choice into
  /// Documents/LifeHub. Returns null if the user cancels or the platform has
  /// no native handler.
  static Future<Attachment?> pick({bool private = false}) async {
    final raw = await channel.invokeMapMethod<String, dynamic>('pick', {
      'private': private,
    });
    if (raw == null) return null;
    return Attachment.fromJson(raw);
  }

  /// Opens the camera to take a photo and copies it into Documents/LifeHub
  /// (or private Vault storage when [private] is true). Returns null if cancelled.
  static Future<Attachment?> capture({bool private = false}) async {
    final raw = await channel.invokeMapMethod<String, dynamic>('capture', {
      'private': private,
    });
    if (raw == null) return null;
    return Attachment.fromJson(raw);
  }

  /// Opens a saved attachment in the device's default PDF or image viewer.
  static Future<bool> open(Attachment file) async {
    try {
      return await channel.invokeMethod<bool>('open', {
            'path': file.path,
            'mime': file.mime,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Deletes the saved attachment file from Documents/LifeHub.
  static Future<bool> delete(Attachment file) async {
    try {
      return await channel.invokeMethod<bool>('delete', {'path': file.path}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Moves the file from Documents/LifeHub into app cache so Undo can restore it.
  static Future<String?> trash(Attachment file) async {
    try {
      return await channel.invokeMethod<String>('trash', {
        'path': file.path,
        'name': file.name,
        'mime': file.mime,
      });
    } catch (_) {
      return null;
    }
  }

  /// Restores a previously trashed file back into Documents/LifeHub or Vault.
  static Future<Attachment?> restore(
    String trashPath,
    Attachment original,
  ) async {
    try {
      final raw = await channel.invokeMapMethod<String, dynamic>('restore', {
        'trashPath': trashPath,
        'name': original.name,
        'mime': original.mime,
        'private': original.isPrivate,
      });
      if (raw == null) return null;
      return Attachment.fromJson(raw);
    } catch (_) {
      return null;
    }
  }

  /// Permanently deletes cached trash files that are no longer needed for Undo.
  static Future<void> purgeTrash(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await channel.invokeMethod<bool>('purgeTrash', {'paths': paths});
    } catch (_) {}
  }
}

/// Compact human-readable file size label (e.g. "128 KB", "2.4 MB").
String formatSize(int bytes) {
  if (bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
